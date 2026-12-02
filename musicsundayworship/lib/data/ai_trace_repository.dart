import 'dart:async';

import 'package:clock/clock.dart';
import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'database.dart';
import 'song_repository.dart';

/// User or policy decision recorded for an AI/agent proposal.
enum AiDecision {
  pendiente('pendiente', 'Pendiente'),
  aceptada('aceptada', 'Aceptada'),
  editada('editada', 'Editada y guardada'),
  descartada('descartada', 'Descartada'),
  bloqueada('bloqueada', 'Bloqueada por límite'),
  error('error', 'Error');

  const AiDecision(this.storageValue, this.label);

  final String storageValue;
  final String label;

  static AiDecision fromStorage(String raw) => AiDecision.values.firstWhere(
    (d) => d.storageValue == raw,
    orElse: () => AiDecision.pendiente,
  );
}

/// Persisted traceability record of a single agent/AI execution and user decision.
class AiTraceEntry {
  const AiTraceEntry({
    this.id,
    required this.agentName,
    required this.inputSummary,
    required this.outputSummary,
    required this.decision,
    this.isRemoteAi = false,
    this.retryCount = 0,
    this.errorMessage,
    required this.createdAt,
    this.decidedAt,
  });

  final int? id;
  final String agentName;
  final String inputSummary;
  final String outputSummary;
  final AiDecision decision;
  final bool isRemoteAi;
  final int retryCount;
  final String? errorMessage;
  final DateTime createdAt;
  final DateTime? decidedAt;
}

/// Snapshot of daily remote AI usage against the configured cost-control limit.
class AiUsageStats {
  const AiUsageStats({
    required this.usedToday,
    required this.dailyLimit,
    required this.totalProposals,
  });

  final int usedToday;
  final int dailyLimit;
  final int totalProposals;

  int get remainingToday =>
      usedToday >= dailyLimit ? 0 : dailyLimit - usedToday;

  bool get isBlocked => dailyLimit <= 0 || usedToday >= dailyLimit;
}

abstract interface class AiTraceRepository {
  Future<AiTraceEntry> recordProposal({
    required String agentName,
    required String inputSummary,
    required String outputSummary,
    AiDecision decision = AiDecision.pendiente,
    bool isRemoteAi = false,
    int retryCount = 0,
    String? errorMessage,
  });

  Future<void> updateDecision(
    int id,
    AiDecision decision, {
    String? outputSummary,
    String? errorMessage,
  });

  Future<List<AiTraceEntry>> readAll();

  Stream<List<AiTraceEntry>> watchAll();

  Future<AiUsageStats> getDailyUsage({int dailyLimit = 10});

  Future<void> clearAll();
}

class DriftAiTraceRepository implements AiTraceRepository {
  DriftAiTraceRepository(this.database);

  final AppDatabase database;

  static AiTraceEntry _mapRow(AiActivityLog row) => AiTraceEntry(
    id: row.id,
    agentName: row.agentName,
    inputSummary: row.inputSummary,
    outputSummary: row.outputSummary,
    decision: AiDecision.fromStorage(row.decision),
    isRemoteAi: row.isRemoteAi,
    retryCount: row.retryCount,
    errorMessage: row.errorMessage,
    createdAt: row.createdAt,
    decidedAt: row.decidedAt,
  );

  @override
  Future<AiTraceEntry> recordProposal({
    required String agentName,
    required String inputSummary,
    required String outputSummary,
    AiDecision decision = AiDecision.pendiente,
    bool isRemoteAi = false,
    int retryCount = 0,
    String? errorMessage,
  }) async {
    final now = clock.now();
    final decidedAt = decision == AiDecision.pendiente ? null : now;
    final id = await database
        .into(database.aiActivityLogs)
        .insert(
          AiActivityLogsCompanion.insert(
            agentName: agentName.trim(),
            inputSummary: inputSummary.trim(),
            outputSummary: outputSummary.trim(),
            decision: decision.storageValue,
            isRemoteAi: Value(isRemoteAi),
            retryCount: Value(retryCount),
            errorMessage: Value(errorMessage),
            createdAt: now,
            decidedAt: Value(decidedAt),
          ),
        );
    return AiTraceEntry(
      id: id,
      agentName: agentName.trim(),
      inputSummary: inputSummary.trim(),
      outputSummary: outputSummary.trim(),
      decision: decision,
      isRemoteAi: isRemoteAi,
      retryCount: retryCount,
      errorMessage: errorMessage,
      createdAt: now,
      decidedAt: decidedAt,
    );
  }

  @override
  Future<void> updateDecision(
    int id,
    AiDecision decision, {
    String? outputSummary,
    String? errorMessage,
  }) async {
    final now = clock.now();
    await (database.update(database.aiActivityLogs)
          ..where((tbl) => tbl.id.equals(id)))
        .write(
          AiActivityLogsCompanion(
            decision: Value(decision.storageValue),
            decidedAt: Value(now),
            outputSummary: outputSummary != null
                ? Value(outputSummary.trim())
                : const Value.absent(),
            errorMessage: errorMessage != null
                ? Value(errorMessage)
                : const Value.absent(),
          ),
        );
  }

  @override
  Future<List<AiTraceEntry>> readAll() async {
    final rows =
        await (database.select(database.aiActivityLogs)..orderBy([
              (tbl) => OrderingTerm.desc(tbl.createdAt),
              (tbl) => OrderingTerm.desc(tbl.id),
            ]))
            .get();
    return rows.map(_mapRow).toList(growable: false);
  }

