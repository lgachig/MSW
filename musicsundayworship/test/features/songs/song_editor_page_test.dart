import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:musicsundayworship/data/song_repository.dart';
import 'package:musicsundayworship/music_engine/song_structure.dart';
import 'package:musicsundayworship/features/songs/song_editor_page.dart';

class _FakeSongRepository implements SongRepository {
  _FakeSongRepository();

  SongDocument? song;

  @override
  Future<SongDocument> create(SongDocument value) async =>
      song = value.copyWith(id: 1);
  @override
  Future<void> delete(int id) async {}
  @override
  Future<List<SongArrangement>> readArrangements(int songId) async => [];
  @override
  Future<SongDocument?> read(int id) async => song;
  @override
  Future<List<SongDocument>> readAll() async => song == null ? [] : [song!];
  @override
  Stream<List<SongDocument>> watchAll() =>
      Stream.value(song == null ? <SongDocument>[] : [song!]);
  @override
  Future<SongDocument> update(SongDocument value) async => song = value;
  @override
  Future<SongArrangement> createArrangement(SongArrangement arrangement) =>
      Future.value(
        SongArrangement(
          id: 1,
          songId: arrangement.songId,
          name: arrangement.name,
          sections: arrangement.sections,
        ),
      );
  @override
  Future<SongArrangement> updateArrangement(SongArrangement arrangement) =>
      Future.value(arrangement);
  @override
  Future<SongDocument> updatePhotoPath(int songId, String? photoPath) async =>
      (await read(songId))!.copyWith(photoPath: photoPath);
  @override
  Future<SongStructure> createStructure(SongStructure s) async => s;
  @override
  Future<List<SongStructure>> readStructures(int songId) async => [];
  @override
  Future<SongStructure> updateStructure(SongStructure s) async => s;
  @override
  Future<void> deleteStructure(int id) async {}
  @override
  Future<SongStructure> duplicateStructure(int id, {String? newName}) async =>
      SongStructure(name: newName ?? 'Copia');
  @override
  Future<SongDocument> updateTempoAndSignature(
    int songId, {
    int? tempo,
    String? timeSignature,
  }) async =>
      (await read(songId))!.copyWith(
        tempo: tempo,
        timeSignature: timeSignature,
      );
}

class _FailingSongRepository extends _FakeSongRepository {
  _FailingSongRepository() : super();

  @override
  Future<SongDocument> create(SongDocument value) =>
      Future<SongDocument>.error(StateError('storage unavailable'));
}

class _EditorHost extends StatelessWidget {
  const _EditorHost();

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Column(
      children: [
        ElevatedButton(
          key: const Key('create-song'),
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => const SongEditorPage()),
          ),
          child: const Text('Crear'),
        ),
        ElevatedButton(
          key: const Key('edit-song'),
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => const SongEditorPage(songId: 1),
            ),
          ),
          child: const Text('Editar'),
        ),
      ],
    ),
  );
}

