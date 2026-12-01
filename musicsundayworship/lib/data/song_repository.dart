import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../music_engine/music_engine.dart';
import 'database.dart';

/// Metadata and ordered content of a song, independent of the database.
class SongDocument {
  const SongDocument({
    this.id,
    required this.title,
    this.author,
    this.source,
    this.originalKey,
    this.label,
    this.tempo,
    this.timeSignature,
    this.photoPath,
    this.sections = const [],
  });

  final int? id;
  final String title;
  final String? author;
  final String? source;
  final String? originalKey;
  final String? label;
  final int? tempo;
  final String? timeSignature;
  final String? photoPath;
  final List<SongSection> sections;

  SongDocument copyWith({
    int? id,
    String? title,
    String? author,
    String? source,
    String? originalKey,
    String? label,
    int? tempo,
    String? timeSignature,
    String? photoPath,
    List<SongSection>? sections,
  }) => SongDocument(
    id: id ?? this.id,
    title: title ?? this.title,
    author: author ?? this.author,
    source: source ?? this.source,
    originalKey: originalKey ?? this.originalKey,
    label: label ?? this.label,
    tempo: tempo ?? this.tempo,
    timeSignature: timeSignature ?? this.timeSignature,
    photoPath: photoPath ?? this.photoPath,
    sections: sections ?? this.sections,
  );
}

class SongArrangement {
  const SongArrangement({
    this.id,
    required this.songId,
    required this.name,
    this.key,
    this.sections = const [],
  });

  final int? id;
  final int songId;
  final String name;
  final String? key;
  final List<SongSection> sections;
}

class SongSection {
  const SongSection({
    required this.name,
    this.position = 0,
    this.lines = const [],
  });

  final String name;
  final int position;
  final List<SongLine> lines;
}

class SongLine {
  const SongLine({
    required this.content,
    this.position = 0,
    this.chords = const [],
  });

  final String content;
  final int position;
  final List<ChordPlacementData> chords;
}

class ChordPlacementData {
  const ChordPlacementData({required this.chord, this.position = 0});

  final String chord;
  final int position;
}

/// Transposes all chord placements across [sections] from [fromKey] to [toKey],
/// or by an explicit [semitones] offset.
List<SongSection> transposeSongSections(
  List<SongSection> sections, {
  String? fromKey,
  String? toKey,
  int? semitones,
}) {
  final targetMusicKey = Transposer.parseKey(toKey);
  int delta = semitones ?? 0;
  if (semitones == null && fromKey != null && targetMusicKey != null) {
    final sourceMusicKey = Transposer.parseKey(fromKey);
    if (sourceMusicKey != null) {
      delta = sourceMusicKey.semitonesTo(targetMusicKey);
    }
  }

  final normalizedDelta = (delta % 12 + 12) % 12;
  if (normalizedDelta == 0 && targetMusicKey == null) {
    return sections;
  }

  return sections
      .map(
        (section) => SongSection(
          name: section.name,
          position: section.position,
          lines: section.lines
              .map(
                (line) => SongLine(
                  content: line.content,
                  position: line.position,
                  chords: line.chords
                      .map((placement) {
                        final parsed = Chord.parse(placement.chord);
                        if (parsed == null) return placement;
                        final transposed = Transposer.transpose(
                          parsed,
                          normalizedDelta,
                          targetKey: targetMusicKey,
                        );
                        return ChordPlacementData(
                          chord: transposed.toAmerican().toString(),
                          position: placement.position,
                        );
                      })
                      .toList(growable: false),
                ),
              )
              .toList(growable: false),
        ),
      )
      .toList(growable: false);
}

/// Returns a copy of [song] whose chords are transposed to [targetKey].
/// Preserves `originalKey` by default unless [updateKeyField] is true.
SongDocument transposeDocumentToKey(
  SongDocument song,
  String? targetKey, {
  bool updateKeyField = false,
}) {
  if (targetKey == null || targetKey.trim().isEmpty) return song;
  final fromKey = song.originalKey;
  if (fromKey == null || fromKey.trim().isEmpty) return song;
  final diff = Transposer.semitoneDifferenceBetween(fromKey, targetKey);
  if (diff == null) return song;
  final transposedSections = transposeSongSections(
    song.sections,
    fromKey: fromKey,
    toKey: targetKey,
  );
  return song.copyWith(
    originalKey: updateKeyField ? targetKey : song.originalKey,
    sections: transposedSections,
  );
}

