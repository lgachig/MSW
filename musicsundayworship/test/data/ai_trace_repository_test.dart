import 'package:clock/clock.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:musicsundayworship/data/ai_trace_repository.dart';
import 'package:musicsundayworship/data/database.dart';

void main() {
  late AppDatabase database;
  late DriftAiTraceRepository repository;

  setUp(() {
    database = AppDatabase(executor: NativeDatabase.memory());
    repository = DriftAiTraceRepository(database);
  });

  tearDown(() => database.close());

  test('persists agent proposal and updates user decision in SQLite', () async {
    final created = await repository.recordProposal(
      agentName: 'Agente de Digitalización (IA)',
      inputSummary: 'Foto: canto.jpg',
      outputSummary: 'Título: Santo · Tono: G · 2 secciones',
      isRemoteAi: true,
      retryCount: 1,
    );

    expect(created.id, isNotNull);
    expect(created.decision, AiDecision.pendiente);
    expect(created.decidedAt, isNull);
    expect(created.retryCount, 1);

    await repository.updateDecision(
      created.id!,
      AiDecision.editada,
      outputSummary: 'Guardada: Santo (A)',
    );

    final all = await repository.readAll();
    expect(all, hasLength(1));
    expect(all.first.decision, AiDecision.editada);
    expect(all.first.outputSummary, 'Guardada: Santo (A)');
    expect(all.first.decidedAt, isNotNull);
  });

  test('daily usage counts only non-blocked remote AI calls for current day', () async {
    final dayOne = DateTime(2026, 12, 1, 10, 0);
    await withClock(Clock.fixed(dayOne), () async {
      await repository.recordProposal(
        agentName: 'Agente de Digitalización (IA)',
        inputSummary: 'Foto 1',
        outputSummary: 'Salida 1',
        decision: AiDecision.aceptada,
        isRemoteAi: true,
      );
      await repository.recordProposal(
        agentName: 'Agente de Medleys (IA)',
        inputSummary: '2 fotos',
        outputSummary: 'Salida medley',
        decision: AiDecision.pendiente,
        isRemoteAi: true,
      );
      // Local agent proposal must NOT consume remote quota.
      await repository.recordProposal(
        agentName: 'Agente de Tempo',
        inputSummary: 'Canción',
        outputSummary: '120 BPM',
        decision: AiDecision.aceptada,
        isRemoteAi: false,
      );
      // Blocked records must NOT count twice or inflate usage.
      await repository.recordProposal(
        agentName: 'Agente de Digitalización (IA)',
        inputSummary: 'Foto bloqueada',
        outputSummary: 'Bloqueado',
        decision: AiDecision.bloqueada,
        isRemoteAi: false,
      );

      final stats = await repository.getDailyUsage(dailyLimit: 2);
      expect(stats.usedToday, 2);
      expect(stats.remainingToday, 0);
      expect(stats.isBlocked, isTrue);
      expect(stats.totalProposals, 4);
    });

    // Next day resets daily remote count to 0.
    final dayTwo = DateTime(2026, 12, 2, 8, 0);
    await withClock(Clock.fixed(dayTwo), () async {
      final nextDayStats = await repository.getDailyUsage(dailyLimit: 2);
      expect(nextDayStats.usedToday, 0);
      expect(nextDayStats.remainingToday, 2);
      expect(nextDayStats.isBlocked, isFalse);
      expect(nextDayStats.totalProposals, 4);
    });
  });
}
