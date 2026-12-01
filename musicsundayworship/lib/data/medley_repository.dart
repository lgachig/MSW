import 'dart:convert';

import 'package:clock/clock.dart';
import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../music_engine/music_engine.dart';
import 'database.dart';
import 'song_repository.dart';

abstract interface class MedleyRepository {
  Future<MedleyPlan> create(MedleyPlan medley);
  Future<MedleyPlan?> read(int id);
  Future<List<MedleyPlan>> readAll();
  Stream<List<MedleyPlan>> watchAll();
  Future<MedleyPlan> update(MedleyPlan medley);
  Future<void> delete(int id);
}

class DriftMedleyRepository implements MedleyRepository {
  DriftMedleyRepository(this.database);

  final AppDatabase database;

  @override
  Future<MedleyPlan> create(MedleyPlan medley) async {
    final now = clock.now();
    final id = await database
        .into(database.medleys)
        .insert(
          MedleysCompanion.insert(
            name: medley.name,
            tempo: Value(medley.tempo.clamp(40, 220)),
            timeSignature: Value(medley.timeSignature),
            notes: Value(medley.notes),
            segmentsJson: jsonEncode(
              medley.segments.map((s) => s.toJson()).toList(),
            ),
            createdAt: now,
            updatedAt: now,
          ),
        );
    return (await read(id))!;
  }

  @override
  Future<MedleyPlan?> read(int id) async {
    final row = await (database.select(
      database.medleys,
    )..where((table) => table.id.equals(id))).getSingleOrNull();
    if (row == null) return null;
    return _fromRow(row);
  }

  @override
  Future<List<MedleyPlan>> readAll() async {
    final rows = await (database.select(
      database.medleys,
    )..orderBy([(table) => OrderingTerm.desc(table.updatedAt)])).get();
    return rows.map(_fromRow).toList(growable: false);
  }

  @override
  Stream<List<MedleyPlan>> watchAll() {
    return (database.select(
      database.medleys,
    )..orderBy([(table) => OrderingTerm.desc(table.updatedAt)]))
        .watch()
        .map((rows) => rows.map(_fromRow).toList(growable: false));
  }

  @override
  Future<MedleyPlan> update(MedleyPlan medley) async {
    final id = medley.id;
    if (id == null) {
      throw ArgumentError.value(medley, 'medley', 'An id is required to update');
    }
    final now = clock.now();
    final updated = await (database.update(
      database.medleys,
    )..where((table) => table.id.equals(id))).write(
      MedleysCompanion(
        name: Value(medley.name),
        tempo: Value(medley.tempo.clamp(40, 220)),
        timeSignature: Value(medley.timeSignature),
        notes: Value(medley.notes),
        segmentsJson: Value(
          jsonEncode(medley.segments.map((s) => s.toJson()).toList()),
        ),
        updatedAt: Value(now),
      ),
    );
    if (updated == 0) {
      throw StateError('Medley $id does not exist');
    }
    return (await read(id))!;
  }

  @override
  Future<void> delete(int id) async {
    await (database.delete(
      database.medleys,
    )..where((table) => table.id.equals(id))).go();
  }

  MedleyPlan _fromRow(Medley row) {
    final decoded = jsonDecode(row.segmentsJson);
    final segments = decoded is List<dynamic>
        ? decoded
            .whereType<Map<String, dynamic>>()
            .map(MedleySegment.fromJson)
            .toList(growable: false)
        : const <MedleySegment>[];
    return MedleyPlan(
      id: row.id,
      name: row.name,
      tempo: row.tempo,
      timeSignature: row.timeSignature,
      notes: row.notes,
      segments: segments,
    );
  }
}

final medleyRepositoryProvider = Provider<MedleyRepository>((ref) {
  return DriftMedleyRepository(ref.watch(appDatabaseProvider));
});

