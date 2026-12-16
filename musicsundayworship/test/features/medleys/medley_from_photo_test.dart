import 'dart:async';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:musicsundayworship/data/ai_trace_repository.dart';
import 'package:musicsundayworship/data/database.dart';
import 'package:musicsundayworship/data/medley_repository.dart';
import 'package:musicsundayworship/data/privacy_consent_repository.dart';
import 'package:musicsundayworship/data/song_repository.dart';
import 'package:musicsundayworship/features/capture/device_ocr_service.dart';
import 'package:musicsundayworship/features/capture/ocr_models.dart';
import 'package:musicsundayworship/features/capture/remote_digitize_service.dart';
import 'package:musicsundayworship/features/medleys/medley_editor_page.dart';
import 'package:musicsundayworship/features/medleys/medley_from_photo_page.dart';
import 'package:musicsundayworship/features/medleys/medley_photo_importer.dart';
import 'package:musicsundayworship/features/medleys/medleys_page.dart';
import 'package:musicsundayworship/music_engine/music_engine.dart';

class _MultiPageFakeOcrService implements DeviceOcrService {
  _MultiPageFakeOcrService(this.pagesByPath);

  final Map<String, List<String>> pagesByPath;

  @override
  Future<OcrDocument> processImage(String imagePath) async {
    final textLines = pagesByPath[imagePath] ?? const [];
    final ocrLines = [
      for (var i = 0; i < textLines.length; i++)
        OcrLine(
          text: textLines[i],
          boundingBox: OcrBoundingBox(
            left: 0,
            top: i * 20.0,
            width: 300,
            height: 18,
          ),
          elements: const [],
        ),
    ];
    return OcrDocument(
      blocks: [
        OcrBlock(
          text: textLines.join('\n'),
          boundingBox: const OcrBoundingBox(left: 0, top: 0, width: 300, height: 300),
          lines: ocrLines,
        ),
      ],
      lines: ocrLines,
      processedLines: [
        for (final line in ocrLines)
          OcrProcessedLine(
            line: line,
            chordResult: ChordLineDetector.detect(line.text),
          ),
      ],
    );
  }

  @override
  void dispose() {}
}

class _InMemorySongRepo implements SongRepository {
  _InMemorySongRepo(List<SongDocument> initial)
      : _songs = List<SongDocument>.from(initial);

  final List<SongDocument> _songs;
  int _nextId = 100;

  @override
  Future<SongDocument> create(SongDocument song) async {
    final created = song.copyWith(id: _nextId++);
    _songs.add(created);
    return created;
  }

  @override
  Future<List<SongDocument>> readAll() async => List.unmodifiable(_songs);
  @override
  Future<SongDocument?> read(int id) async =>
      _songs.where((s) => s.id == id).firstOrNull;
  @override
  Stream<List<SongDocument>> watchAll() => Stream.value(_songs);
  @override
  Future<SongDocument> update(SongDocument song) => throw UnimplementedError();
  @override
  Future<void> delete(int id) async {}
  @override
  Future<List<SongArrangement>> readArrangements(int songId) async => [];
  @override
  Future<SongArrangement> createArrangement(SongArrangement arrangement) =>
      throw UnimplementedError();
  @override
  Future<SongArrangement> updateArrangement(SongArrangement arrangement) =>
      throw UnimplementedError();
  @override
  Future<SongDocument> updatePhotoPath(int songId, String? photoPath) =>
      throw UnimplementedError();
  @override
  Future<SongStructure> createStructure(SongStructure structure) =>
      throw UnimplementedError();
  @override
  Future<List<SongStructure>> readStructures(int songId) async => [];
  @override
  Future<SongStructure> updateStructure(SongStructure structure) =>
      throw UnimplementedError();
  @override
  Future<void> deleteStructure(int id) async {}
  @override
  Future<SongStructure> duplicateStructure(int structureId, {String? newName}) =>
      throw UnimplementedError();
  @override
  Future<SongDocument> updateTempoAndSignature(
    int songId, {
    int? tempo,
    String? timeSignature,
  }) =>
      throw UnimplementedError();
}

