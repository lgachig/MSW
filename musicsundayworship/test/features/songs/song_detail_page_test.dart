import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:musicsundayworship/data/database.dart';
import 'package:musicsundayworship/data/song_repository.dart';
import 'package:musicsundayworship/features/rehearsal/rehearsal_page.dart';
import 'package:musicsundayworship/features/songs/arrangement_editor_page.dart';
import 'package:musicsundayworship/features/songs/song_detail_page.dart';
import 'package:musicsundayworship/features/structure/song_structure_editor_page.dart';
import 'package:musicsundayworship/music_engine/song_structure.dart';

const _song = SongDocument(
  title: 'Grande es tu amor',
  author: 'Autor',
  originalKey: 'C',
  sections: [
    SongSection(
      name: 'Sección 1',
      lines: [
        SongLine(
          content: 'Tu amor no cambia',
          chords: [
            ChordPlacementData(chord: 'C', position: 0),
            ChordPlacementData(chord: 'G', position: 8),
          ],
        ),
      ],
    ),
  ],
);

void main() {
  testWidgets('shows song metadata and positioned chords', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: SongDetailPage(song: _song)),
    );

    expect(find.text('Tono original: C'), findsOneWidget);
    expect(find.text('Tono actual: C'), findsOneWidget);

    await tester.scrollUntilVisible(find.text('Tu amor no cambia'), 200);

    expect(find.text('C       G'), findsOneWidget);
    expect(find.text('Tu amor no cambia'), findsOneWidget);
  });

  testWidgets('transposes chords up and restores the original key', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: SongDetailPage(song: _song)),
    );

    await tester.tap(find.byKey(const Key('transpose-up')));
    await tester.pump();
    expect(find.text('Tono actual: C#'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Tu amor no cambia'), 200);
    expect(find.text('C#      G#'), findsOneWidget);

    await tester.drag(find.byType(ListView), const Offset(0, 300));
    await tester.pump();
    await tester.tap(find.byKey(const Key('transpose-down')));
    await tester.pump();
    expect(find.text('Tono actual: C'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Tu amor no cambia'), 200);
    expect(find.text('C       G'), findsOneWidget);
  });

  testWidgets('updates the current key after two semitone steps', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: SongDetailPage(song: _song)),
    );

    await tester.tap(find.byKey(const Key('transpose-up')));
    await tester.tap(find.byKey(const Key('transpose-up')));
    await tester.pump();

    expect(find.byKey(const Key('current-key')), findsOneWidget);
    expect(find.text('Tono actual: D'), findsOneWidget);
  });

  testWidgets('switches rendered chords to Latin notation', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: SongDetailPage(song: _song)),
    );

    await tester.tap(find.text('Latina'));
    await tester.pump();
    await tester.scrollUntilVisible(find.text('Tu amor no cambia'), 200);
    expect(find.text('Do      Sol'), findsOneWidget);
  });

  testWidgets('updates minor current keys after transposition', (tester) async {
    const song = SongDocument(
      title: 'Canción en menor',
      originalKey: 'F#m',
      sections: [],
    );
    await tester.pumpWidget(
      const MaterialApp(home: SongDetailPage(song: song)),
    );

    for (var index = 0; index < 5; index++) {
      await tester.tap(find.byKey(const Key('transpose-up')));
    }
    await tester.pump();

    expect(find.text('Tono actual: Bm'), findsOneWidget);
  });

  testWidgets('opens structure editor from action button', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: SongDetailPage(song: _song)),
    );

    expect(find.byKey(const Key('edit-structure')), findsOneWidget);
    await tester.tap(find.byKey(const Key('edit-structure')));
    await tester.pumpAndSettle();

    expect(find.text('Editor de estructura'), findsOneWidget);
  });

  testWidgets('renders sections framed in styled cards with headers', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: SongDetailPage(song: _song)),
    );

    await tester.scrollUntilVisible(find.text('Tu amor no cambia'), 200);
    expect(find.byKey(const Key('section-card-0')), findsOneWidget);
    expect(find.text('Sección 1'), findsWidgets);
    expect(find.text('Tu amor no cambia'), findsOneWidget);
  });

  testWidgets('deletes song from detail page with confirmation dialog', (tester) async {
    const song = SongDocument(
      id: 99,
      title: 'Canción a eliminar',
      originalKey: 'D',
      sections: [],
    );
    var deletedId = -1;
    final repo = _FakeDetailSongRepository(onDelete: (id) => deletedId = id);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          songRepositoryProvider.overrideWithValue(repo),
        ],
        child: const MaterialApp(home: SongDetailPage(song: song)),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('delete-song')), findsOneWidget);

    await tester.tap(find.byKey(const Key('delete-song')));
    await tester.pumpAndSettle();

    expect(find.text('¿Eliminar canción?'), findsOneWidget);
    expect(find.byKey(const Key('confirm-delete-song-button')), findsOneWidget);

    await tester.tap(find.byKey(const Key('confirm-delete-song-button')));
    await tester.pumpAndSettle();

    expect(deletedId, equals(99));
  });

  testWidgets('renders visual metronome card within song detail', (tester) async {
    const song = SongDocument(
      id: 5,
      title: 'Canción con Metrónomo',
      originalKey: 'C',
      tempo: 115,
      timeSignature: '4/4',
      sections: [],
    );

    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(home: SongDetailPage(song: song)),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('visual-metronome-card')), findsOneWidget);
    expect(find.text('115 BPM'), findsWidgets);
    expect(find.byKey(const Key('play-metronome-button')), findsOneWidget);
    expect(find.byKey(const Key('tap-tempo-button')), findsOneWidget);
  });

  testWidgets('opens rehearsal mode page when tapping rehearsal button', (tester) async {
    const song = SongDocument(
      id: 7,
      title: 'Canción Ensayo Test',
      originalKey: 'D',
      tempo: 120,
      timeSignature: '4/4',
      sections: [
        SongSection(
          name: 'Verso',
          lines: [SongLine(content: 'Letra')],
        ),
      ],
    );

    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(home: SongDetailPage(song: song)),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('start-rehearsal-mode')), findsOneWidget);
    await tester.tap(find.byKey(const Key('start-rehearsal-mode')));
    await tester.pumpAndSettle();

    expect(find.byType(RehearsalPage), findsOneWidget);
    expect(find.byKey(const Key('current-section-card')), findsOneWidget);
  });

  testWidgets(
    'creating new arrangement with duplicated structure does not trigger DropdownButton assertion',
    (tester) async {
      final db = AppDatabase(executor: NativeDatabase.memory());
      addTearDown(db.close);
      final repo = DriftSongRepository(db);

      final createdSong = await repo.create(
        const SongDocument(
          title: 'Santo Espíritu',
          author: 'Autor',
          originalKey: 'G',
          sections: [
            SongSection(
              name: 'Verso',
              lines: [
                SongLine(
                  content: 'Ven aquí',
                  chords: [ChordPlacementData(chord: 'G', position: 0)],
                ),
              ],
            ),
            SongSection(
              name: 'Coro',
              lines: [
                SongLine(
                  content: 'Santo Espíritu',
                  chords: [ChordPlacementData(chord: 'C', position: 0)],
                ),
              ],
            ),
          ],
        ),
      );

      await repo.createStructure(
        SongStructure(
          songId: createdSong.id,
          name: 'Estructura Base',
          isDefault: true,
          items: const [
            StructureItem(id: 'v1', type: SectionType.verso, name: 'Verso'),
            StructureItem(id: 'c1', type: SectionType.coro, name: 'Coro'),
          ],
        ),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            songRepositoryProvider.overrideWithValue(repo),
          ],
          child: MaterialApp(home: SongDetailPage(song: createdSong)),
        ),
      );
      await tester.pumpAndSettle();

      // Open arrangement setup and choose "Cambiar estructura"
      await tester.tap(find.byKey(const Key('new-arrangement')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('arrangement-setup-structure-button')));
      await tester.pumpAndSettle();

      expect(find.byType(SongStructureEditorPage), findsOneWidget);

      // Duplicate structure so the song ends up with 2 distinct structures in SQLite
      await tester.tap(find.byKey(const Key('duplicate-structure-button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('save-structure-button')));
      await tester.pumpAndSettle();

      // Now save the new arrangement and return to SongDetailPage
      expect(find.byType(ArrangementEditorPage), findsOneWidget);
      await tester.tap(find.byKey(const Key('save-arrangement-appbar-button')));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.byType(SongDetailPage), findsOneWidget);
      await tester.scrollUntilVisible(
        find.byKey(const Key('song-structure-card')),
        200,
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byKey(const Key('structure-selector')), findsOneWidget);
      expect(find.textContaining('Estructura Base (Copia)'), findsWidgets);
    },
  );

  testWidgets(
    'creating a second structure directly from SongDetailPage selects it cleanly in DropdownButton',
    (tester) async {
      final db = AppDatabase(executor: NativeDatabase.memory());
      addTearDown(db.close);
      final repo = DriftSongRepository(db);

      final createdSong = await repo.create(
        const SongDocument(
          title: 'Digno es Él',
          author: 'Autor',
          originalKey: 'D',
          sections: [
            SongSection(
              name: 'Verso',
              lines: [SongLine(content: 'Digno es el Cordero')],
            ),
          ],
        ),
      );

      await repo.createStructure(
        SongStructure(
          songId: createdSong.id,
          name: 'Original',
          isDefault: true,
          items: const [
            StructureItem(id: 'v1', type: SectionType.verso, name: 'Verso'),
          ],
        ),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            songRepositoryProvider.overrideWithValue(repo),
          ],
          child: MaterialApp(home: SongDetailPage(song: createdSong)),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('edit-structure')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('duplicate-structure-button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('save-structure-button')));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      await tester.scrollUntilVisible(
        find.byKey(const Key('song-structure-card')),
        200,
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byKey(const Key('structure-selector')), findsOneWidget);
      expect(find.textContaining('Original (Copia)'), findsWidgets);
    },
  );
}

