import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:musicsundayworship/data/ai_trace_repository.dart';
import 'package:musicsundayworship/features/capture/ai_guard_service.dart';
import 'package:musicsundayworship/features/capture/remote_digitize_service.dart';

void main() {
  late InMemoryAiTraceRepository repo;
  late List<Duration> recordedWaits;

  setUp(() {
    repo = InMemoryAiTraceRepository();
    recordedWaits = <Duration>[];
  });

  tearDown(() => repo.dispose());

  test('enforces daily limit before sending remote AI requests', () async {
    final guard = AiGuardService(
      traceRepository: repo,
      dailyLimit: 2,
      wait: (delay) async => recordedWaits.add(delay),
    );

    var remoteCalls = 0;
    for (var i = 0; i < 2; i++) {
      final outcome = await guard.runGuardedRemoteAi<String>(
        agentName: 'Agente de Digitalización (IA)',
        inputSummary: 'Foto $i',
        action: () async {
          remoteCalls++;
          return 'Resultado $i';
        },
        summarizeOutput: (r) => r,
      );
      expect(outcome.traceId, isNotNull);
    }

    await expectLater(
      () => guard.runGuardedRemoteAi<String>(
        agentName: 'Agente de Digitalización (IA)',
        inputSummary: 'Foto 3',
        action: () async {
          remoteCalls++;
          return 'No debería ejecutarse';
        },
        summarizeOutput: (r) => r,
      ),
      throwsA(isA<AiDailyLimitException>()),
    );

    expect(remoteCalls, 2);
    final entries = await repo.readAll();
    expect(entries.first.decision, AiDecision.bloqueada);

    // Local agents continue working even when remote quota is exhausted.
    final localId = await guard.recordLocalProposal(
      agentName: 'Agente de Estructura',
      inputSummary: 'Letra',
      outputSummary: 'Verso -> Coro',
      decision: AiDecision.aceptada,
    );
    expect(localId, isNotNull);
  });

  test('retries transient errors with exponential backoff and logs retriesUsed', () async {
    final guard = AiGuardService(
      traceRepository: repo,
      dailyLimit: 5,
      backoffDelays: const [Duration(seconds: 1), Duration(seconds: 2)],
      wait: (delay) async => recordedWaits.add(delay),
    );

    var attempts = 0;
    final outcome = await guard.runGuardedRemoteAi<String>(
      agentName: 'Agente de Medleys (IA)',
      inputSummary: '2 fotos',
      action: () async {
        attempts++;
        if (attempts == 1) {
          throw TimeoutException('Tiempo de espera agotado');
        }
        if (attempts == 2) {
          throw const DigitizeException('El servidor respondió con error (HTTP 503).');
        }
        return 'Medley procesado';
      },
      summarizeOutput: (r) => r,
    );

    expect(attempts, 3);
    expect(outcome.retriesUsed, 2);
    expect(recordedWaits, const [Duration(seconds: 1), Duration(seconds: 2)]);

    final entries = await repo.readAll();
    expect(entries.single.retryCount, 2);
    expect(entries.single.decision, AiDecision.pendiente);

    await guard.markDecision(outcome.traceId, AiDecision.aceptada);
    final updated = await repo.readAll();
    expect(updated.single.decision, AiDecision.aceptada);
  });

  test('does not stall or retry on SocketException or validation failures', () async {
    final guard = AiGuardService(
      traceRepository: repo,
      dailyLimit: 5,
      wait: (delay) async => recordedWaits.add(delay),
    );

    var attempts = 0;
    await expectLater(
      () => guard.runGuardedRemoteAi<String>(
        agentName: 'Agente de Digitalización (IA)',
        inputSummary: 'Foto offline',
        action: () async {
          attempts++;
          throw const SocketException('Network unreachable');
        },
        summarizeOutput: (r) => r,
      ),
      throwsA(isA<SocketException>()),
    );

    expect(attempts, 1);
    expect(recordedWaits, isEmpty);
    final entries = await repo.readAll();
    expect(entries.single.decision, AiDecision.error);
  });
}
