import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:musicsundayworship/data/ai_trace_repository.dart';
import 'package:musicsundayworship/data/song_repository.dart';
import 'package:musicsundayworship/features/capture/ai_activity_page.dart';
import 'package:musicsundayworship/features/capture/offline_photo_queue.dart';
import 'package:musicsundayworship/features/library/library_page.dart';

class _EmptySongRepo implements SongRepository {
  @override
  Stream<List<SongDocument>> watchAll() => Stream.value(const []);
  @override
  Future<List<SongDocument>> readAll() async => const [];
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets('opens AiActivityPage from LibraryPage, filters and shows daily limit status', (
    tester,
  ) async {
    final traceRepo = InMemoryAiTraceRepository();
    addTearDown(traceRepo.dispose);

    await traceRepo.recordProposal(
      agentName: 'Agente de Digitalización (IA)',
      inputSummary: 'Foto: alabanza.jpg',
      outputSummary: 'Título: Alabanza · Tono: G · 3 secciones',
      decision: AiDecision.editada,
      isRemoteAi: true,
      retryCount: 1,
    );
    await traceRepo.recordProposal(
      agentName: 'Agente de Medleys (IA)',
      inputSummary: '2 fotos de medley',
      outputSummary: 'Bloqueado antes de enviar a la nube',
      decision: AiDecision.bloqueada,
      isRemoteAi: false,
      errorMessage: 'Tope diario alcanzado (1/1).',
    );
    await traceRepo.recordProposal(
      agentName: 'Agente de Tempo',
      inputSummary: 'Alabanza (3 secciones)',
      outputSummary: '124 BPM · 4/4',
      decision: AiDecision.aceptada,
      isRemoteAi: false,
    );

    final queueRepo = InMemoryPhotoQueueRepository();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          songRepositoryProvider.overrideWithValue(_EmptySongRepo()),
          photoQueueRepositoryProvider.overrideWithValue(queueRepo),
          aiTraceRepositoryProvider.overrideWithValue(traceRepo),
          aiDailyLimitProvider.overrideWithValue(1),
        ],
        child: const MaterialApp(home: LibraryPage()),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('open-ai-activity-button')));
    await tester.pumpAndSettle();

    expect(find.byType(AiActivityPage), findsOneWidget);
    expect(find.byKey(const Key('ai-daily-usage-card')), findsOneWidget);
    expect(find.text('Bloqueado hoy'), findsOneWidget);
    expect(find.text('Solicitudes hoy: 1 / 1 (restantes: 0)'), findsOneWidget);

    expect(find.text('Agente de Tempo'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Agente de Digitalización (IA)'),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('Agente de Digitalización (IA)'), findsOneWidget);
    expect(find.text('Reintentos con espera: 1'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.byKey(const Key('filter-ai-local')),
      -200,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.tap(find.byKey(const Key('filter-ai-local')));
    await tester.pumpAndSettle();
    expect(find.text('Agente de Tempo'), findsOneWidget);
    expect(find.text('Agente de Medleys (IA)'), findsNothing);

    await tester.tap(find.byKey(const Key('filter-ai-remote')));
    await tester.pumpAndSettle();
    expect(find.text('Agente de Medleys (IA)'), findsOneWidget);
    expect(find.text('Agente de Digitalización (IA)'), findsOneWidget);
    expect(find.text('Agente de Tempo'), findsNothing);
  });
}
