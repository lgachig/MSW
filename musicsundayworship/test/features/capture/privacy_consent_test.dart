import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:musicsundayworship/data/ai_server_repository.dart';
import 'package:musicsundayworship/data/ai_trace_repository.dart';
import 'package:musicsundayworship/data/medley_repository.dart';
import 'package:musicsundayworship/data/privacy_consent_repository.dart';
import 'package:musicsundayworship/data/song_repository.dart';
import 'package:musicsundayworship/data/theme_repository.dart';
import 'package:musicsundayworship/features/capture/ai_guard_service.dart';
import 'package:musicsundayworship/features/capture/device_ocr_service.dart';
import 'package:musicsundayworship/features/capture/ocr_models.dart';
import 'package:musicsundayworship/features/capture/offline_photo_queue.dart';
import 'package:musicsundayworship/features/capture/privacy_settings_page.dart';
import 'package:musicsundayworship/features/capture/remote_digitize_service.dart';
import 'package:musicsundayworship/features/library/library_page.dart';
import 'package:musicsundayworship/features/medleys/medley_from_photo_page.dart';
import 'package:musicsundayworship/features/songs/song_photo_page.dart';
import 'package:musicsundayworship/music_engine/music_engine.dart';

class _SpyRemoteDigitizeService implements RemoteDigitizeService {
  int callCount = 0;

  @override
  Future<DigitizedSong> digitize(String imagePath) async {
    callCount++;
    return const DigitizedSong(
      title: 'Canto en la Nube',
      key: 'G',
      sections: [
        DigitizedSection(
          name: 'Coro',
          lines: [
            DigitizedLine(
              text: 'Tu fidelidad es grande',
              chords: [DigitizedChord(chord: 'G', position: 0)],
            ),
          ],
        ),
      ],
    );
  }
}

class _SpyMedleyDigitizeService implements MedleyDigitizeService {
  int callCount = 0;

  @override
  Future<DigitizedMedley> digitizeMedley(List<String> imagePaths) async {
    callCount++;
    return const DigitizedMedley(medleyName: 'Medley Nube', songs: []);
  }
}

class _FakeOcrService extends FakeDeviceOcrService {
  _FakeOcrService()
    : super(
        predefinedLines: const [
          OcrLine(
            text: 'G       C',
            boundingBox: OcrBoundingBox(left: 0, top: 0, width: 80, height: 18),
          ),
          OcrLine(
            text: 'Canto local sin nube',
            boundingBox: OcrBoundingBox(left: 0, top: 24, width: 140, height: 18),
          ),
        ],
      );
}

