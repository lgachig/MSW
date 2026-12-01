import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:musicsundayworship/data/playlist_repository.dart';
import 'package:musicsundayworship/data/song_repository.dart';
import 'package:musicsundayworship/features/capture/offline_photo_queue.dart';
import 'package:musicsundayworship/features/library/library_page.dart';
import 'package:musicsundayworship/features/playlists/playlist_detail_page.dart';
import 'package:musicsundayworship/features/playlists/playlist_setlist_page.dart';
import 'package:musicsundayworship/features/playlists/playlists_page.dart';
import 'package:musicsundayworship/features/songs/song_detail_page.dart';
import 'package:musicsundayworship/music_engine/song_structure.dart';

class _FakeSongRepository implements SongRepository {
  _FakeSongRepository(this._songs);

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

class _FakePlaylistRepository implements PlaylistRepository {
  _FakePlaylistRepository(this._songs);

  final List<SongDocument> _songs;
  final List<ServicePlaylist> _playlists = [];
  final _controller = StreamController<List<ServicePlaylist>>.broadcast();
  int _nextId = 1;
  int _nextItemId = 1;

  List<PlaylistSongItem> _hydrate(List<PlaylistSongItem> items) {
    return [
      for (var i = 0; i < items.length; i++)
        PlaylistSongItem(
          id: items[i].id ?? _nextItemId++,
          songId: items[i].songId,
          position: i,
          assignedKey: items[i].assignedKey,
          song: items[i].song ??
              _songs.where((s) => s.id == items[i].songId).firstOrNull,
        ),
    ];
  }

  void _emit() {
    if (!_controller.isClosed) {
      _controller.add(List.unmodifiable(_playlists));
    }
  }

  @override
  Future<ServicePlaylist> create(ServicePlaylist playlist) async {
    final created = ServicePlaylist(
      id: _nextId++,
      name: playlist.name,
      serviceDate: playlist.serviceDate,
      notes: playlist.notes,
      items: _hydrate(playlist.items),
    );
    _playlists.insert(0, created);
    _emit();
    return created;
  }

  @override
  Future<ServicePlaylist?> read(int id) async =>
      _playlists.where((p) => p.id == id).firstOrNull;

  @override
  Future<List<ServicePlaylist>> readAll() async => List.unmodifiable(_playlists);

  @override
  Stream<List<ServicePlaylist>> watchAll() async* {
    yield List.unmodifiable(_playlists);
    yield* _controller.stream;
  }

  @override
  Future<ServicePlaylist> update(ServicePlaylist playlist) async {
    final idx = _playlists.indexWhere((p) => p.id == playlist.id);
    final updated = playlist.copyWith(items: _hydrate(playlist.items));
    _playlists[idx] = updated;
    _emit();
    return updated;
  }

  @override
  Future<void> delete(int id) async {
    _playlists.removeWhere((p) => p.id == id);
    _emit();
  }

  @override
  Future<ServicePlaylist> duplicate(
    int playlistId, {
    String? newName,
    DateTime? newServiceDate,
  }) async {
    final original = (await read(playlistId))!;
    return create(
      ServicePlaylist(
        name: (newName != null && newName.trim().isNotEmpty)
            ? newName.trim()
            : '${original.name} (copia)',
        serviceDate:
            newServiceDate ?? original.serviceDate.add(const Duration(days: 7)),
        notes: original.notes,
        items: [
          for (var i = 0; i < original.items.length; i++)
            PlaylistSongItem(
              songId: original.items[i].songId,
              position: i,
              assignedKey: original.items[i].assignedKey,
              song: original.items[i].song,
            ),
        ],
      ),
    );
  }

