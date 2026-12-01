import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:musicsundayworship/data/database.dart';
import 'package:musicsundayworship/data/playlist_repository.dart';
import 'package:musicsundayworship/data/song_repository.dart';

void main() {
  late AppDatabase database;
  late DriftSongRepository songRepository;
  late DriftPlaylistRepository playlistRepository;

  setUp(() {
    database = AppDatabase(executor: NativeDatabase.memory());
    songRepository = DriftSongRepository(database);
    playlistRepository = DriftPlaylistRepository(database);
  });

  tearDown(() async {
    await database.close();
  });

  Future<List<SongDocument>> seedSongs() async {
    final s1 = await songRepository.create(
      const SongDocument(title: 'Abre mis ojos', originalKey: 'E'),
    );
    final s2 = await songRepository.create(
      const SongDocument(title: 'Cuan grande es Dios', originalKey: 'C'),
    );
    final s3 = await songRepository.create(
      const SongDocument(title: 'Digno es el Señor', originalKey: 'G'),
    );
    return [s1, s2, s3];
  }

  test('creates, reads, and orders playlists by serviceDate descending', () async {
    final songs = await seedSongs();
    final older = await playlistRepository.create(
      ServicePlaylist(
        name: 'Domingo Anterior',
        serviceDate: DateTime(2026, 11, 29, 12),
        items: [
          PlaylistSongItem(songId: songs[0].id!, position: 0, assignedKey: 'D'),
        ],
      ),
    );
    final newer = await playlistRepository.create(
      ServicePlaylist(
        name: 'Próximo Domingo',
        serviceDate: DateTime(2026, 12, 6, 12),
        notes: 'Servicio de Santa Cena',
        items: [
          PlaylistSongItem(songId: songs[1].id!, position: 0, assignedKey: 'D'),
          PlaylistSongItem(songId: songs[2].id!, position: 1),
        ],
      ),
    );

    final all = await playlistRepository.readAll();
    expect(all.map((p) => p.id), [newer.id, older.id]);
    expect(all.first.notes, 'Servicio de Santa Cena');
    expect(all.first.items.map((i) => i.song?.title), [
      'Cuan grande es Dios',
      'Digno es el Señor',
    ]);
    expect(all.first.items[0].effectiveKey, 'D');
    expect(all.first.items[1].effectiveKey, 'G');
  });

  test('duplicating a playlist preserves exact song order and assigned keys', () async {
    final songs = await seedSongs();
    final original = await playlistRepository.create(
      ServicePlaylist(
        name: 'Domingo AM',
        serviceDate: DateTime(2026, 12, 6, 12),
        notes: 'Set completo',
        items: [
          PlaylistSongItem(songId: songs[2].id!, position: 0, assignedKey: 'A'),
          PlaylistSongItem(songId: songs[0].id!, position: 1, assignedKey: 'D'),
          PlaylistSongItem(songId: songs[1].id!, position: 2, assignedKey: 'Eb'),
        ],
      ),
    );

    final duplicated = await playlistRepository.duplicate(
      original.id!,
      newName: 'Domingo 13 Dic',
      newServiceDate: DateTime(2026, 12, 13, 12),
    );

    expect(duplicated.id, isNot(original.id));
    expect(duplicated.name, 'Domingo 13 Dic');
    expect(duplicated.serviceDate, DateTime(2026, 12, 13, 12));
    expect(duplicated.notes, 'Set completo');
    expect(
      duplicated.items.map((i) => (i.songId, i.position, i.assignedKey)).toList(),
      [
        (songs[2].id!, 0, 'A'),
        (songs[0].id!, 1, 'D'),
        (songs[1].id!, 2, 'Eb'),
      ],
    );

    // Modifying the duplicate leaves the original untouched
    await playlistRepository.update(
      duplicated.copyWith(
        items: [
          duplicated.items[0].copyWith(assignedKey: 'G'),
        ],
      ),
    );

    final reloadedOriginal = await playlistRepository.read(original.id!);
    expect(reloadedOriginal!.items.length, 3);
    expect(reloadedOriginal.items[0].assignedKey, 'A');
  });

  test('updates song order and assigned keys, and cascades delete safely', () async {
    final songs = await seedSongs();
    final playlist = await playlistRepository.create(
      ServicePlaylist(
        name: 'Vigilia',
        serviceDate: DateTime(2026, 12, 4, 19),
        items: [
          PlaylistSongItem(songId: songs[0].id!, position: 0, assignedKey: 'E'),
          PlaylistSongItem(songId: songs[1].id!, position: 1, assignedKey: 'C'),
        ],
      ),
    );

    final reordered = await playlistRepository.update(
      playlist.copyWith(
        items: [
          playlist.items[1].copyWith(position: 0, assignedKey: 'Bb'),
          playlist.items[0].copyWith(position: 1, assignedKey: 'F'),
        ],
      ),
    );

    expect(
      reordered.items.map((i) => (i.songId, i.position, i.assignedKey)).toList(),
      [(songs[1].id!, 0, 'Bb'), (songs[0].id!, 1, 'F')],
    );

    await playlistRepository.delete(playlist.id!);
    expect(await playlistRepository.read(playlist.id!), isNull);
    // Songs in library remain intact
    expect((await songRepository.readAll()).length, 3);
  });

  test('persists playlists offline to local SQLite file without network', () async {
    final tempDir = await Directory.systemTemp.createTemp('msw_playlist_offline_');
    addTearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });
    final dbFile = File('${tempDir.path}/playlists.sqlite');

    final db1 = AppDatabase(executor: NativeDatabase(dbFile));
    final songRepo1 = DriftSongRepository(db1);
    final playlistRepo1 = DriftPlaylistRepository(db1);
    final song = await songRepo1.create(
      const SongDocument(title: 'Rey de Reyes', originalKey: 'D'),
    );
    final created = await playlistRepo1.create(
      ServicePlaylist(
        name: 'Servicio Sin Internet',
        serviceDate: DateTime(2026, 12, 6, 12),
        items: [
          PlaylistSongItem(songId: song.id!, position: 0, assignedKey: 'C'),
        ],
      ),
    );
    await db1.close();

    // Reopen fresh DB instance from disk
    final db2 = AppDatabase(executor: NativeDatabase(dbFile));
    final playlistRepo2 = DriftPlaylistRepository(db2);
    final loaded = await playlistRepo2.read(created.id!);
    await db2.close();

    expect(loaded, isNotNull);
    expect(loaded!.name, 'Servicio Sin Internet');
    expect(loaded.items.single.song?.title, 'Rey de Reyes');
    expect(loaded.items.single.assignedKey, 'C');
  });

  test('watchAll emits initial list and subsequent changes', () async {
    final songs = await seedSongs();
    final emissions = <List<ServicePlaylist>>[];
    final sub = playlistRepository.watchAll().listen(emissions.add);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(emissions.last, isEmpty);

    final created = await playlistRepository.create(
      ServicePlaylist(
        name: 'Domingo Stream',
        serviceDate: DateTime(2026, 12, 6, 12),
        items: [PlaylistSongItem(songId: songs[0].id!, position: 0)],
      ),
    );
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(emissions.last.length, 1);
    expect(emissions.last.single.name, 'Domingo Stream');

    await playlistRepository.duplicate(created.id!);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(emissions.last.length, 2);

    await sub.cancel();
  });

  test('MSW-41: PreparedServicePlaylist transposes all songs on load and computes semitone diff', () async {
    final specs = [
      (title: 'Canción 1', orig: 'C', church: 'D', expectedDiff: 2, expectedChord: 'D'),
      (title: 'Canción 2', orig: 'G', church: 'F', expectedDiff: -2, expectedChord: 'F'),
      (title: 'Canción 3', orig: 'E', church: 'G', expectedDiff: 3, expectedChord: 'G'),
      (title: 'Canción 4', orig: 'A', church: 'Ab', expectedDiff: -1, expectedChord: 'Ab'),
      (title: 'Canción 5', orig: 'D', church: 'D', expectedDiff: 0, expectedChord: 'D'),
    ];

    final items = <PlaylistSongItem>[];
    for (var i = 0; i < specs.length; i++) {
      final s = specs[i];
      final createdSong = await songRepository.create(
        SongDocument(
          title: s.title,
          originalKey: s.orig,
          sections: [
            SongSection(
              name: 'Verso 1',
              lines: [
                SongLine(
                  content: 'Letra ${s.title}',
                  chords: [ChordPlacementData(chord: s.orig, position: 0)],
                ),
              ],
            ),
          ],
        ),
      );
      items.add(
        PlaylistSongItem(
          songId: createdSong.id!,
          position: i,
          assignedKey: s.church,
        ),
      );
    }

    final playlist = await playlistRepository.create(
      ServicePlaylist(
        name: 'Domingo 5 Canciones',
        serviceDate: DateTime(2026, 12, 13, 12),
        items: items,
      ),
    );

    final loaded = await playlistRepository.read(playlist.id!);
    final prepared = PreparedServicePlaylist.fromPlaylist(loaded!);

    expect(prepared.entries.length, 5);
    expect(prepared.transposedCount, 4);
    for (var i = 0; i < specs.length; i++) {
      final entry = prepared.entries[i];
      expect(entry.originalKey, specs[i].orig);
      expect(entry.churchKey, specs[i].church);
      expect(entry.semitoneDifference, specs[i].expectedDiff);
      expect(
        entry.transposedSong!.sections.single.lines.single.chords.single.chord,
        specs[i].expectedChord,
      );
    }
  });
}
