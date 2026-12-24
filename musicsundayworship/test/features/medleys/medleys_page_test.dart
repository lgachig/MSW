import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:musicsundayworship/data/medley_repository.dart';
import 'package:musicsundayworship/data/song_repository.dart';
import 'package:musicsundayworship/features/capture/offline_photo_queue.dart';
import 'package:musicsundayworship/features/library/library_page.dart';
import 'package:musicsundayworship/features/medleys/medley_editor_page.dart';
import 'package:musicsundayworship/features/medleys/medleys_page.dart';
import 'package:musicsundayworship/features/rehearsal/rehearsal_page.dart';
import 'package:musicsundayworship/music_engine/music_engine.dart';

class _FakeSongRepo implements SongRepository {
  _FakeSongRepo(this._songs);

  final List<SongDocument> _songs;

  @override
  Future<List<SongDocument>> readAll() async => _songs;
  @override
  Future<SongDocument?> read(int id) async =>
      _songs.where((s) => s.id == id).firstOrNull;
  @override
  Stream<List<SongDocument>> watchAll() => Stream.value(_songs);
  @override
  Future<SongDocument> create(SongDocument song) => throw UnimplementedError();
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

class _FakeMedleyRepo implements MedleyRepository {
  final List<MedleyPlan> _medleys = [];
  final _controller = StreamController<List<MedleyPlan>>.broadcast();
  int _nextId = 1;

  void _emit() {
    if (!_controller.isClosed) {
      _controller.add(List.unmodifiable(_medleys));
    }
  }

  @override
  Future<MedleyPlan> create(MedleyPlan medley) async {
    final created = medley.copyWith(id: _nextId++);
    _medleys.insert(0, created);
    _emit();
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
  Future<MedleyPlan> update(MedleyPlan medley) async {
    final idx = _medleys.indexWhere((m) => m.id == medley.id);
    _medleys[idx] = medley;
    _emit();
    return medley;
  }

  @override
  Future<void> delete(int id) async {
    _medleys.removeWhere((m) => m.id == id);
    _emit();
  }

  void dispose() => _controller.close();
}

void main() {
  const song1 = SongDocument(
    id: 1,
    title: 'Alabaré',
    originalKey: 'C',
    sections: [
      SongSection(
        name: 'Coro',
        lines: [
          SongLine(
            content: 'Alabaré a mi Señor',
            chords: [ChordPlacementData(chord: 'C', position: 0)],
          ),
        ],
      ),
    ],
  );
  const song2 = SongDocument(
    id: 2,
    title: 'Grande eres Tú',
    originalKey: 'C',
    sections: [
      SongSection(
        name: 'Verso 1',
        lines: [
          SongLine(
            content: 'Grande eres Tú',
            chords: [ChordPlacementData(chord: 'C', position: 0)],
          ),
        ],
      ),
      SongSection(
        name: 'Coro',
        lines: [
          SongLine(
            content: 'Gloria a Dios',
            chords: [ChordPlacementData(chord: 'G', position: 0)],
          ),
        ],
      ),
    ],
  );
  const song3 = SongDocument(
    id: 3,
    title: 'Digno',
    originalKey: 'D',
    sections: [
      SongSection(
        name: 'Puente',
        lines: [
          SongLine(
            content: 'Digno de gloria',
            chords: [ChordPlacementData(chord: 'D', position: 0)],
          ),
        ],
      ),
    ],
  );

  late _FakeSongRepo songRepo;
  late _FakeMedleyRepo medleyRepo;

  setUp(() {
    songRepo = _FakeSongRepo(const [song1, song2, song3]);
    medleyRepo = _FakeMedleyRepo();
  });

  tearDown(() => medleyRepo.dispose());

  Widget wrap(Widget home) => ProviderScope(
    overrides: [
      songRepositoryProvider.overrideWithValue(songRepo),
      medleyRepositoryProvider.overrideWithValue(medleyRepo),
      photoQueueStreamProvider.overrideWith((ref) => const Stream.empty()),
    ],
    child: MaterialApp(home: home),
  );

  testWidgets('navigates from LibraryPage to MedleysPage', (tester) async {
    await tester.pumpWidget(wrap(const LibraryPage()));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('open-medleys-button')));
    await tester.pumpAndSettle();

    expect(find.byType(MedleysPage), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(MedleysPage),
        matching: find.text('Medleys'),
      ),
      findsOneWidget,
    );
  });

  testWidgets(
    'builds a 3-song medley with bridges & key changes and launches RehearsalPage',
    (tester) async {
      await tester.pumpWidget(wrap(const MedleysPage()));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('create-first-medley')));
      await tester.pumpAndSettle();

      expect(find.byType(MedleyEditorPage), findsOneWidget);
      await tester.enterText(
        find.byKey(const Key('medley-name-input')),
        'Medley 3 Canciones',
      );

      // Add Song 1 (Alabaré in C) with Coro x2
      await tester.tap(find.byKey(const Key('add-medley-segment-button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('step-inc-0')));
      await tester.pumpAndSettle();
      expect(find.text('2x'), findsOneWidget);
      await tester.tap(find.byKey(const Key('confirm-segment-button')));
      await tester.pumpAndSettle();

      expect(find.text('Coro (2x)'), findsOneWidget);

      // Add Song 2 (Grande eres Tú, select target key D)
      await tester.tap(find.byKey(const Key('add-medley-segment-button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('segment-song-dropdown')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Grande eres Tú (C)').last);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('segment-key-D')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirm-segment-button')));
      await tester.pumpAndSettle();

      // Add Song 3 (Digno, select target key E)
      await tester.tap(find.byKey(const Key('add-medley-segment-button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('segment-song-dropdown')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Digno (D)').last);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('segment-key-E')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirm-segment-button')));
      await tester.pumpAndSettle();

      expect(find.text('Tonos: C → D → E'), findsOneWidget);

      // Add suggested modulation bridge between Song 1 and Song 2
      await tester.tap(find.byKey(const Key('add-bridge-0')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirm-bridge-button')));
      await tester.pumpAndSettle();

      expect(find.text('Modulación C → D'), findsOneWidget);

      // Repeat Song 1 at the end of the medley (bringing back an earlier song)
      await tester.tap(find.byKey(const Key('repeat-segment-0')));
      await tester.pumpAndSettle();
      expect(find.text('Tonos: C → D → E → E'), findsOneWidget);

      // Save medley
      await tester.tap(find.byKey(const Key('save-medley-button')));
      await tester.pumpAndSettle();

      expect(find.byType(MedleysPage), findsOneWidget);
      expect(find.text('Medley 3 Canciones'), findsOneWidget);

      // Play medley straight into RehearsalPage
      await tester.tap(find.byKey(const Key('play-medley-1')));
      await tester.pumpAndSettle();

      expect(find.byType(RehearsalPage), findsOneWidget);
      expect(find.text('Medley 3 Canciones'), findsOneWidget);
    },
  );
}