  void dispose() => _controller.close();
}

void main() {
  const song1 = SongDocument(
    id: 1,
    title: 'Grande es tu amor',
    author: 'Autor 1',
    originalKey: 'C',
    sections: [
      SongSection(
        name: 'Verso 1',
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
  const song2 = SongDocument(
    id: 2,
    title: 'Rey de Reyes',
    author: 'Autor 2',
    originalKey: 'G',
  );

  late _FakeSongRepository songRepo;
  late _FakePlaylistRepository playlistRepo;

  setUp(() {
    songRepo = _FakeSongRepository(const [song1, song2]);
    playlistRepo = _FakePlaylistRepository(const [song1, song2]);
  });

  tearDown(() => playlistRepo.dispose());

  Widget wrapApp(Widget home) {
    return ProviderScope(
      overrides: [
        songRepositoryProvider.overrideWithValue(songRepo),
        playlistRepositoryProvider.overrideWithValue(playlistRepo),
        photoQueueStreamProvider.overrideWith((ref) => const Stream.empty()),
      ],
      child: MaterialApp(home: home),
    );
  }

  testWidgets('navigates from LibraryPage to PlaylistsPage', (tester) async {
    await tester.pumpWidget(wrapApp(const LibraryPage()));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('open-playlists-button')), findsOneWidget);
    await tester.tap(find.byKey(const Key('open-playlists-button')));
    await tester.pumpAndSettle();

    expect(find.byType(PlaylistsPage), findsOneWidget);
    expect(find.text('Playlists por servicio'), findsOneWidget);
  });

  testWidgets(
    'creates playlist, adds songs, assigns key, reorders, and opens SongDetailPage in assigned key',
    (tester) async {
      await tester.pumpWidget(wrapApp(const PlaylistsPage()));
      await tester.pumpAndSettle();

      // Create playlist via empty-state button
      await tester.tap(find.byKey(const Key('create-first-playlist')));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('playlist-name-input')),
        'Domingo Próximo',
      );
      await tester.tap(find.byKey(const Key('playlist-confirm-button')));
      await tester.pumpAndSettle();

      expect(find.byType(PlaylistDetailPage), findsOneWidget);
      expect(find.text('Domingo Próximo'), findsOneWidget);

      // Add first song
      await tester.tap(find.byKey(const Key('add-song-to-playlist')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Grande es tu amor'));
      await tester.pumpAndSettle();

      // Add second song
      await tester.tap(find.byKey(const Key('add-song-to-playlist')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Rey de Reyes'));
      await tester.pumpAndSettle();

      expect(find.text('2 canciones'), findsOneWidget);
      expect(find.text('Tono: C'), findsOneWidget);
      expect(find.text('Tono: G'), findsOneWidget);

      // Change assigned key for first song from C to D
      await tester.tap(find.byKey(const Key('item-key-button-0')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('pick-key-D')));
      await tester.pumpAndSettle();

      expect(find.text('Tono: D'), findsOneWidget);

      // Reorder first song below second song via drag handle
      final dragHandles = find.byIcon(Icons.drag_handle);
      final firstCenter = tester.getCenter(dragHandles.at(0));
      final secondCenter = tester.getCenter(dragHandles.at(1));
      await tester.timedDragFrom(
        firstCenter,
        Offset(0, secondCenter.dy - firstCenter.dy + 40),
        const Duration(milliseconds: 500),
      );
      await tester.pumpAndSettle();

      final savedList = await playlistRepo.readAll();
      expect(savedList.single.items.map((i) => i.songId).toList(), [
        song2.id,
        song1.id,
      ]);
      expect(savedList.single.items[1].assignedKey, 'D');

      // Tap the song in the playlist to open SongDetailPage in key D
      await tester.tap(find.text('Grande es tu amor'));
      await tester.pumpAndSettle();

      expect(find.byType(SongDetailPage), findsOneWidget);
      expect(find.text('Tono original: C'), findsOneWidget);
      expect(find.text('Tono playlist: D'), findsOneWidget);
      expect(find.text('Tono actual: D'), findsOneWidget);
    },
  );

  testWidgets('duplicating a playlist from PlaylistsPage preserves order and keys', (
    tester,
  ) async {
    final created = await playlistRepo.create(
      ServicePlaylist(
        name: 'Domingo Base',
        serviceDate: DateTime(2026, 12, 6, 12),
        items: [
          const PlaylistSongItem(songId: 2, position: 0, assignedKey: 'A'),
          const PlaylistSongItem(songId: 1, position: 1, assignedKey: 'D'),
        ],
      ),
    );

    await tester.pumpWidget(wrapApp(const PlaylistsPage()));
    await tester.pumpAndSettle();

    expect(find.text('Domingo Base'), findsOneWidget);

    await tester.tap(find.byKey(Key('duplicate-playlist-${created.id}')));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const Key('playlist-name-input')),
      'Domingo Siguiente',
    );
    await tester.tap(find.byKey(const Key('playlist-confirm-button')));
    await tester.pumpAndSettle();

    expect(find.text('Domingo Siguiente'), findsOneWidget);

    final all = await playlistRepo.readAll();
    expect(all.length, 2);
    final duplicated = all.firstWhere((p) => p.name == 'Domingo Siguiente');
    expect(
      duplicated.items.map((i) => (i.songId, i.position, i.assignedKey)).toList(),
      [(2, 0, 'A'), (1, 1, 'D')],
    );
  });

  testWidgets(
    'MSW-41: displays original key, church key, semitone diff for 5 songs and opens pre-transposed setlist',
    (tester) async {
      final fiveSongs = [
        const SongDocument(
          id: 11,
          title: 'Canción Uno',
          originalKey: 'C',
          sections: [
            SongSection(
              name: 'Verso 1',
              lines: [
                SongLine(
                  content: 'Canto uno',
                  chords: [ChordPlacementData(chord: 'C', position: 0)],
                ),
              ],
            ),
          ],
        ),
        const SongDocument(
          id: 12,
          title: 'Canción Dos',
          originalKey: 'G',
          sections: [
            SongSection(
              name: 'Verso 1',
              lines: [
                SongLine(
                  content: 'Canto dos',
                  chords: [ChordPlacementData(chord: 'G', position: 0)],
                ),
              ],
            ),
          ],
        ),
        const SongDocument(
          id: 13,
          title: 'Canción Tres',
          originalKey: 'E',
          sections: [
            SongSection(
              name: 'Verso 1',
              lines: [
                SongLine(
                  content: 'Canto tres',
                  chords: [ChordPlacementData(chord: 'E', position: 0)],
                ),
              ],
            ),
          ],
        ),
        const SongDocument(
          id: 14,
          title: 'Canción Cuatro',
          originalKey: 'A',
          sections: [
            SongSection(
              name: 'Verso 1',
              lines: [
                SongLine(
                  content: 'Canto cuatro',
                  chords: [ChordPlacementData(chord: 'A', position: 0)],
                ),
              ],
            ),
          ],
        ),
        const SongDocument(
          id: 15,
          title: 'Canción Cinco',
          originalKey: 'D',
          sections: [
            SongSection(
              name: 'Verso 1',
              lines: [
                SongLine(
                  content: 'Canto cinco',
                  chords: [ChordPlacementData(chord: 'D', position: 0)],
                ),
              ],
            ),
          ],
        ),
      ];
      final fivePlaylistRepo = _FakePlaylistRepository(fiveSongs);
      addTearDown(fivePlaylistRepo.dispose);

      final playlist = await fivePlaylistRepo.create(
        ServicePlaylist(
          name: 'Servicio 5 Tonos',
          serviceDate: DateTime(2026, 12, 13, 12),
          items: [
            PlaylistSongItem(songId: 11, position: 0, assignedKey: 'D', song: fiveSongs[0]),
            PlaylistSongItem(songId: 12, position: 1, assignedKey: 'F', song: fiveSongs[1]),
            PlaylistSongItem(songId: 13, position: 2, assignedKey: 'G', song: fiveSongs[2]),
            PlaylistSongItem(songId: 14, position: 3, assignedKey: 'Ab', song: fiveSongs[3]),
            PlaylistSongItem(songId: 15, position: 4, assignedKey: 'D', song: fiveSongs[4]),
          ],
        ),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            songRepositoryProvider.overrideWithValue(_FakeSongRepository(fiveSongs)),
            playlistRepositoryProvider.overrideWithValue(fivePlaylistRepo),
            photoQueueStreamProvider.overrideWith((ref) => const Stream.empty()),
          ],
          child: MaterialApp(
            home: PlaylistDetailPage(
              playlistId: playlist.id!,
              initialPlaylist: playlist,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('4 canciones transpuestas al abrir'), findsOneWidget);
      expect(find.text('Original: C · Iglesia: D'), findsOneWidget);
      expect(find.text('+2 semitonos'), findsOneWidget);
      expect(find.text('Original: G · Iglesia: F'), findsOneWidget);
      expect(find.text('-2 semitonos'), findsOneWidget);

      await tester.scrollUntilVisible(find.text('Original: D · Iglesia: D'), 200);
      expect(find.text('+3 semitonos'), findsOneWidget);
      expect(find.text('-1 semitono'), findsOneWidget);
      expect(find.text('0 semitonos'), findsOneWidget);

      await tester.drag(find.byType(ReorderableListView), const Offset(0, 400));
      await tester.pumpAndSettle();

      // Open pre-transposed setlist view
      await tester.tap(find.byKey(const Key('open-transposed-setlist')));
      await tester.pumpAndSettle();

      expect(find.byType(PlaylistSetlistPage), findsOneWidget);
      expect(find.text('Original: C'), findsOneWidget);
      expect(find.text('Iglesia: D'), findsOneWidget);
      expect(find.text('Diferencia: +2 semitonos'), findsOneWidget);
      expect(find.text('D'), findsWidgets);

      // Navigate to second song (G -> F, -2 semitonos)
      await tester.tap(find.byKey(const Key('setlist-next-button')));
      await tester.pumpAndSettle();

      expect(find.text('Original: G'), findsOneWidget);
      expect(find.text('Iglesia: F'), findsOneWidget);
      expect(find.text('Diferencia: -2 semitonos'), findsOneWidget);
      expect(find.text('F'), findsWidgets);
    },
  );
}