class _FakeDetailSongRepository implements SongRepository {
  _FakeDetailSongRepository({this.onDelete});

  final void Function(int id)? onDelete;

  @override
  Future<SongDocument> create(SongDocument song) => throw UnimplementedError();
  @override
  Future<void> delete(int id) async => onDelete?.call(id);
  @override
  Future<List<SongArrangement>> readArrangements(int songId) async => [];
  @override
  Future<SongDocument?> read(int id) async => null;
  @override
  Future<List<SongDocument>> readAll() async => [];
  @override
  Future<SongDocument> update(SongDocument song) => throw UnimplementedError();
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
  Future<SongStructure> createStructure(SongStructure s) =>
      throw UnimplementedError();
  @override
  Future<List<SongStructure>> readStructures(int songId) async => [];
  @override
  Future<SongStructure> updateStructure(SongStructure s) =>
      throw UnimplementedError();
  @override
  Future<void> deleteStructure(int id) async {}
  @override
  Future<SongStructure> duplicateStructure(int id, {String? newName}) =>
      throw UnimplementedError();
  @override
  Future<SongDocument> updateTempoAndSignature(
    int songId, {
    int? tempo,
    String? timeSignature,
  }) =>
      throw UnimplementedError();
  @override
  Stream<List<SongDocument>> watchAll() => const Stream.empty();
}
