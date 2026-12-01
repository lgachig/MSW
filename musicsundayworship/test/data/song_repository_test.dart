import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:musicsundayworship/data/database.dart';
import 'package:musicsundayworship/data/song_repository.dart';
import 'package:musicsundayworship/music_engine/song_structure.dart';

void main() {
  late AppDatabase database;
  late DriftSongRepository repository;

  setUp(() {
    database = AppDatabase(executor: NativeDatabase.memory());
    repository = DriftSongRepository(database);
  });

  tearDown(() => database.close());

  test('creates and reads a complete song', () async {
    final created = await repository.create(
      const SongDocument(
        title: 'Santo',
        author: 'Autor',
        sections: [
          SongSection(
            name: 'Verso',
            lines: [
              SongLine(
                content: 'Tu amor no cambia',
                chords: [ChordPlacementData(chord: 'G')],
              ),
            ],
          ),
        ],
      ),
    );

    final loaded = await repository.read(created.id!);
    expect(loaded?.title, 'Santo');
    expect(loaded?.sections.single.lines.single.chords.single.chord, 'G');
  });

  test('persists author, source and song settings', () async {
    final created = await repository.create(
      const SongDocument(
        title: 'Fuente',
        author: 'Autor visible',
        source: 'Libro de cantos',
        originalKey: 'D',
        tempo: 92,
        timeSignature: '4/4',
      ),
    );

    final loaded = await repository.read(created.id!);
    expect(loaded?.author, 'Autor visible');
    expect(loaded?.source, 'Libro de cantos');
    expect(loaded?.originalKey, 'D');
    expect(loaded?.tempo, 92);
    expect(loaded?.timeSignature, '4/4');
  });

  test('watchAll emits the initial library state', () async {
    expect(await repository.watchAll().first, isEmpty);

    await repository.create(const SongDocument(title: 'Nueva canción'));

    expect((await repository.watchAll().first).single.title, 'Nueva canción');
  });

  test('updates content and metadata as one document', () async {
    final created = await repository.create(
      const SongDocument(title: 'Borrador'),
    );
    final updated = await repository.update(
      created.copyWith(sections: const [SongSection(name: 'Coro')]),
    );

    expect(updated.title, 'Borrador');
    expect(updated.sections.single.name, 'Coro');
    expect((await repository.readAll()).single.sections.single.name, 'Coro');
  });

  test('deleting a song removes sections, lines and chords', () async {
    final created = await repository.create(
      const SongDocument(
        title: 'Eliminar',
        sections: [
          SongSection(
            name: 'Verso',
            lines: [
              SongLine(
                content: 'Texto',
                chords: [ChordPlacementData(chord: 'Am')],
              ),
            ],
          ),
        ],
      ),
    );

    await repository.delete(created.id!);

    expect(await repository.read(created.id!), isNull);
    expect(await database.select(database.sections).get(), isEmpty);
    expect(await database.select(database.lines).get(), isEmpty);
    expect(await database.select(database.chordPlacements).get(), isEmpty);
  });

  test('stores arrangements separately from the original song', () async {
    final created = await repository.create(
      const SongDocument(
        title: 'Original',
        sections: [
          SongSection(
            name: 'Verso',
            lines: [
              SongLine(
                content: 'Letra original',
                chords: [ChordPlacementData(chord: 'C')],
              ),
            ],
          ),
        ],
      ),
    );

    final arrangement = await repository.createArrangement(
      SongArrangement(
        songId: created.id!,
        name: 'Capo 2',
        sections: const [
          SongSection(
            name: 'Verso',
            lines: [
              SongLine(
                content: 'Letra arreglada',
                chords: [ChordPlacementData(chord: 'D')],
              ),
            ],
          ),
        ],
      ),
    );

    final edited = await repository.updateArrangement(
      SongArrangement(
        id: arrangement.id,
        songId: created.id!,
        name: 'Capo 2 editado',
        sections: const [
          SongSection(
            name: 'Verso',
            lines: [
              SongLine(
                content: 'Letra arreglada',
                chords: [ChordPlacementData(chord: 'E')],
              ),
            ],
          ),
        ],
      ),
    );

    expect(edited.name, 'Capo 2 editado');
    expect(
      (await repository.readArrangements(created.id!))
          .single
          .sections
          .single
          .lines
          .single
          .chords
          .single
          .chord,
      'E',
    );
    expect(
      (await repository.read(created.id!))!
          .sections
          .single
          .lines
          .single
          .chords
          .single
          .chord,
      'C',
    );
  });

  test('arrangements and structures coexist cleanly and persist arrangement key', () async {
    final song = await repository.create(
      const SongDocument(
        title: 'Con Estructura y Arreglo',
        originalKey: 'C',
        sections: [
          SongSection(name: 'Verso 1', lines: [SongLine(content: 'Letra')]),
        ],
      ),
    );

    await repository.createStructure(
      SongStructure(
        songId: song.id,
        name: 'Predeterminada',
        items: const [
          StructureItem(
            id: 'v1',
            type: SectionType.verso,
            name: 'Verso 1',
          ),
        ],
      ),
    );

    await repository.createArrangement(
      SongArrangement(
        songId: song.id!,
        name: 'Arreglo en D',
        key: 'D',
        sections: const [
          SongSection(
            name: 'Verso 1',
            lines: [
              SongLine(
                content: 'Letra',
                chords: [ChordPlacementData(chord: 'D')],
              ),
            ],
          ),
        ],
      ),
    );

    final arrangements = await repository.readArrangements(song.id!);
    final structures = await repository.readStructures(song.id!);

    expect(arrangements.length, 1);
    expect(arrangements.single.name, 'Arreglo en D');
    expect(arrangements.single.key, 'D');

    expect(structures.length, 1);
    expect(structures.single.name, 'Predeterminada');
  });
}