abstract interface class SongRepository {
  Future<SongDocument> create(SongDocument song);
  Future<SongDocument?> read(int id);
  Future<List<SongDocument>> readAll();
  Stream<List<SongDocument>> watchAll();
  Future<SongDocument> update(SongDocument song);
  Future<void> delete(int id);
  Future<List<SongArrangement>> readArrangements(int songId);
  Future<SongArrangement> createArrangement(SongArrangement arrangement);
  Future<SongArrangement> updateArrangement(SongArrangement arrangement);
  Future<SongDocument> updatePhotoPath(int songId, String? photoPath);
  Future<SongStructure> createStructure(SongStructure structure);
  Future<List<SongStructure>> readStructures(int songId);
  Future<SongStructure> updateStructure(SongStructure structure);
  Future<void> deleteStructure(int id);
  Future<SongStructure> duplicateStructure(int structureId, {String? newName});
  Future<SongDocument> updateTempoAndSignature(
    int songId, {
    int? tempo,
    String? timeSignature,
  });
}

class DriftSongRepository implements SongRepository {
  DriftSongRepository(this.database);

  final AppDatabase database;

  @override
  Future<SongDocument> create(SongDocument song) async {
    final id = await database.transaction(() async {
      final songId = await database
          .into(database.songs)
          .insert(
            SongsCompanion.insert(
              title: song.title,
              author: Value(song.author),
              source: Value(song.source),
              originalKey: Value(song.originalKey),
              label: Value(song.label),
              tempo: Value(song.tempo),
              timeSignature: Value(song.timeSignature),
              photoPath: Value(song.photoPath),
            ),
          );
      await _insertSections(songId, song.sections);
      return songId;
    });
    return song.copyWith(id: id);
  }

  @override
  Future<SongDocument?> read(int id) async {
    final song = await (database.select(
      database.songs,
    )..where((table) => table.id.equals(id))).getSingleOrNull();
    if (song == null) return null;
    return _assemble(song);
  }

  @override
  Future<List<SongDocument>> readAll() async {
    final songs = await (database.select(
      database.songs,
    )..orderBy([(table) => OrderingTerm.asc(table.title)])).get();
    return Future.wait(songs.map(_assemble));
  }

  @override
  Stream<List<SongDocument>> watchAll() async* {
    await for (final songs in (database.select(
      database.songs,
    )..orderBy([(table) => OrderingTerm.asc(table.title)])).watch()) {
      yield await Future.wait(songs.map(_assemble));
    }
  }

  @override
  Future<SongDocument> update(SongDocument song) async {
    final id = song.id;
    if (id == null) {
      throw ArgumentError.value(song, 'song', 'An id is required to update');
    }
    final updated = await database.transaction(() async {
      final exists = await (database.select(
        database.songs,
      )..where((table) => table.id.equals(id))).getSingleOrNull();
      if (exists == null) throw StateError('Song $id does not exist');
      await (database.update(
        database.songs,
      )..where((table) => table.id.equals(id))).write(
        SongsCompanion(
          title: Value(song.title),
          author: Value(song.author),
          source: Value(song.source),
          originalKey: Value(song.originalKey),
          label: Value(song.label),
          tempo: Value(song.tempo),
          timeSignature: Value(song.timeSignature),
          photoPath: Value(song.photoPath),
        ),
      );
      await _deleteSections(id);
      await _insertSections(id, song.sections);
      return id;
    });
    return (await read(updated))!;
  }

  @override
  Future<void> delete(int id) async {
    await database.transaction(() async {
      await _deleteSections(id);
      await (database.delete(
        database.songs,
      )..where((table) => table.id.equals(id))).go();
    });
  }

  @override
  Future<SongDocument> updatePhotoPath(int songId, String? photoPath) async {
    final updated =
        await (database.update(database.songs)
              ..where((table) => table.id.equals(songId)))
            .write(SongsCompanion(photoPath: Value(photoPath)));
    if (updated == 0) throw StateError('Song $songId does not exist');
    return (await read(songId))!;
  }

  @override
  Future<SongDocument> updateTempoAndSignature(
    int songId, {
    int? tempo,
    String? timeSignature,
  }) async {
    final updated =
        await (database.update(database.songs)
              ..where((table) => table.id.equals(songId)))
            .write(
          SongsCompanion(
            tempo: Value(tempo),
            timeSignature: Value(timeSignature),
          ),
        );
    if (updated == 0) throw StateError('Song $songId does not exist');
    return (await read(songId))!;
  }

