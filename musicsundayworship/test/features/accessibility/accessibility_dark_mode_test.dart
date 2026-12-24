import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:musicsundayworship/data/ai_trace_repository.dart';
import 'package:musicsundayworship/data/privacy_consent_repository.dart';
import 'package:musicsundayworship/data/song_repository.dart';
import 'package:musicsundayworship/data/theme_repository.dart';
import 'package:musicsundayworship/features/capture/offline_photo_queue.dart';
import 'package:musicsundayworship/features/capture/privacy_settings_page.dart';
import 'package:musicsundayworship/features/library/library_page.dart';
import 'package:musicsundayworship/features/rehearsal/rehearsal_page.dart';
import 'package:musicsundayworship/features/songs/song_detail_page.dart';
import 'package:musicsundayworship/features/structure/song_structure_editor_page.dart';
import 'package:musicsundayworship/music_engine/music_engine.dart';
import 'package:musicsundayworship/theme/app_theme.dart';

class _AccessibilitySongRepo implements SongRepository {
  _AccessibilitySongRepo(this.songs);

  final List<SongDocument> songs;

  @override
  Stream<List<SongDocument>> watchAll() => Stream.value(songs);

  @override
  Future<List<SongDocument>> readAll() async => songs;

  @override
  Future<List<SongArrangement>> readArrangements(int songId) async => const [];