class _EmptySongRepo implements SongRepository {
  @override
  Stream<List<SongDocument>> watchAll() => Stream.value(const []);
  @override
  Future<List<SongDocument>> readAll() async => const [];
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _EmptyMedleyRepo implements MedleyRepository {
  @override
  Stream<List<MedleyPlan>> watchAll() => Stream.value(const []);
  @override
  Future<List<MedleyPlan>> readAll() async => const [];
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  group('MSW-45 Privacy consent enforcement', () {
    test('AiGuardService blocks remote AI calls when consent is undecided or deviceOnly', () async {
      final traceRepo = InMemoryAiTraceRepository();
      final consentRepo = InMemoryPrivacyConsentRepository(
        CloudAiConsentStatus.undecided,
      );
      addTearDown(traceRepo.dispose);
      addTearDown(consentRepo.dispose);

      final guard = AiGuardService(
        traceRepository: traceRepo,
        dailyLimit: 10,
        consentRepository: consentRepo,
      );

      var uploads = 0;
      await expectLater(
        () => guard.runGuardedRemoteAi<String>(
          agentName: 'Agente de Digitalización (IA)',
          inputSummary: 'Foto: test.jpg',
          action: () async {
            uploads++;
            return 'ok';
          },
          summarizeOutput: (r) => r,
        ),
        throwsA(isA<CloudAiConsentException>()),
      );
      expect(uploads, 0);

      await consentRepo.saveStatus(CloudAiConsentStatus.deviceOnly);
      await expectLater(
        () => guard.runGuardedRemoteAi<String>(
          agentName: 'Agente de Digitalización (IA)',
          inputSummary: 'Foto: test2.jpg',
          action: () async {
            uploads++;
            return 'ok';
          },
          summarizeOutput: (r) => r,
        ),
        throwsA(isA<CloudAiConsentException>()),
      );
      expect(uploads, 0);

      final traces = await traceRepo.readAll();
      expect(traces, hasLength(2));
      expect(traces.every((t) => t.decision == AiDecision.bloqueada), isTrue);

      await consentRepo.saveStatus(CloudAiConsentStatus.accepted);
      final outcome = await guard.runGuardedRemoteAi<String>(
        agentName: 'Agente de Digitalización (IA)',
        inputSummary: 'Foto: test3.jpg',
        action: () async {
          uploads++;
          return 'ok';
        },
        summarizeOutput: (r) => r,
      );
      expect(uploads, 1);
      expect(outcome.result, 'ok');
    });

    test('PhotoQueueProcessor never uploads queued photos without consent', () async {
      final queueRepo = InMemoryPhotoQueueRepository();
      final consentRepo = InMemoryPrivacyConsentRepository(
        CloudAiConsentStatus.undecided,
      );
      final digitizer = _SpyRemoteDigitizeService();
      addTearDown(queueRepo.dispose);
      addTearDown(consentRepo.dispose);

      final item = await queueRepo.enqueue(
        filePath: '/virtual/queued.jpg',
        songTitle: 'En espera',
      );
      final processor = PhotoQueueProcessor(
        repository: queueRepo,
        digitizeService: digitizer,
        consentRepository: consentRepo,
      );

      expect(await processor.processPendingQueue(), 0);
      expect(await processor.retryItem(item), isFalse);
      expect(digitizer.callCount, 0);

      await consentRepo.saveStatus(CloudAiConsentStatus.deviceOnly);
      expect(await processor.processPendingQueue(), 0);
      expect(digitizer.callCount, 0);

      await consentRepo.saveStatus(CloudAiConsentStatus.accepted);
      expect(await processor.processPendingQueue(), 1);
      expect(digitizer.callCount, 1);
    });

    testWidgets(
      'SongPhotoPage shows first-use privacy notice; rejecting for device-only uploads nothing and keeps local OCR',
      (tester) async {
        final consentRepo = InMemoryPrivacyConsentRepository(
          CloudAiConsentStatus.undecided,
        );
        final traceRepo = InMemoryAiTraceRepository();
        final digitizer = _SpyRemoteDigitizeService();
        addTearDown(consentRepo.dispose);
        addTearDown(traceRepo.dispose);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              privacyConsentRepositoryProvider.overrideWithValue(consentRepo),
              aiTraceRepositoryProvider.overrideWithValue(traceRepo),
              remoteDigitizeServiceProvider.overrideWithValue(digitizer),
              deviceOcrServiceProvider.overrideWithValue(_FakeOcrService()),
            ],
            child: const MaterialApp(
              home: SongPhotoPage(
                songTitle: 'Canto Privado',
                initialCroppedPath: '/virtual/canto.jpg',
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Tap remote AI analysis -> must display privacy dialog before uploading
        await tester.tap(find.byKey(const Key('digitize-ai')));
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('cloud-ai-consent-dialog')), findsOneWidget);
        expect(digitizer.callCount, 0);

        // Choose "Solo en el dispositivo"
        await tester.tap(find.byKey(const Key('consent-device-only-button')));
        await tester.pumpAndSettle();

        expect(digitizer.callCount, 0);
        expect(
          await consentRepo.readStatus(),
          CloudAiConsentStatus.deviceOnly,
        );
        expect(find.textContaining('Solo en el dispositivo'), findsWidgets);

        // Local OCR continues working without uploading
        await tester.tap(find.byKey(const Key('digitize-ocr')));
        await tester.pumpAndSettle();
        expect(find.textContaining('OCR completado'), findsOneWidget);
        expect(digitizer.callCount, 0);

        // Now accept on-screen if user retries and chooses "Aceptar y subir con IA"
        await tester.tap(find.byKey(const Key('digitize-ai')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('cloud-ai-consent-dialog')), findsOneWidget);

        await tester.tap(find.byKey(const Key('consent-accept-cloud-button')));
        await tester.pumpAndSettle();

        expect(digitizer.callCount, 1);
        expect(await consentRepo.readStatus(), CloudAiConsentStatus.accepted);
        await tester.scrollUntilVisible(
          find.byKey(const Key('ai-result')),
          200,
        );
        expect(find.textContaining('Resultado de IA: Canto en la Nube'), findsOneWidget);
      },
    );

    testWidgets(
      'MedleyFromPhotoPage blocks cloud upload when privacy notice is rejected',
      (tester) async {
        final consentRepo = InMemoryPrivacyConsentRepository(
          CloudAiConsentStatus.undecided,
        );
        final traceRepo = InMemoryAiTraceRepository();
        final medleyDigitizer = _SpyMedleyDigitizeService();
        addTearDown(consentRepo.dispose);
        addTearDown(traceRepo.dispose);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              privacyConsentRepositoryProvider.overrideWithValue(consentRepo),
              aiTraceRepositoryProvider.overrideWithValue(traceRepo),
              songRepositoryProvider.overrideWithValue(_EmptySongRepo()),
              medleyRepositoryProvider.overrideWithValue(_EmptyMedleyRepo()),
              medleyDigitizeServiceProvider.overrideWithValue(medleyDigitizer),
            ],
            child: const MaterialApp(
              home: MedleyFromPhotoPage(
                initialPhotoPaths: ['/virtual/p1.jpg', '/virtual/p2.jpg'],
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.ensureVisible(
          find.byKey(const Key('run-medley-ai-button')),
        );
        await tester.tap(find.byKey(const Key('run-medley-ai-button')));
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('cloud-ai-consent-dialog')), findsOneWidget);
        await tester.tap(find.byKey(const Key('consent-device-only-button')));
        await tester.pumpAndSettle();

        expect(medleyDigitizer.callCount, 0);
        expect(
          await consentRepo.readStatus(),
          CloudAiConsentStatus.deviceOnly,
        );
      },
    );

    testWidgets(
      'LibraryPage opens PrivacySettingsPage and lets user switch consent status',
      (tester) async {
        final consentRepo = InMemoryPrivacyConsentRepository(
          CloudAiConsentStatus.undecided,
        );
        final queueRepo = InMemoryPhotoQueueRepository();
        final themeRepo = InMemoryThemeRepository();
        final serverRepo = InMemoryAiServerRepository('https://old-tunnel.example');
        addTearDown(consentRepo.dispose);
        addTearDown(queueRepo.dispose);
        addTearDown(themeRepo.dispose);
        addTearDown(serverRepo.dispose);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              songRepositoryProvider.overrideWithValue(_EmptySongRepo()),
              photoQueueRepositoryProvider.overrideWithValue(queueRepo),
              privacyConsentRepositoryProvider.overrideWithValue(consentRepo),
              themeRepositoryProvider.overrideWithValue(themeRepo),
              aiServerRepositoryProvider.overrideWithValue(serverRepo),
              remoteDigitizeServiceProvider.overrideWithValue(
                HttpRemoteDigitizeService(
                  baseUrl: serverRepo.current,
                  resolveBaseUrl: serverRepo.readBaseUrl,
                  client: MockClient(
                    (_) async => http.Response(
                      jsonEncode({'status': 'ok'}),
                      200,
                    ),
                  ),
                ),
              ),
            ],
            child: const MaterialApp(home: LibraryPage()),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('open-privacy-settings-button')));
        await tester.pumpAndSettle();

