import 'package:clock/clock.dart';
import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../music_engine/music_engine.dart';
import 'database.dart';
import 'song_repository.dart';

/// A song entry inside a service playlist, preserving its order and assigned key.
class PlaylistSongItem {
  const PlaylistSongItem({
    this.id,
    required this.songId,
    required this.position,
    this.assignedKey,
    this.song,
  });

  final int? id;
  final int songId;
  final int position;
  final String? assignedKey;
  final SongDocument? song;

  /// Song's original key from its sheet metadata.
  String? get originalKey => song?.originalKey;

  /// Key used for this service: assigned church key if set, otherwise original key.
  String? get effectiveKey =>
      (assignedKey != null && assignedKey!.trim().isNotEmpty)
          ? assignedKey
          : song?.originalKey;

  /// Alias for [effectiveKey]: the key used by the church in this service.
  String? get churchKey => effectiveKey;

  /// Shortest signed semitone shift from [originalKey] to [churchKey].
  int? get semitoneDifference =>
      Transposer.semitoneDifferenceBetween(originalKey, churchKey);

  /// Song document with chords pre-transposed to [churchKey].
  SongDocument? get transposedSong =>
      song == null ? null : transposeDocumentToKey(song!, churchKey);

  PlaylistSongItem copyWith({
    int? id,
    int? songId,
    int? position,
    String? assignedKey,
    bool clearAssignedKey = false,
    SongDocument? song,
  }) => PlaylistSongItem(
    id: id ?? this.id,
    songId: songId ?? this.songId,
    position: position ?? this.position,
    assignedKey: clearAssignedKey ? null : (assignedKey ?? this.assignedKey),
    song: song ?? this.song,
  );
}

/// A pre-transposed song entry prepared when opening a service playlist.
class PreparedPlaylistSong {
  const PreparedPlaylistSong({
    required this.item,
    required this.originalKey,
    required this.churchKey,
    required this.semitoneDifference,
    required this.transposedSong,
  });

  factory PreparedPlaylistSong.fromItem(PlaylistSongItem item) {
    final orig = item.originalKey;
    final church = item.churchKey;
    final diff = Transposer.semitoneDifferenceBetween(orig, church);
    final song = item.song;
    return PreparedPlaylistSong(
      item: item,
      originalKey: orig,
      churchKey: church,
      semitoneDifference: diff,
      transposedSong:
          song == null ? null : transposeDocumentToKey(song, church),
    );
  }

  final PlaylistSongItem item;
  final String? originalKey;
  final String? churchKey;
  final int? semitoneDifference;
  final SongDocument? transposedSong;
}

/// Complete playlist whose songs are all transposed upfront on load.
class PreparedServicePlaylist {
  const PreparedServicePlaylist({
    required this.playlist,
    required this.entries,
  });

  factory PreparedServicePlaylist.fromPlaylist(ServicePlaylist playlist) {
    return PreparedServicePlaylist(
      playlist: playlist,
      entries: playlist.items
          .map(PreparedPlaylistSong.fromItem)
          .toList(growable: false),
    );
  }

  final ServicePlaylist playlist;
  final List<PreparedPlaylistSong> entries;

  int get transposedCount =>
      entries.where((e) => (e.semitoneDifference ?? 0) != 0).length;
}

/// Ordered playlist of songs for a specific church service date.
class ServicePlaylist {
  const ServicePlaylist({
    this.id,
    required this.name,
    required this.serviceDate,
    this.notes,
    this.items = const [],
  });

  final int? id;
  final String name;
  final DateTime serviceDate;
  final String? notes;
  final List<PlaylistSongItem> items;

  ServicePlaylist copyWith({
    int? id,
    String? name,
    DateTime? serviceDate,
    String? notes,
    bool clearNotes = false,
    List<PlaylistSongItem>? items,
  }) => ServicePlaylist(
    id: id ?? this.id,
    name: name ?? this.name,
    serviceDate: serviceDate ?? this.serviceDate,
    notes: clearNotes ? null : (notes ?? this.notes),
    items: items ?? this.items,
  );
}

abstract class PlaylistRepository {
  Future<ServicePlaylist> create(ServicePlaylist playlist);
  Future<ServicePlaylist?> read(int id);
  Future<List<ServicePlaylist>> readAll();
  Stream<List<ServicePlaylist>> watchAll();
  Future<ServicePlaylist> update(ServicePlaylist playlist);
  Future<void> delete(int id);
  Future<ServicePlaylist> duplicate(
    int playlistId, {
    String? newName,
    DateTime? newServiceDate,
  });
}

class DriftPlaylistRepository implements PlaylistRepository {
  DriftPlaylistRepository(this.database)
    : _songRepository = DriftSongRepository(database);

  final AppDatabase database;
  final DriftSongRepository _songRepository;