class _InMemoryMedleyRepo implements MedleyRepository {
  final List<MedleyPlan> _medleys = [];
  final _controller = StreamController<List<MedleyPlan>>.broadcast();
  int _nextId = 1;

  @override
  Future<MedleyPlan> create(MedleyPlan medley) async {
    final created = medley.copyWith(id: _nextId++);
    _medleys.add(created);
    _controller.add(List.unmodifiable(_medleys));
    return created;
  }

  @override
  Future<MedleyPlan?> read(int id) async =>
      _medleys.where((m) => m.id == id).firstOrNull;
  @override
  Future<List<MedleyPlan>> readAll() async => List.unmodifiable(_medleys);
  @override
  Stream<List<MedleyPlan>> watchAll() async* {
    yield List.unmodifiable(_medleys);
    yield* _controller.stream;
  }

  @override
  Future<MedleyPlan> update(MedleyPlan medley) async => medley;
  @override
  Future<void> delete(int id) async {}

  void dispose() => _controller.close();
}

void main() {
  group('MedleyPhotoImporter (SQLite integration)', () {
    late AppDatabase db;
    late DriftSongRepository songRepo;
    late DriftMedleyRepository medleyRepo;

    setUp(() {
      db = AppDatabase(executor: NativeDatabase.memory());
      songRepo = DriftSongRepository(db);
      medleyRepo = DriftMedleyRepository(db);
    });

    tearDown(() => db.close());

    test('matches existing library song and creates missing songs only upon confirmation', () async {
      final existing = await songRepo.create(
        const SongDocument(
          title: 'Alabaré',
          author: 'Himnario',
          originalKey: 'C',
          sections: [
            SongSection(name: 'Coro', lines: [SongLine(content: 'Alabaré')]),
          ],
        ),
      );

      final candidates = MedleyAgent.parsePages([
        '''
1. Alabare (C)
[Coro]
C     G
Alabaré
''',
        '''
2. Cuan Grande Es El (D)
Autor: Danilo Montero
Fuente: En Vivo
[Coro]
D     A
Cuan grande es Él
''',
      ]);

      final proposal = MedleyAgent.suggestProposal(
        candidates,
        medleyName: 'Medley Dominical',
      );
      final librarySongs = await songRepo.readAll();
      final reviewItems = MedleyPhotoImporter.buildReviewItems(
        proposal,
        librarySongs,
      );

      expect(reviewItems.length, 2);
      expect(reviewItems[0].existsInLibrary, isTrue);
      expect(reviewItems[0].matchedLibrarySong?.id, existing.id);
      expect(reviewItems[1].existsInLibrary, isFalse);
      expect(reviewItems[1].author, 'Danilo Montero');
      expect(reviewItems[1].source, 'En Vivo');

      // Nothing created yet before confirmation
      expect((await songRepo.readAll()).length, 1);
      expect((await medleyRepo.readAll()).length, 0);

      // Confirm and save
      final result = await MedleyPhotoImporter.confirmAndSave(
        medleyName: 'Medley Dominical',
        items: reviewItems,
        songRepository: songRepo,
        medleyRepository: medleyRepo,
      );

      expect(result.createdSongs.length, 1);
      expect(result.createdSongs.single.title, 'Cuan Grande Es El');
      expect((await songRepo.readAll()).length, 2); // 1 existing + 1 new
      expect(result.medley.segments.length, 2);
      expect(result.medley.segments[0].songId, existing.id);
      expect(result.medley.segments[1].songId, result.createdSongs.single.id);
    });
  });

  group('MedleyFromPhotoPage UI (MSW-43)', () {
    late _InMemorySongRepo songRepo;
    late _InMemoryMedleyRepo medleyRepo;
    late _MultiPageFakeOcrService ocrService;
    late _FakeMedleyDigitizeService aiService;

    setUp(() {
      songRepo = _InMemorySongRepo([
        const SongDocument(
          id: 1,
          title: 'Alabaré',
          author: 'Tradicional',
          originalKey: 'C',
          sections: [
            SongSection(name: 'Coro', lines: [SongLine(content: 'Alabaré')]),
          ],
        ),
      ]);
      medleyRepo = _InMemoryMedleyRepo();
      ocrService = _MultiPageFakeOcrService({
        '/tmp/medley_p1.jpg': [
          '1. Alabaré (C)',
          '[Coro]',
          'C    G',
          'Alabaré a mi Señor',
        ],
        '/tmp/medley_p2.jpg': [
          '2. Digno Es Él (D)',
          'Autor: Miel San Marcos',
          'Fuente: Proezas',
          '[Coro]',
          'D    A',
          'Digno es el Señor',
        ],
      });
      aiService = _FakeMedleyDigitizeService(
        const DigitizedMedley(
          medleyName: 'Medley de Victoria IA',
          songs: [
            DigitizedMedleySong(
              title: 'Alabaré',
              author: 'Tradicional',
              song: DigitizedSong(
                title: 'Alabaré',
                key: 'C',
                sections: [
                  DigitizedSection(
                    name: 'Coro',
                    lines: [
                      DigitizedLine(
                        text: 'Alabaré a mi Señor',
                        chords: [DigitizedChord(chord: 'C', position: 0)],
                      ),
                    ],
                  ),
                ],
              ),
            ),
            DigitizedMedleySong(
              title: 'Bueno Es Dios',
              author: 'Don Moen',
              song: DigitizedSong(
                title: 'Bueno Es Dios',
                key: 'G',
                sections: [
                  DigitizedSection(
                    name: 'Verso 1',
                    lines: [
                      DigitizedLine(
                        text: 'Bueno es Dios siempre fiel',
                        chords: [
                          DigitizedChord(chord: 'G', position: 0),
                          DigitizedChord(chord: 'D', position: 15),
                        ],
                      ),
                    ],
                  ),
                  DigitizedSection(
                    name: 'Coro',
                    lines: [
                      DigitizedLine(
                        text: 'En mi corazón',
                        chords: [DigitizedChord(chord: 'C', position: 0)],
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    });

    tearDown(() => medleyRepo.dispose());

    Widget wrap(Widget home) => ProviderScope(
      overrides: [
        aiTraceRepositoryProvider.overrideWithValue(
          InMemoryAiTraceRepository(),
        ),
        privacyConsentRepositoryProvider.overrideWithValue(
          InMemoryPrivacyConsentRepository(CloudAiConsentStatus.accepted),
        ),
        songRepositoryProvider.overrideWithValue(songRepo),
        medleyRepositoryProvider.overrideWithValue(medleyRepo),
        deviceOcrServiceProvider.overrideWithValue(ocrService),
        medleyDigitizeServiceProvider.overrideWithValue(aiService),
      ],
      child: MaterialApp(home: home),
    );

    testWidgets('opens MedleyFromPhotoPage from MedleysPage and discards without saving', (
      tester,
    ) async {
      await tester.pumpWidget(wrap(const MedleysPage()));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('medley-from-photo-button')));
      await tester.pumpAndSettle();
      expect(find.byType(MedleyFromPhotoPage), findsOneWidget);

      await tester.enterText(
        find.byKey(const Key('medley-ocr-text-input')),
        '1. Canción Descartada (C)\nC  G\nLetra',
      );
      await tester.tap(find.byKey(const Key('analyze-medley-text-button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('medley-agent-proposal-card')), findsOneWidget);

      // Discard must NOT create any song or medley
      await tester.scrollUntilVisible(
        find.byKey(const Key('discard-medley-photo-button')),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(
        find.byKey(const Key('discard-medley-photo-button')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('discard-medley-photo-button')));
      await tester.pumpAndSettle();

      expect((await songRepo.readAll()).length, 1);
      expect((await medleyRepo.readAll()).length, 0);
    });

    testWidgets(
      'digitizes multiple photos, detects library vs new songs, and saves both on confirmation',
      (tester) async {
        await tester.pumpWidget(
          wrap(
            const MedleyFromPhotoPage(
              initialPhotoPaths: ['/tmp/medley_p1.jpg', '/tmp/medley_p2.jpg'],
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Página 1'), findsOneWidget);
        expect(find.text('Página 2'), findsOneWidget);

        await tester.tap(find.byKey(const Key('run-medley-ocr-button')));
        await tester.pumpAndSettle();

        await tester.scrollUntilVisible(
          find.text('En biblioteca'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.text('En biblioteca'), findsOneWidget);
        await tester.scrollUntilVisible(
          find.text('Nueva → Biblioteca'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.text('Nueva → Biblioteca'), findsOneWidget);

        // Nothing created prior to confirmation
        expect((await songRepo.readAll()).length, 1);
        expect((await medleyRepo.readAll()).length, 0);

        await tester.scrollUntilVisible(
          find.byKey(const Key('confirm-medley-photo-button')),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.tap(find.byKey(const Key('confirm-medley-photo-button')));
        await tester.pumpAndSettle();

        // Both library song addition and medley creation happened on confirmation
        final allSongs = await songRepo.readAll();
        expect(allSongs.length, 2);
        expect(allSongs.last.title, 'Digno Es Él');
        expect(allSongs.last.author, 'Miel San Marcos');

        final allMedleys = await medleyRepo.readAll();
        expect(allMedleys.length, 1);
        expect(allMedleys.single.segments.length, 2);

        expect(find.byType(MedleyEditorPage), findsOneWidget);
      },
    );

    testWidgets(
      'improves medley with remote AI, preserves full song section/chord structure, and creates missing songs on confirmation',
      (tester) async {
        await tester.pumpWidget(
          wrap(
            const MedleyFromPhotoPage(
              initialPhotoPaths: ['/tmp/medley_p1.jpg', '/tmp/medley_p2.jpg'],
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.ensureVisible(find.byKey(const Key('run-medley-ai-button')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('run-medley-ai-button')));
        await tester.pumpAndSettle();

        expect(aiService.lastPaths, ['/tmp/medley_p1.jpg', '/tmp/medley_p2.jpg']);
        await tester.scrollUntilVisible(
          find.text('En biblioteca'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.text('En biblioteca'), findsOneWidget);

        await tester.scrollUntilVisible(
          find.text('Secciones: Verso 1 · Coro'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.text('Nueva → Biblioteca'), findsOneWidget);
        expect(find.text('Secciones: Verso 1 · Coro'), findsOneWidget);

        // Nothing saved before confirmation
        expect((await songRepo.readAll()).length, 1);
        expect((await medleyRepo.readAll()).length, 0);

        await tester.scrollUntilVisible(
          find.byKey(const Key('confirm-medley-photo-button')),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.ensureVisible(
          find.byKey(const Key('confirm-medley-photo-button')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('confirm-medley-photo-button')));
        await tester.pumpAndSettle();

        final allSongs = await songRepo.readAll();
        expect(allSongs.length, 2);
        final created = allSongs.last;
        expect(created.title, 'Bueno Es Dios');
        expect(created.author, 'Don Moen');
        expect(created.source, 'Medley digitalizado con IA');
        expect(created.originalKey, 'G');
        expect(created.sections.map((s) => s.name), ['Verso 1', 'Coro']);
        expect(
          created.sections.first.lines.first.chords.map((c) => c.chord),
          ['G', 'D'],
        );

        final allMedleys = await medleyRepo.readAll();
        expect(allMedleys.length, 1);
        expect(allMedleys.single.name, 'Medley de Victoria IA');
        expect(allMedleys.single.segments.length, 2);
        expect(find.byType(MedleyEditorPage), findsOneWidget);
      },
    );
  });
}

class _FakeMedleyDigitizeService implements MedleyDigitizeService {
  _FakeMedleyDigitizeService(this.result);

  final DigitizedMedley result;
  List<String>? lastPaths;

  @override
  Future<DigitizedMedley> digitizeMedley(List<String> imagePaths) async {
    lastPaths = List<String>.from(imagePaths);
    return result;
  }
}