  @override
  Future<List<SongStructure>> readStructures(int songId) async => const [
    SongStructure(
      id: 1,
      songId: 1,
      name: 'Estándar',
      isDefault: true,
      items: [
        StructureItem(id: 'v1', type: SectionType.verso, name: 'Verso'),
        StructureItem(
          id: 'c1',
          type: SectionType.coro,
          name: 'Coro',
          repeatCount: 2,
        ),
      ],
    ),
  ];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

const _sampleSong = SongDocument(
  id: 1,
  title: 'Grande Es Tu Fidelidad',
  author: 'Himno Clásico',
  source: 'Himnario',
  originalKey: 'G',
  tempo: 92,
  timeSignature: '4/4',
  sections: [
    SongSection(
      name: 'Verso',
      lines: [
        SongLine(
          content: 'Oh Dios eterno tu misericordia',
          chords: [
            ChordPlacementData(chord: 'G', position: 0),
            ChordPlacementData(chord: 'D', position: 15),
          ],
        ),
      ],
    ),
    SongSection(
      name: 'Coro',
      lines: [
        SongLine(
          content: 'Tu fidelidad es grande',
          chords: [
            ChordPlacementData(chord: 'C', position: 0),
            ChordPlacementData(chord: 'G', position: 12),
          ],
        ),
      ],
    ),
  ],
);

void main() {
  group('MSW-46 Accessibility, large text, semantics, and dark theme', () {
    testWidgets(
      'supports dark mode toggle persistence and high contrast in PrivacySettingsPage',
      (tester) async {
        final themeRepo = InMemoryThemeRepository(ThemeMode.system);
        final consentRepo = InMemoryPrivacyConsentRepository(
          CloudAiConsentStatus.deviceOnly,
        );
        final queueRepo = InMemoryPhotoQueueRepository();
        final songRepo = _AccessibilitySongRepo([_sampleSong]);
        addTearDown(themeRepo.dispose);
        addTearDown(consentRepo.dispose);
        addTearDown(queueRepo.dispose);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              songRepositoryProvider.overrideWithValue(songRepo),
              photoQueueRepositoryProvider.overrideWithValue(queueRepo),
              privacyConsentRepositoryProvider.overrideWithValue(consentRepo),
              themeRepositoryProvider.overrideWithValue(themeRepo),
            ],
            child: Consumer(
              builder: (context, ref, _) {
                final mode =
                    ref.watch(appThemeModeProvider).value ?? ThemeMode.system;
                return MaterialApp(
                  theme: AppTheme.light(),
                  darkTheme: AppTheme.dark(),
                  themeMode: mode,
                  home: const LibraryPage(),
                );
              },
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('open-privacy-settings-button')));
        await tester.pumpAndSettle();

        expect(find.byType(PrivacySettingsPage), findsOneWidget);
        expect(find.byKey(const Key('theme-mode-selector')), findsOneWidget);

        // Switch to Dark Mode for low-light stage use
        await tester.tap(find.text('Oscuro'));
        await tester.pumpAndSettle();

        expect(await themeRepo.readThemeMode(), ThemeMode.dark);
        final darkContext = tester.element(find.byType(PrivacySettingsPage));
        expect(Theme.of(darkContext).brightness, Brightness.dark);
        expect(Theme.of(darkContext).colorScheme.surface, const Color(0xFF0D0F12));
        expect(tester.takeException(), isNull);

        // Switch to Light Mode
        await tester.tap(find.text('Claro'));
        await tester.pumpAndSettle();

        expect(await themeRepo.readThemeMode(), ThemeMode.light);
        final lightContext = tester.element(find.byType(PrivacySettingsPage));
        expect(Theme.of(lightContext).brightness, Brightness.light);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'renders LibraryPage and SongDetailPage cleanly at 2.0x system text scale in dark mode with Semantics labels',
      (tester) async {
        final handle = tester.ensureSemantics();
        try {
          final queueRepo = InMemoryPhotoQueueRepository();
          final traceRepo = InMemoryAiTraceRepository();
          final songRepo = _AccessibilitySongRepo([_sampleSong]);
          addTearDown(queueRepo.dispose);
          addTearDown(traceRepo.dispose);

          await tester.pumpWidget(
            ProviderScope(
              overrides: [
                songRepositoryProvider.overrideWithValue(songRepo),
                photoQueueRepositoryProvider.overrideWithValue(queueRepo),
                aiTraceRepositoryProvider.overrideWithValue(traceRepo),
              ],
              child: MaterialApp(
                theme: AppTheme.light(),
                darkTheme: AppTheme.dark(),
                themeMode: ThemeMode.dark,
                builder: (context, child) => MediaQuery(
                  data: MediaQuery.of(
                    context,
                  ).copyWith(textScaler: const TextScaler.linear(2.0)),
                  child: child!,
                ),
                home: const LibraryPage(),
              ),
            ),
          );
          await tester.pumpAndSettle();

          expect(tester.takeException(), isNull);
          expect(find.text('Grande Es Tu Fidelidad'), findsOneWidget);
          expect(
            tester
                .getSemantics(find.byKey(const Key('library-camera-button')))
                .tooltip,
            'Digitalizar desde foto',
          );
          expect(
            tester
                .getSemantics(
                  find.byKey(const Key('open-privacy-settings-button')),
                )
                .tooltip,
            'Apariencia y privacidad',
          );

          // Open SongDetailPage under 2.0x text scale + dark theme
          await tester.tap(find.text('Grande Es Tu Fidelidad'));
          await tester.pumpAndSettle();

          expect(find.byType(SongDetailPage), findsOneWidget);
          expect(tester.takeException(), isNull);
          expect(
            find.bySemanticsLabel(RegExp('Transposición actual 0 semitonos')),
            findsOneWidget,
          );
          expect(
            tester
                .getSemantics(find.byKey(const Key('start-rehearsal-mode')))
                .tooltip,
            'Modo Ensayo',
          );
        } finally {
          handle.dispose();
        }
      },
    );

    testWidgets(
      'renders RehearsalPage and SongStructureEditorPage at 2.0x system text scale in dark mode without overflow',
      (tester) async {
        final handle = tester.ensureSemantics();
        try {
          final songRepo = _AccessibilitySongRepo([_sampleSong]);
          final traceRepo = InMemoryAiTraceRepository();
          addTearDown(traceRepo.dispose);

          await tester.pumpWidget(
            ProviderScope(
              overrides: [
                songRepositoryProvider.overrideWithValue(songRepo),
                aiTraceRepositoryProvider.overrideWithValue(traceRepo),
              ],
              child: MaterialApp(
                theme: AppTheme.dark(),
                builder: (context, child) => MediaQuery(
                  data: MediaQuery.of(
                    context,
                  ).copyWith(textScaler: const TextScaler.linear(2.0)),
                  child: child!,
                ),
                home: const RehearsalPage(song: _sampleSong),
              ),
            ),
          );
          await tester.pumpAndSettle();

          expect(tester.takeException(), isNull);
          expect(find.byKey(const Key('rehearsal-beat-bar')), findsOneWidget);
          expect(find.byKey(const Key('rehearsal-control-bar')), findsOneWidget);
          expect(
            find.bySemanticsLabel(RegExp('Compás 1 de')),
            findsOneWidget,
          );
          expect(
            find.bySemanticsLabel(RegExp('Iniciar ensayo')),
            findsWidgets,
          );

          // Now verify SongStructureEditorPage at 2.0x text scale + dark mode
          await tester.pumpWidget(
            ProviderScope(
              overrides: [
                songRepositoryProvider.overrideWithValue(songRepo),
                aiTraceRepositoryProvider.overrideWithValue(traceRepo),
              ],
              child: MaterialApp(
                theme: AppTheme.dark(),
                builder: (context, child) => MediaQuery(
                  data: MediaQuery.of(
                    context,
                  ).copyWith(textScaler: const TextScaler.linear(2.0)),
                  child: child!,
                ),
                home: const SongStructureEditorPage(song: _sampleSong),
              ),
            ),
          );
          await tester.pumpAndSettle();

          expect(tester.takeException(), isNull);
          expect(find.byKey(const Key('expanded-sequence-preview')), findsOneWidget);
          expect(
            find.bySemanticsLabel(RegExp('Agregar sección Coro')),
            findsOneWidget,
          );
        } finally {
          handle.dispose();
        }
      },
    );
  });
}