void main() {
  testWidgets('shows the OCR title, detected key and extracted lyrics', (
    tester,
  ) async {
    const extractedLyrics = 'G       C\nTu amor no cambia';
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          songRepositoryProvider.overrideWithValue(_FakeSongRepository()),
        ],
        child: const MaterialApp(
          home: SongEditorPage(
            initialTitle: 'Canción OCR',
            initialKey: 'G',
            initialLyrics: extractedLyrics,
          ),
        ),
      ),
    );

    final fields = tester.widgetList<TextFormField>(find.byType(TextFormField));
    expect(fields.elementAt(0).controller!.text, 'Canción OCR');
    expect(fields.elementAt(3).controller!.text, 'G');
    expect(fields.last.controller!.text, extractedLyrics);
  });

  test('parses chord lines into placements above lyric lines', () {
    final sections = SongTextParser.parse('G       C\nTu amor no cambia');

    expect(sections.single.lines.single.content, 'Tu amor no cambia');
    expect(sections.single.lines.single.chords.map((chord) => chord.chord), [
      'G',
      'C',
    ]);
  });

  test('formats chord placements with their original columns', () {
    final sections = SongTextParser.parse('A       E/G#       F#m\nLetra');

    expect(SongTextParser.format(sections), 'A       E/G#       F#m\nLetra');
  });

  test('preserves AI section names when editing and saving chord text', () {
    const input =
        '## Coro\nG       C\nTu amor permanece\n\n## Puente\nD\nSiempre fiel';
    final sections = SongTextParser.parse(input);

    expect(sections.map((section) => section.name), ['Coro', 'Puente']);
    expect(SongTextParser.format(sections), input);
  });

  test('preserves punctuation between chord placements', () {
    final sections = SongTextParser.parse('A       .       E\nLetra');

    expect(SongTextParser.format(sections), 'A       .       E\nLetra');
  });

  test('preserves punctuation attached to chords and remaining spacing', () {
    final withPunctuation = SongTextParser.parse('.A       E.\nLetra');
    final withoutPunctuation = SongTextParser.parse('A       E\nLetra');

    expect(SongTextParser.format(withPunctuation), '.A       E.\nLetra');
    expect(SongTextParser.format(withoutPunctuation), 'A       E\nLetra');
  });

  test('keeps the exact spacing from the reported chord line', () {
    const input = 'A.          F#m\nLetra';
    final sections = SongTextParser.parse(input);

    expect(SongTextParser.format(sections), input);
    expect(
      sections.single.lines.single.chords
          .map((chord) => (chord.chord, chord.position))
          .toList(),
      [('A', 0), ('.', 1), ('F#m', 12)],
    );
  });

  testWidgets('uses a monospaced font for pasted chord text', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          songRepositoryProvider.overrideWithValue(_FakeSongRepository()),
        ],
        child: const MaterialApp(home: SongEditorPage()),
      ),
    );

    final lyricsField = tester.widget<TextField>(
      find.descendant(
        of: find.byType(TextFormField).last,
        matching: find.byType(TextField),
      ),
    );

    expect(lyricsField.style?.fontFamily, 'monospace');
  });

  testWidgets('requires title and key before saving', (tester) async {
    final repository = _FakeSongRepository();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [songRepositoryProvider.overrideWithValue(repository)],
        child: const MaterialApp(home: SongEditorPage()),
      ),
    );

    await tester.pump();
    await tester.scrollUntilVisible(
      find.byType(FilledButton),
      500,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.byType(FilledButton));
    await tester.pump();
    await tester.drag(find.byType(Scrollable).first, const Offset(0, 500));
    await tester.pump();
    expect(find.text('Ingresa el título'), findsOneWidget);
    expect(find.text('Ingresa el tono'), findsOneWidget);
    expect(repository.song, isNull);
  });

  testWidgets('saves metadata and pasted content', (tester) async {
    final repository = _FakeSongRepository();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [songRepositoryProvider.overrideWithValue(repository)],
        child: const MaterialApp(home: SongEditorPage()),
      ),
    );
    await tester.pump();
    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'Nueva');
    await tester.enterText(fields.at(1), 'Autor');
    await tester.enterText(fields.at(2), 'Fuente');
    await tester.enterText(fields.at(3), 'G');
    await tester.enterText(fields.at(6), 'G\nLetra');
    await tester.scrollUntilVisible(
      find.byType(FilledButton),
      500,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.byType(FilledButton));
    await tester.pumpAndSettle();

    expect(repository.song?.author, 'Autor');
    expect(repository.song?.source, 'Fuente');
    expect(repository.song?.sections.single.lines.single.content, 'Letra');
  });

  testWidgets('saves the pasted chord columns without rebuilding the text', (
    tester,
  ) async {
    final repository = _FakeSongRepository();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [songRepositoryProvider.overrideWithValue(repository)],
        child: const MaterialApp(home: SongEditorPage()),
      ),
    );
    await tester.pump();
    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'Nueva');
    await tester.enterText(fields.at(3), 'G');
    await tester.enterText(fields.at(6), 'A.          F#m\nLetra');
    await tester.scrollUntilVisible(
      find.byType(FilledButton),
      500,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.byType(FilledButton));
    await tester.pumpAndSettle();

    expect(
      SongTextParser.format(repository.song!.sections),
      'A.          F#m\nLetra',
    );
  });

  testWidgets('saves pasted spacing without punctuation', (tester) async {
    final repository = _FakeSongRepository();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [songRepositoryProvider.overrideWithValue(repository)],
        child: const MaterialApp(home: SongEditorPage()),
      ),
    );
    await tester.pump();
    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'Nueva');
    await tester.enterText(fields.at(3), 'G');
    await tester.enterText(fields.at(6), 'A          F#m\nLetra');
    await tester.scrollUntilVisible(
      find.byType(FilledButton),
      500,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.byType(FilledButton));
    await tester.pumpAndSettle();

    expect(
      SongTextParser.format(repository.song!.sections),
      'A          F#m\nLetra',
    );
  });

  testWidgets('creates and edits an existing song', (tester) async {
    final repository = _FakeSongRepository();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [songRepositoryProvider.overrideWithValue(repository)],
        child: const MaterialApp(home: _EditorHost()),
      ),
    );
    await tester.pump();
    await tester.tap(find.byKey(const Key('create-song')));
    await tester.pumpAndSettle();
    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'Original');
    await tester.enterText(fields.at(3), 'G');
    await tester.scrollUntilVisible(
      find.byType(FilledButton),
      500,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.byType(FilledButton));
    await tester.pumpAndSettle();

    expect(repository.song?.id, 1);
    expect(repository.song?.title, 'Original');

    await tester.tap(find.byKey(const Key('edit-song')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).at(0), 'Editada');
    tester.testTextInput.hide();
    await tester.pump();
    await tester.scrollUntilVisible(
      find.byType(FilledButton),
      500,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.byType(FilledButton));
    await tester.pumpAndSettle();

    expect(repository.song?.id, 1);
    expect(repository.song?.title, 'Editada');
  });

  testWidgets('shows persistence errors in the UI', (tester) async {
    final repository = _FailingSongRepository();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [songRepositoryProvider.overrideWithValue(repository)],
        child: const MaterialApp(home: SongEditorPage()),
      ),
    );
    await tester.pump();
    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'Nueva');
    await tester.enterText(fields.at(3), 'G');
    await tester.scrollUntilVisible(
      find.byType(FilledButton),
      500,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.byType(FilledButton));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('song-save-error')), findsOneWidget);
    expect(find.textContaining('No se pudo guardar'), findsOneWidget);
  });

  test('detects bracketed and colon section headers without ## prefix', () {
    const input = '[Verso 1]\nG\nLinea uno\n\nCoro:\nC\nLinea coro';
    final sections = SongTextParser.parse(input);

    expect(sections.map((section) => section.name), ['Verso 1', 'Coro']);
  });

  test(
    'parseWithAutoSections infers Verso and Coro for unlabeled stanzas',
    () {
      const input =
          'Primera estrofa linea uno\nPrimera estrofa linea dos\n\n'
          'Alabamos tu nombre Dios\nPor siempre fiel\n\n'
          'Segunda estrofa linea uno\nSegunda estrofa linea dos\n\n'
          'Alabamos tu nombre Dios\nPor siempre fiel';

      final sections = SongTextParser.parseWithAutoSections(input);

      expect(
        sections.map((section) => section.name).toList(),
        ['Verso 1', 'Coro', 'Verso 2', 'Coro'],
      );
    },
  );

  testWidgets(
    'auto-splits unlabeled stanzas when tapping Sugerir estructura',
    (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            songRepositoryProvider.overrideWithValue(_FakeSongRepository()),
          ],
          child: const MaterialApp(home: SongEditorPage()),
        ),
      );
      await tester.pump();

      const rawLyrics =
          'Primera estrofa linea uno\nPrimera estrofa linea dos\n\n'
          'Alabamos tu nombre Dios\nPor siempre fiel\n\n'
          'Segunda estrofa linea uno\nSegunda estrofa linea dos\n\n'
          'Alabamos tu nombre Dios\nPor siempre fiel';

      final fields = find.byType(TextFormField);
      await tester.enterText(fields.at(6), rawLyrics);
      await tester.pump();

      final autoSplitButton = find.byKey(
        const Key('auto-split-sections-button'),
      );
      await tester.scrollUntilVisible(
        autoSplitButton,
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(autoSplitButton);
      await tester.pumpAndSettle();

      final lyricsController = tester
          .widget<TextFormField>(find.byType(TextFormField).last)
          .controller!;
      expect(lyricsController.text, contains('## Verso 1'));
      expect(lyricsController.text, contains('## Coro'));
      expect(lyricsController.text, contains('## Verso 2'));
    },
  );
}