/// Compiles a [MedleyPlan] into a sequential [RehearsalSongPlan] where every
/// segment's sections are transposed to its target key and bridges are injected
/// between transitions.
RehearsalSongPlan compileMedleyToRehearsalPlan(
  MedleyPlan medley,
  Map<int, SongDocument> songsById,
) {
  final bpm = medley.tempo.clamp(40, 220);
  final sig =
      TimeSignature.tryParse(medley.timeSignature) ?? TimeSignature.fourFour;
  final sections = <RehearsalSection>[];

  for (var segIdx = 0; segIdx < medley.segments.length; segIdx++) {
    final segment = medley.segments[segIdx];
    final song = songsById[segment.songId];
    final fromKey = song?.originalKey ?? segment.originalKey;
    final toKey = segment.effectiveKey;

    final rawSections = song?.sections ?? const <SongSection>[];
    final allTransposed = transposeSongSections(
      rawSections,
      fromKey: fromKey,
      toKey: toKey,
    );
    final steps = segment.resolvedSteps;

    if (allTransposed.isEmpty && steps.isEmpty) {
      sections.add(
        RehearsalSection(
          id: 'medley_${segIdx}_empty',
          name: '${segment.songTitle}${toKey != null ? ' ($toKey)' : ''}',
          type: SectionType.verso,
          bars: 4,
          lines: [
            SongLine(
              content: '${segment.songTitle} (${toKey ?? '—'})',
              chords: toKey != null
                  ? [ChordPlacementData(chord: toKey, position: 0)]
                  : const [],
            ),
          ],
        ),
      );
    } else if (steps.isNotEmpty) {
      for (var stepIdx = 0; stepIdx < steps.length; stepIdx++) {
        final step = steps[stepIdx];
        final matched = _findSectionByName(allTransposed, step.name);
        final type = SectionType.fromString(matched?.name ?? step.name);
        final lines = (matched != null && matched.lines.isNotEmpty)
            ? matched.lines
            : [SongLine(content: '[${step.name} - Instrumental]')];
        final bars = _estimateSectionBars(lines, type);
        final reps = step.repeatCount.clamp(1, 16);
        for (var rep = 1; rep <= reps; rep++) {
          sections.add(
            RehearsalSection(
              id: 'medley_${segIdx}_step_${stepIdx}_$rep',
              name:
                  '${segment.songTitle} · ${step.name}${toKey != null ? ' ($toKey)' : ''}',
              type: type,
              bars: bars,
              lines: lines,
              iterationIndex: rep,
              totalIterations: reps,
            ),
          );
        }
      }
    } else {
      for (var secIdx = 0; secIdx < allTransposed.length; secIdx++) {
        final sec = allTransposed[secIdx];
        final type = SectionType.fromString(sec.name);
        final lines = sec.lines.isNotEmpty
            ? sec.lines
            : [SongLine(content: '[${sec.name} - Instrumental]')];
        final bars = _estimateSectionBars(lines, type);
        sections.add(
          RehearsalSection(
            id: 'medley_${segIdx}_sec_$secIdx',
            name:
                '${segment.songTitle} · ${sec.name}${toKey != null ? ' ($toKey)' : ''}',
            type: type,
            bars: bars,
            lines: lines,
          ),
        );
      }
    }

    final bridge = segment.bridgeAfter;
    if (bridge != null) {
      final chordPlacements = <ChordPlacementData>[];
      var cursor = 0;
      for (final rawChord in bridge.chords) {
        final trimmed = rawChord.trim();
        if (trimmed.isEmpty) continue;
        chordPlacements.add(
          ChordPlacementData(chord: trimmed, position: cursor),
        );
        cursor += trimmed.length + 4;
      }

      sections.add(
        RehearsalSection(
          id: 'medley_${segIdx}_bridge',
          name: 'Puente: ${bridge.label}',
          type: SectionType.puente,
          bars: bridge.bars.clamp(1, 32),
          lines: [
            SongLine(
              content: (bridge.notes != null && bridge.notes!.trim().isNotEmpty)
                  ? bridge.notes!
                  : 'Transición musical',
              chords: List.unmodifiable(chordPlacements),
            ),
          ],
        ),
      );
    }
  }

  return RehearsalSongPlan(
    songTitle: medley.name,
    originalKey: medley.segments.firstOrNull?.effectiveKey,
    bpm: bpm,
    timeSignature: sig,
    sections: List.unmodifiable(sections),
  );
}

SongSection? _findSectionByName(
  List<SongSection> available,
  String wantedName,
) {
  final normalizedWanted = wantedName.trim().toLowerCase();
  for (final sec in available) {
    if (sec.name.trim().toLowerCase() == normalizedWanted) return sec;
  }
  for (final sec in available) {
    final lower = sec.name.trim().toLowerCase();
    if (lower.contains(normalizedWanted) || normalizedWanted.contains(lower)) {
      return sec;
    }
  }
  final wantedType = SectionType.fromString(wantedName);
  for (final sec in available) {
    if (SectionType.fromString(sec.name) == wantedType) return sec;
  }
  return null;
}

int _estimateSectionBars(List<SongLine> lines, SectionType type) {
  int totalChords = 0;
  for (final line in lines) {
    totalChords += line.chords.length;
  }
  if (totalChords > 0) {
    return (totalChords / 2).ceil().clamp(2, 16);
  }
  if (type == SectionType.intro || type == SectionType.interludio) {
    return 4;
  }
  return (lines.length * 2).clamp(2, 16);
}

/// Builds a synthetic [SongDocument] wrapping a compiled medley [plan] for
/// display in [RehearsalPage].
SongDocument medleyToRehearsalDocument(
  MedleyPlan medley,
  RehearsalSongPlan plan,
) => SongDocument(
  id: medley.id,
  title: medley.name,
  originalKey: plan.originalKey,
  tempo: plan.bpm,
  timeSignature: plan.timeSignature.label,
  sections: [
    for (var i = 0; i < plan.sections.length; i++)
      SongSection(
        name: plan.sections[i].name,
        position: i,
        lines: plan.sections[i].lines,
      ),
  ],
);