  @override
  Future<List<SongArrangement>> readArrangements(int songId) async {
    final rows =
        await (database.select(database.arrangements)
              ..where((table) => table.songId.equals(songId))
              ..orderBy([(table) => OrderingTerm.asc(table.name)]))
            .get();
    final result = <SongArrangement>[];
    for (final row in rows) {
      try {
        final decoded = jsonDecode(row.content);
        if (decoded is Map<String, dynamic>) {
          if (decoded.containsKey('items')) {
            // Skip SongStructure records stored in the shared table.
            continue;
          }
          final rawSections = decoded['sections'];
          if (rawSections is List<dynamic>) {
            result.add(
              SongArrangement(
                id: row.id,
                songId: row.songId,
                name: row.name,
                key: decoded['key'] as String?,
                sections: _sectionsFromList(rawSections),
              ),
            );
          }
        } else if (decoded is List<dynamic>) {
          result.add(
            SongArrangement(
              id: row.id,
              songId: row.songId,
              name: row.name,
              sections: _sectionsFromList(decoded),
            ),
          );
        }
      } catch (_) {}
    }
    return List.unmodifiable(result);
  }

  @override
  Future<SongArrangement> createArrangement(SongArrangement arrangement) async {
    final song = await read(arrangement.songId);
    if (song == null) {
      throw StateError('Song ${arrangement.songId} does not exist');
    }
    final id = await database
        .into(database.arrangements)
        .insert(
          ArrangementsCompanion.insert(
            songId: arrangement.songId,
            name: arrangement.name,
            content: _arrangementToJson(arrangement),
          ),
        );
    return SongArrangement(
      id: id,
      songId: arrangement.songId,
      name: arrangement.name,
      key: arrangement.key,
      sections: arrangement.sections,
    );
  }

  @override
  Future<SongArrangement> updateArrangement(SongArrangement arrangement) async {
    final id = arrangement.id;
    if (id == null) {
      throw ArgumentError.value(
        arrangement,
        'arrangement',
        'An id is required to update',
      );
    }
    final updated =
        await (database.update(
          database.arrangements,
        )..where((table) => table.id.equals(id))).write(
          ArrangementsCompanion(
            name: Value(arrangement.name),
            content: Value(_arrangementToJson(arrangement)),
          ),
        );
    if (updated == 0) {
      throw StateError('Arrangement $id does not exist');
    }
    return arrangement;
  }

  @override
  Future<SongStructure> createStructure(SongStructure structure) async {
    final songId = structure.songId;
    if (songId == null) {
      throw ArgumentError.notNull('structure.songId');
    }
    final song = await read(songId);
    if (song == null) {
      throw StateError('Song $songId does not exist');
    }
    final id = await database.into(database.arrangements).insert(
          ArrangementsCompanion.insert(
            songId: songId,
            name: structure.name,
            content: jsonEncode(structure.toJson()),
          ),
        );
    return structure.copyWith(id: id);
  }

  @override
  Future<List<SongStructure>> readStructures(int songId) async {
    final rows = await (database.select(database.arrangements)
          ..where((table) => table.songId.equals(songId)))
        .get();
    final list = <SongStructure>[];
    for (final r in rows) {
      try {
        final decoded = jsonDecode(r.content);
        if (decoded is Map<String, dynamic> && decoded.containsKey('items')) {
          list.add(
            SongStructure.fromJson(decoded).copyWith(
              id: r.id,
              songId: r.songId,
              name: r.name,
            ),
          );
        }
      } catch (_) {}
    }
    return list;
  }

  @override
  Future<SongStructure> updateStructure(SongStructure structure) async {
    final id = structure.id;
    if (id == null) {
      throw ArgumentError.value(
        structure,
        'structure',
        'An id is required to update',
      );
    }
    final updated = await (database.update(
      database.arrangements,
    )..where((table) => table.id.equals(id))).write(
      ArrangementsCompanion(
        name: Value(structure.name),
        content: Value(jsonEncode(structure.toJson())),
      ),
    );
    if (updated == 0) {
      throw StateError('Structure $id does not exist');
    }
    return structure;
  }

  @override
  Future<void> deleteStructure(int id) async {
    await (database.delete(database.arrangements)
          ..where((table) => table.id.equals(id)))
        .go();
  }

  @override
  Future<SongStructure> duplicateStructure(
    int structureId, {
    String? newName,
  }) async {
    final rows = await (database.select(database.arrangements)
          ..where((table) => table.id.equals(structureId)))
        .get();
    if (rows.isEmpty) {
      throw StateError('Structure $structureId does not exist');
    }
    final originalRow = rows.first;
    SongStructure original;
    try {
      final decoded = jsonDecode(originalRow.content);
      if (decoded is Map<String, dynamic>) {
        original = SongStructure.fromJson(decoded);
      } else {
        original = SongStructure(
          id: originalRow.id,
          songId: originalRow.songId,
          name: originalRow.name,
        );
      }
    } catch (_) {
      original = SongStructure(
        id: originalRow.id,
        songId: originalRow.songId,
        name: originalRow.name,
      );
    }

    final clone = original.duplicate(
      newName: newName ?? '${originalRow.name} (Copia)',
      newSongId: originalRow.songId,
    );

    return createStructure(clone);
  }