  @override
  Future<ServicePlaylist> create(ServicePlaylist playlist) async {
    final now = clock.now();
    final playlistId = await database.transaction(() async {
      final id = await database
          .into(database.playlists)
          .insert(
            PlaylistsCompanion.insert(
              name: playlist.name,
              serviceDate: playlist.serviceDate,
              notes: Value(playlist.notes),
              createdAt: now,
              updatedAt: now,
            ),
          );
      await _insertItems(id, playlist.items);
      return id;
    });
    return (await read(playlistId))!;
  }

  @override
  Future<ServicePlaylist?> read(int id) async {
    final row = await (database.select(
      database.playlists,
    )..where((table) => table.id.equals(id))).getSingleOrNull();
    if (row == null) return null;
    return _assemble(row);
  }

  @override
  Future<List<ServicePlaylist>> readAll() async {
    final rows =
        await (database.select(database.playlists)..orderBy([
              (table) => OrderingTerm.desc(table.serviceDate),
              (table) => OrderingTerm.desc(table.id),
            ]))
            .get();
    return Future.wait(rows.map(_assemble));
  }

  @override
  Stream<List<ServicePlaylist>> watchAll() {
    return (database.select(database.playlists)..orderBy([
          (table) => OrderingTerm.desc(table.serviceDate),
          (table) => OrderingTerm.desc(table.id),
        ]))
        .watch()
        .asyncMap((rows) => Future.wait(rows.map(_assemble)));
  }

  @override
  Future<ServicePlaylist> update(ServicePlaylist playlist) async {
    final id = playlist.id;
    if (id == null) {
      throw ArgumentError.value(playlist, 'playlist', 'An id is required to update');
    }
    final now = clock.now();
    await database.transaction(() async {
      final exists = await (database.select(
        database.playlists,
      )..where((table) => table.id.equals(id))).getSingleOrNull();
      if (exists == null) {
        throw StateError('Playlist $id does not exist');
      }
      await (database.update(
        database.playlists,
      )..where((table) => table.id.equals(id))).write(
        PlaylistsCompanion(
          name: Value(playlist.name),
          serviceDate: Value(playlist.serviceDate),
          notes: Value(playlist.notes),
          updatedAt: Value(now),
        ),
      );
      await (database.delete(
        database.playlistItems,
      )..where((table) => table.playlistId.equals(id))).go();
      await _insertItems(id, playlist.items);
    });
    return (await read(id))!;
  }

  @override
  Future<void> delete(int id) async {
    await database.transaction(() async {
      await (database.delete(
        database.playlistItems,
      )..where((table) => table.playlistId.equals(id))).go();
      await (database.delete(
        database.playlists,
      )..where((table) => table.id.equals(id))).go();
    });
  }

  @override
  Future<ServicePlaylist> duplicate(
    int playlistId, {
    String? newName,
    DateTime? newServiceDate,
  }) async {
    final original = await read(playlistId);
    if (original == null) {
      throw StateError('Playlist $playlistId does not exist');
    }
    final targetName = (newName != null && newName.trim().isNotEmpty)
        ? newName.trim()
        : '${original.name} (copia)';
    final targetDate =
        newServiceDate ?? original.serviceDate.add(const Duration(days: 7));
    final copiedItems = [
      for (var i = 0; i < original.items.length; i++)
        PlaylistSongItem(
          songId: original.items[i].songId,
          position: i,
          assignedKey: original.items[i].assignedKey,
        ),
    ];
    return create(
      ServicePlaylist(
        name: targetName,
        serviceDate: targetDate,
        notes: original.notes,
        items: copiedItems,
      ),
    );
  }

  Future<void> _insertItems(int playlistId, List<PlaylistSongItem> items) async {
    for (var i = 0; i < items.length; i++) {
      final item = items[i];
      await database
          .into(database.playlistItems)
          .insert(
            PlaylistItemsCompanion.insert(
              playlistId: playlistId,
              songId: item.songId,
              position: i,
              assignedKey: Value(item.assignedKey),
            ),
          );
    }
  }

  Future<ServicePlaylist> _assemble(Playlist row) async {
    final itemRows =
        await (database.select(database.playlistItems)
              ..where((table) => table.playlistId.equals(row.id))
              ..orderBy([(table) => OrderingTerm.asc(table.position)]))
            .get();
    final items = <PlaylistSongItem>[];
    for (final itemRow in itemRows) {
      final song = await _songRepository.read(itemRow.songId);
      items.add(
        PlaylistSongItem(
          id: itemRow.id,
          songId: itemRow.songId,
          position: itemRow.position,
          assignedKey: itemRow.assignedKey,
          song: song,
        ),
      );
    }
    return ServicePlaylist(
      id: row.id,
      name: row.name,
      serviceDate: row.serviceDate,
      notes: row.notes,
      items: List.unmodifiable(items),
    );
  }
}

final playlistRepositoryProvider = Provider<PlaylistRepository>((ref) {
  return DriftPlaylistRepository(ref.watch(appDatabaseProvider));
});
