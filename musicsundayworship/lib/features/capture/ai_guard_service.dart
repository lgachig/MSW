import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../../data/ai_trace_repository.dart';
import '../../data/privacy_consent_repository.dart';
import 'remote_digitize_service.dart';

/// Raised when the user has not granted consent to upload images to the cloud.
class CloudAiConsentException extends DigitizeException {
  const CloudAiConsentException()
    : super(
        'No se enviará ninguna foto a la nube sin tu consentimiento. Usa OCR en el dispositivo o habilita la IA en Privacidad.',
      );
}

/// Raised when the daily remote AI request limit has been reached.
class AiDailyLimitException extends DigitizeException {
  const AiDailyLimitException({
    required this.usedToday,
    required this.dailyLimit,
  }) : super(
         'Límite diario de IA alcanzado ($usedToday/$dailyLimit hoy). Usa OCR en dispositivo o inténtalo mañana.',
       );

  final int usedToday;
  final int dailyLimit;
}

/// Coordinates daily quota enforcement, retries with exponential backoff, and
/// traceability logging across all AI and local agent flows.
class AiGuardService {
  AiGuardService({
    required this.traceRepository,
    required this.dailyLimit,
    this.consentRepository,
    this.backoffDelays = const [Duration(seconds: 1), Duration(seconds: 2)],
    Future<void> Function(Duration delay)? wait,
  }) : _wait = wait ?? Future<void>.delayed;

  final AiTraceRepository traceRepository;
  final int dailyLimit;
  final PrivacyConsentRepository? consentRepository;
  final List<Duration> backoffDelays;
  final Future<void> Function(Duration delay) _wait;

  static bool isTransientError(Object error) {
    if (error is AiDailyLimitException || error is CloudAiConsentException) {
      return false;
    }
    if (error is TimeoutException || error is http.ClientException) {
      return true;
    }
    if (error is DigitizeException) {
      final msg = error.message.toLowerCase();
      // Non-retryable configuration, validation, or quota blocks:
      if (msg.contains('msw_digitize_api_url') ||
          msg.contains('no es válida') ||
          msg.contains('no es compatible') ||
          msg.contains('agrega al menos una foto') ||
          msg.contains('límite diario') ||
          msg.contains('daily digitization limit') ||
          msg.contains('http 400') ||
          msg.contains('http 404') ||
          msg.contains('http 413') ||
          msg.contains('http 415') ||
          msg.contains('422') ||
          msg.contains('504')) {
        return false;
      }
      // Transient server/network failures:
      if (msg.contains('no se pudo conectar') ||
          msg.contains('tardó demasiado') ||
          msg.contains('http 429') ||
          msg.contains('http 500') ||
          msg.contains('http 502') ||
          msg.contains('http 503') ||
          msg.contains('respondió con error') ||
          msg.contains('try again')) {
        return true;
      }
      return false;
    }
    return false;
  }

  Future<R> _safeTraceCall<R>(Future<R> Function() fn, R fallback) async {
    try {
      return await fn();
    } on MissingPluginException {
      return fallback;
    }
  }

  /// Executes a billable remote AI action under daily cap + retry-with-backoff,
  /// persisting a traceability record with agent, input, output, retries, and status.
  Future<({T result, int? traceId, int retriesUsed})> runGuardedRemoteAi<T>({
    required String agentName,
    required String inputSummary,
    required Future<T> Function() action,
    required String Function(T result) summarizeOutput,
  }) async {
    if (consentRepository != null) {
      final consent = await _safeTraceCall(
        () => consentRepository!.readStatus(),
        CloudAiConsentStatus.undecided,
      );
      if (!consent.allowsCloudUpload) {
        await _safeTraceCall<void>(
          () => traceRepository.recordProposal(
            agentName: agentName,
            inputSummary: inputSummary,
            outputSummary:
                'Bloqueado: sin consentimiento para enviar imágenes a la nube',
            decision: AiDecision.bloqueada,
            isRemoteAi: false,
            errorMessage: 'Consentimiento de nube: ${consent.label}.',
          ),
          null,
        );
        throw const CloudAiConsentException();
      }
    }

    final stats = await _safeTraceCall(
      () => traceRepository.getDailyUsage(dailyLimit: dailyLimit),
      AiUsageStats(usedToday: 0, dailyLimit: dailyLimit, totalProposals: 0),
    );
    if (stats.isBlocked) {
      await _safeTraceCall<void>(
        () => traceRepository.recordProposal(
          agentName: agentName,
          inputSummary: inputSummary,
          outputSummary: 'Bloqueado antes de enviar a la nube',
          decision: AiDecision.bloqueada,
          isRemoteAi: false,
          errorMessage:
              'Tope diario alcanzado (${stats.usedToday}/${stats.dailyLimit}).',
        ),
        null,
      );
      throw AiDailyLimitException(
        usedToday: stats.usedToday,
        dailyLimit: stats.dailyLimit,
      );
    }

    var retriesUsed = 0;
    while (true) {
      try {
        final result = await action();
        final entry = await _safeTraceCall<AiTraceEntry?>(
          () => traceRepository.recordProposal(
            agentName: agentName,
            inputSummary: inputSummary,
            outputSummary: summarizeOutput(result),
            decision: AiDecision.pendiente,
            isRemoteAi: true,
            retryCount: retriesUsed,
          ),
          null,
        );
        return (result: result, traceId: entry?.id, retriesUsed: retriesUsed);
      } catch (error) {
        if (retriesUsed < backoffDelays.length && isTransientError(error)) {
          await _wait(backoffDelays[retriesUsed]);
          retriesUsed += 1;
          continue;
        }
        final isQuotaError =
            error is DigitizeException &&
            error.message.toLowerCase().contains('daily digitization limit');
        await _safeTraceCall<void>(
          () => traceRepository.recordProposal(
            agentName: agentName,
            inputSummary: inputSummary,
            outputSummary: isQuotaError
                ? 'Bloqueado por límite diario del servidor'
                : 'Sin propuesta por fallo en solicitud',
            decision: isQuotaError ? AiDecision.bloqueada : AiDecision.error,
            isRemoteAi: !isQuotaError,
            retryCount: retriesUsed,
            errorMessage: error.toString(),
          ),
          null,
        );
        rethrow;
      }
    }
  }

  /// Records an on-device agent proposal (never consumes remote daily quota).
  Future<int?> recordLocalProposal({
    required String agentName,
    required String inputSummary,
    required String outputSummary,
    AiDecision decision = AiDecision.pendiente,
  }) async {
    final entry = await _safeTraceCall<AiTraceEntry?>(
      () => traceRepository.recordProposal(
        agentName: agentName,
        inputSummary: inputSummary,
        outputSummary: outputSummary,
        decision: decision,
        isRemoteAi: false,
      ),
      null,
    );
    return entry?.id;
  }

  Future<void> markDecision(
    int? traceId,
    AiDecision decision, {
    String? outputSummary,
  }) async {
    if (traceId == null) return;
    await _safeTraceCall<void>(
      () => traceRepository.updateDecision(
        traceId,
        decision,
        outputSummary: outputSummary,
      ),
      null,
    );
  }
}

final aiGuardServiceProvider = Provider<AiGuardService>((ref) {
  final repo = ref.watch(aiTraceRepositoryProvider);
  final limit = ref.watch(aiDailyLimitProvider);
  final consentRepo = ref.watch(privacyConsentRepositoryProvider);
  return AiGuardService(
    traceRepository: repo,
    dailyLimit: limit,
    consentRepository: consentRepo,
  );
});