        expect(find.byType(PrivacySettingsPage), findsOneWidget);
        expect(find.text('Sin decidir'), findsOneWidget);

        final listScrollable = find
            .descendant(
              of: find.descendant(
                of: find.byType(PrivacySettingsPage),
                matching: find.byType(ListView),
              ),
              matching: find.byType(Scrollable),
            )
            .first;

        await tester.scrollUntilVisible(
          find.byKey(const Key('consent-option-device-only')),
          200,
          scrollable: listScrollable,
        );
        await tester.tap(find.byKey(const Key('consent-option-device-only')));
        await tester.pumpAndSettle();
        expect(
          await consentRepo.readStatus(),
          CloudAiConsentStatus.deviceOnly,
        );

        await tester.scrollUntilVisible(
          find.byKey(const Key('consent-option-accepted')),
          200,
          scrollable: listScrollable,
        );
        await tester.tap(find.byKey(const Key('consent-option-accepted')));
        await tester.pumpAndSettle();
        expect(await consentRepo.readStatus(), CloudAiConsentStatus.accepted);

        await tester.scrollUntilVisible(
          find.byKey(const Key('consent-option-undecided')),
          200,
          scrollable: listScrollable,
        );
        await tester.tap(find.byKey(const Key('consent-option-undecided')));
        await tester.pumpAndSettle();
        expect(await consentRepo.readStatus(), CloudAiConsentStatus.undecided);

        await tester.scrollUntilVisible(
          find.byKey(const Key('ai-server-url-input')),
          200,
          scrollable: listScrollable,
        );
        await tester.enterText(
          find.byKey(const Key('ai-server-url-input')),
          'https://nuevo-tunel.devtunnels.ms/',
        );
        await tester.tap(find.byKey(const Key('test-ai-server-url-button')));
        await tester.pumpAndSettle();
        expect(
          find.text('Servidor IA conectado correctamente (/health ok).'),
          findsOneWidget,
        );

        await tester.tap(find.byKey(const Key('save-ai-server-url-button')));
        await tester.pumpAndSettle();
        expect(await serverRepo.readBaseUrl(), 'https://nuevo-tunel.devtunnels.ms');
        await tester.pump(const Duration(seconds: 5));
        await tester.pumpAndSettle();

        await tester.scrollUntilVisible(
          find.byKey(const Key('app-version-card')),
          200,
          scrollable: listScrollable,
        );
        await tester.ensureVisible(find.byKey(const Key('app-version-card')));
        await tester.pumpAndSettle();
        expect(find.text('v1.1.1 (build 3)'), findsOneWidget);
        await tester.tap(find.byKey(const Key('app-version-card')));
        await tester.pumpAndSettle();
        expect(find.text('Notas de versión'), findsOneWidget);
      },
    );
  });
}
