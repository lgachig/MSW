import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:musicsundayworship/data/song_repository.dart';
import 'package:musicsundayworship/features/songs/arrangement_editor_page.dart';
import 'package:musicsundayworship/features/songs/song_detail_page.dart';
import 'package:musicsundayworship/music_engine/song_structure.dart';

class _StatefulArrangementRepo implements SongRepository {
  final List<SongArrangement> _arrangements = [];
  int _nextId = 1;

  @override
  Future<SongArrangement> createArrangement(SongArrangement arrangement) async {
    final created = SongArrangement(
      id: _nextId++,
      songId: arrangement.songId,
      name: arrangement.name,
      key: arrangement.key,
      sections: arrangement.sections,
    );
    _arrangements.add(created);
    return created;
  }

  @override
  Future<List<SongArrangement>> readArrangements(int songId) async =>
      _arrangements.where((a) => a.songId == songId).toList();

  @override
  Future<SongArrangement> updateArrangement(SongArrangement arrangement) async {
    final idx = _arrangements.indexWhere((a) => a.id == arrangement.id);
    _arrangements[idx] = arrangement;
    return arrangement;
  }

  @override
  Future<SongDocument> create(SongDocument song) => throw UnimplementedError();
  @override
  Future<void> delete(int id) async {}
  @override
  Future<SongDocument?> read(int id) async => null;
  @override
  Future<List<SongDocument>> readAll() async => [];
  @override
  Future<SongDocument> update(SongDocument song) => throw UnimplementedError();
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

void main() {
  const song = SongDocument(
    id: 10,
    title: 'Tu Fidelidad',
    originalKey: 'C',
    sections: [
      SongSection(
        name: 'Verso 1',
        lines: [
          SongLine(
            content: 'Tu fidelidad es grande',
            chords: [
              ChordPlacementData(chord: 'C', position: 0),
              ChordPlacementData(chord: 'G', position: 15),
            ],
          ),
        ],
      ),
    ],
  );

  testWidgets(
    'allows changing key in setup dialog, saves arrangement, and reloads arrangement selector when revisiting SongDetailPage',
    (tester) async {
      final repo = _StatefulArrangementRepo();

      Widget buildDetail() => ProviderScope(
        overrides: [songRepositoryProvider.overrideWithValue(repo)],
        child: const MaterialApp(home: SongDetailPage(song: song)),
      );

      await tester.pumpWidget(buildDetail());
      await tester.pumpAndSettle();

      // Create arrangement and choose to change key from C to D
      await tester.tap(find.byKey(const Key('new-arrangement')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('arrangement-keep-key-chip')), findsOneWidget);
      await tester.tap(find.byKey(const Key('arrangement-change-key-chip')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('setup-key-D')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('arrangement-setup-edit-button')));
      await tester.pumpAndSettle();

      expect(find.byType(ArrangementEditorPage), findsOneWidget);
      expect(find.text('Nota: D'), findsOneWidget);

      // Chords in the editor text were transposed from C / G to D / A
      final textFields = tester.widgetList<TextField>(find.byType(TextField));
      expect(textFields.last.controller!.text, contains('D'));
      expect(textFields.last.controller!.text, contains('A'));

      await tester.tap(find.byKey(const Key('save-arrangement-appbar-button')));
      await tester.pumpAndSettle();

      // Re-mount SongDetailPage (simulates leaving and coming back)
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      await tester.pumpWidget(buildDetail());
      await tester.pumpAndSettle();

      // Arrangement selector must appear and list the saved arrangement with key
      expect(find.byKey(const Key('arrangement-selector')), findsOneWidget);
      await tester.tap(find.byKey(const Key('arrangement-selector')));
      await tester.pumpAndSettle();

      expect(find.text('Arreglo 1 (D)'), findsWidgets);
    },
  );

  testWidgets(
    'ArrangementEditorPage allows changing key on the fly and transposes chords',
    (tester) async {
      final repo = _StatefulArrangementRepo();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [songRepositoryProvider.overrideWithValue(repo)],
          child: MaterialApp(
            home: ArrangementEditorPage(
              songId: 10,
              initialName: 'Mi Arreglo',
              initialKey: 'C',
              sections: song.sections,
              song: song,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Nota: C'), findsOneWidget);

      await tester.tap(find.byKey(const Key('arrangement-change-key-button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('editor-key-E')));
      await tester.pumpAndSettle();

      expect(find.text('Nota: E'), findsOneWidget);
      final textFields = tester.widgetList<TextField>(find.byType(TextField));
      expect(textFields.last.controller!.text, contains('E'));
      expect(textFields.last.controller!.text, contains('B'));
    },
  );
}