  @override
  Stream<List<AiTraceEntry>> watchAll() {
    final query = database.select(database.aiActivityLogs)
      ..orderBy([
        (tbl) => OrderingTerm.desc(tbl.createdAt),
        (tbl) => OrderingTerm.desc(tbl.id),
      ]);
    return query.watch().map((rows) => rows.map(_mapRow).toList(growable: false));
  }

  @override
  Future<AiUsageStats> getDailyUsage({int dailyLimit = 10}) async {
    final now = clock.now();
    final dayStart = DateTime(now.year, now.month, now.day);
    final dayEnd = dayStart.add(const Duration(days: 1));
    final allRows = await database.select(database.aiActivityLogs).get();
    final usedToday = allRows.where((row) {
      if (!row.isRemoteAi) return false;
      if (row.decision == AiDecision.bloqueada.storageValue) return false;
      return !row.createdAt.isBefore(dayStart) && row.createdAt.isBefore(dayEnd);
    }).length;
    return AiUsageStats(
      usedToday: usedToday,
      dailyLimit: dailyLimit,
      totalProposals: allRows.length,
    );
  }

  @override
  Future<void> clearAll() async {
    await database.delete(database.aiActivityLogs).go();
  }
}

class InMemoryAiTraceRepository implements AiTraceRepository {
  InMemoryAiTraceRepository([List<AiTraceEntry>? initial]) {
    if (initial != null) {
      _entries.addAll(initial);
      _nextId =
          (_entries
              .map((e) => e.id ?? 0)
              .fold<int>(0, (max, id) => id > max ? id : max)) +
          1;
    }
  }

  final List<AiTraceEntry> _entries = [];
  final _controller = StreamController<List<AiTraceEntry>>.broadcast();
  int _nextId = 1;

  List<AiTraceEntry> _sortedSnapshot() {
    final copy = List<AiTraceEntry>.from(_entries)
      ..sort((a, b) {
        final cmp = b.createdAt.compareTo(a.createdAt);
        if (cmp != 0) return cmp;
        return (b.id ?? 0).compareTo(a.id ?? 0);
      });
    return List.unmodifiable(copy);
  }

  void _emit() {
    if (!_controller.isClosed) {
      _controller.add(_sortedSnapshot());
    }
  }

  @override
  Future<AiTraceEntry> recordProposal({
    required String agentName,
    required String inputSummary,
    required String outputSummary,
    AiDecision decision = AiDecision.pendiente,
    bool isRemoteAi = false,
    int retryCount = 0,
    String? errorMessage,
  }) async {
    final now = clock.now();
    final decidedAt = decision == AiDecision.pendiente ? null : now;
    final entry = AiTraceEntry(
      id: _nextId++,
      agentName: agentName.trim(),
      inputSummary: inputSummary.trim(),
      outputSummary: outputSummary.trim(),
      decision: decision,
      isRemoteAi: isRemoteAi,
      retryCount: retryCount,
      errorMessage: errorMessage,
      createdAt: now,
      decidedAt: decidedAt,
    );
    _entries.add(entry);
    _emit();
    return entry;
  }

  @override
  Future<void> updateDecision(
    int id,
    AiDecision decision, {
    String? outputSummary,
    String? errorMessage,
  }) async {
    final index = _entries.indexWhere((e) => e.id == id);
    if (index == -1) return;
    final current = _entries[index];
    _entries[index] = AiTraceEntry(
      id: current.id,
      agentName: current.agentName,
      inputSummary: current.inputSummary,
      outputSummary: outputSummary?.trim() ?? current.outputSummary,
      decision: decision,
      isRemoteAi: current.isRemoteAi,
      retryCount: current.retryCount,
      errorMessage: errorMessage ?? current.errorMessage,
      createdAt: current.createdAt,
      decidedAt: clock.now(),
    );
    _emit();
  }

  @override
  Future<List<AiTraceEntry>> readAll() async => _sortedSnapshot();

  @override
  Stream<List<AiTraceEntry>> watchAll() {
    return Stream.multi((controller) {
      controller.add(_sortedSnapshot());
      final sub = _controller.stream.listen(controller.add);
      controller.onCancel = sub.cancel;
    });
  }

  @override
  Future<AiUsageStats> getDailyUsage({int dailyLimit = 10}) async {
    final now = clock.now();
    final dayStart = DateTime(now.year, now.month, now.day);
    final dayEnd = dayStart.add(const Duration(days: 1));
    final usedToday = _entries.where((e) {
      if (!e.isRemoteAi || e.decision == AiDecision.bloqueada) return false;
      return !e.createdAt.isBefore(dayStart) && e.createdAt.isBefore(dayEnd);
    }).length;
    return AiUsageStats(
      usedToday: usedToday,
      dailyLimit: dailyLimit,
      totalProposals: _entries.length,
    );
  }

  @override
  Future<void> clearAll() async {
    _entries.clear();
    _emit();
  }

  void dispose() {
    _controller.close();
  }
}

final aiDailyLimitProvider = Provider<int>((ref) {
  return const int.fromEnvironment('MSW_AI_DAILY_LIMIT', defaultValue: 10);
});

final aiTraceRepositoryProvider = Provider<AiTraceRepository>((ref) {
  final db = ref.watch(appDatabaseProvider);
  return DriftAiTraceRepository(db);
});

final aiActivityStreamProvider = StreamProvider<List<AiTraceEntry>>((ref) {
  final repo = ref.watch(aiTraceRepositoryProvider);
  return repo.watchAll();
});