  Future<void> _insertSections(int songId, List<SongSection> sections) async {
    for (final section in sections) {
      final sectionId = await database
          .into(database.sections)
          .insert(
            SectionsCompanion.insert(
              songId: songId,
              name: section.name,
              position: section.position,
            ),
          );
      for (final line in section.lines) {
        final lineId = await database
            .into(database.lines)
            .insert(
              LinesCompanion.insert(
                sectionId: sectionId,
                content: line.content,
                position: line.position,
              ),
            );
        for (final chord in line.chords) {
          await database
              .into(database.chordPlacements)
              .insert(
                ChordPlacementsCompanion.insert(
                  lineId: lineId,
                  chord: chord.chord,
                  position: chord.position,
                ),
              );
        }
      }
    }
  }

  Future<void> _deleteSections(int songId) async {
    final sections = await (database.select(
      database.sections,
    )..where((table) => table.songId.equals(songId))).get();
    for (final section in sections) {
      final lines = await (database.select(
        database.lines,
      )..where((table) => table.sectionId.equals(section.id))).get();
      for (final line in lines) {
        await (database.delete(
          database.chordPlacements,
        )..where((table) => table.lineId.equals(line.id))).go();
      }
      await (database.delete(
        database.lines,
      )..where((table) => table.sectionId.equals(section.id))).go();
    }
    await (database.delete(
      database.sections,
    )..where((table) => table.songId.equals(songId))).go();
  }

  Future<SongDocument> _assemble(Song song) async {
    final sections =
        await (database.select(database.sections)
              ..where((table) => table.songId.equals(song.id))
              ..orderBy([(table) => OrderingTerm.asc(table.position)]))
            .get();
    final result = <SongSection>[];
    for (final section in sections) {
      final lines =
          await (database.select(database.lines)
                ..where((table) => table.sectionId.equals(section.id))
                ..orderBy([(table) => OrderingTerm.asc(table.position)]))
              .get();
      final lineData = <SongLine>[];
      for (final line in lines) {
        final chords =
            await (database.select(database.chordPlacements)
                  ..where((table) => table.lineId.equals(line.id))
                  ..orderBy([(table) => OrderingTerm.asc(table.position)]))
                .get();
        lineData.add(
          SongLine(
            content: line.content,
            position: line.position,
            chords: chords
                .map(
                  (chord) => ChordPlacementData(
                    chord: chord.chord,
                    position: chord.position,
                  ),
                )
                .toList(growable: false),
          ),
        );
      }
      result.add(
        SongSection(
          name: section.name,
          position: section.position,
          lines: List.unmodifiable(lineData),
        ),
      );
    }
    return SongDocument(
      id: song.id,
      title: song.title,
      author: song.author,
      source: song.source,
      originalKey: song.originalKey,
      label: song.label,
      tempo: song.tempo,
      timeSignature: song.timeSignature,
      photoPath: song.photoPath,
      sections: List.unmodifiable(result),
    );
  }

  String _arrangementToJson(SongArrangement arrangement) => jsonEncode({
    'kind': 'arrangement',
    if (arrangement.key != null) 'key': arrangement.key,
    'sections': _sectionsToList(arrangement.sections),
  });

  List<Map<String, dynamic>> _sectionsToList(List<SongSection> sections) =>
      sections
          .map(
            (section) => {
              'name': section.name,
              'position': section.position,
              'lines': section.lines
                  .map(
                    (line) => {
                      'content': line.content,
                      'position': line.position,
                      'chords': line.chords
                          .map(
                            (chord) => {
                              'chord': chord.chord,
                              'position': chord.position,
                            },
                          )
                          .toList(),
                    },
                  )
                  .toList(),
            },
          )
          .toList();

  List<SongSection> _sectionsFromList(List<dynamic> decoded) {
    return decoded
        .map(
          (section) => SongSection(
            name: section['name'] as String,
            position: section['position'] as int,
            lines: (section['lines'] as List<dynamic>)
                .map(
                  (line) => SongLine(
                    content: line['content'] as String,
                    position: line['position'] as int,
                    chords: (line['chords'] as List<dynamic>)
                        .map(
                          (chord) => ChordPlacementData(
                            chord: chord['chord'] as String,
                            position: chord['position'] as int,
                          ),
                        )
                        .toList(growable: false),
                  ),
                )
                .toList(growable: false),
          ),
        )
        .toList(growable: false);
  }
}

final appDatabaseProvider = Provider<AppDatabase>((ref) {
  final database = AppDatabase();
  ref.onDispose(database.close);
  return database;
});

final songRepositoryProvider = Provider<SongRepository>((ref) {
  return DriftSongRepository(ref.watch(appDatabaseProvider));
});
