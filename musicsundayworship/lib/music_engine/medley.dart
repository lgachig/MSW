import 'chord.dart';
import 'music_key.dart';
import 'transposer.dart';

/// Musical bridge / modulation transition between two segments in a medley.
class MedleyBridge {
  const MedleyBridge({
    this.label = 'Puente de transición',
    this.chords = const [],
    this.bars = 4,
    this.notes,
  });

  final String label;
  final List<String> chords;
  final int bars;
  final String? notes;

  /// Suggests a worship bridge chord progression transitioning from [fromKey]
  /// into [toKey] (for example `V7sus4 -> V7` preparing the target tonic).
  factory MedleyBridge.suggestTransition(
    String? fromKey,
    String? toKey, {
    int bars = 4,
  }) {
    final source = Transposer.parseKey(fromKey);
    final target = Transposer.parseKey(toKey);
    if (target == null) {
      return MedleyBridge(
        label: 'Puente instrumental',
        chords: fromKey != null ? [fromKey] : const ['C'],
        bars: bars,
      );
    }

    if (source == null || source.semitone == target.semitone) {
      return MedleyBridge(
        label: 'Puente en ${target.tonic}',
        chords: [target.tonic.toString()],
        bars: bars,
        notes: 'Mantener tonalidad en ${target.tonic}',
      );
    }

    final diff = Transposer.signedSemitones(source, target);
    // Dominant V chord resolving cleanly to the new tonic: target + 7 semitones.
    final vChord = Transposer.transpose(
      Chord(root: target.tonic, quality: '7'),
      7,
      targetKey: target,
    );
    final vSusChord = Transposer.transpose(
      Chord(root: target.tonic, quality: '7sus4'),
      7,
      targetKey: target,
    );
    final diffLabel = Transposer.formatSemitoneDifference(diff);

    return MedleyBridge(
      label: 'Modulación ${source.tonic} → ${target.tonic}',
      chords: [vSusChord.toString(), vChord.toString()],
      bars: bars,
      notes: 'Cambio de tono: $diffLabel',
    );
  }

  MedleyBridge copyWith({
    String? label,
    List<String>? chords,
    int? bars,
    String? notes,
    bool clearNotes = false,
  }) => MedleyBridge(
    label: label ?? this.label,
    chords: chords ?? this.chords,
    bars: bars ?? this.bars,
    notes: clearNotes ? null : (notes ?? this.notes),
  );

  Map<String, dynamic> toJson() => {
    'label': label,
    'chords': chords,
    'bars': bars,
    if (notes != null) 'notes': notes,
  };

  factory MedleyBridge.fromJson(Map<String, dynamic> json) => MedleyBridge(
    label: json['label'] as String? ?? 'Puente de transición',
    chords:
        (json['chords'] as List<dynamic>?)?.map((e) => e.toString()).toList() ??
        const [],
    bars: (json['bars'] as num?)?.toInt() ?? 4,
    notes: json['notes'] as String?,
  );
}

/// A single section step inside a medley segment with its own repetition count.
class MedleySectionStep {
  const MedleySectionStep({
    required this.name,
    this.repeatCount = 1,
  });

  final String name;
  final int repeatCount;

  String get displayLabel =>
      repeatCount > 1 ? '$name (${repeatCount}x)' : name;

  MedleySectionStep copyWith({
    String? name,
    int? repeatCount,
  }) => MedleySectionStep(
    name: name ?? this.name,
    repeatCount: (repeatCount ?? this.repeatCount).clamp(1, 16),
  );

  Map<String, dynamic> toJson() => {
    'name': name,
    'repeatCount': repeatCount,
  };

  factory MedleySectionStep.fromJson(Map<String, dynamic> json) =>
      MedleySectionStep(
        name: json['name'] as String? ?? 'Sección',
        repeatCount: ((json['repeatCount'] as num?)?.toInt() ?? 1).clamp(1, 16),
      );
}

/// One song slice inside a medley, specifying selected sections, target key,
/// and an optional musical bridge to transition into the next segment.
class MedleySegment {
  const MedleySegment({
    required this.id,
    required this.songId,
    required this.songTitle,
    this.originalKey,
    this.targetKey,
    this.selectedSectionNames = const [],
    this.sectionSteps = const [],
    this.bridgeAfter,
  });

  final String id;
  final int songId;
  final String songTitle;
  final String? originalKey;
  final String? targetKey;

  /// Specific section names selected from the song (empty = include all sections).
  final List<String> selectedSectionNames;

  /// Ordered section structure for this segment, including repetitions per section.
  final List<MedleySectionStep> sectionSteps;

  /// Optional transition bridge played after this segment before the next one.
  final MedleyBridge? bridgeAfter;

  /// Ordered steps resolved from [sectionSteps] or fallback [selectedSectionNames].
  List<MedleySectionStep> get resolvedSteps {
    if (sectionSteps.isNotEmpty) return sectionSteps;
    return [
      for (final name in selectedSectionNames)
        MedleySectionStep(name: name, repeatCount: 1),
    ];
  }

  String? get effectiveKey =>
      (targetKey != null && targetKey!.trim().isNotEmpty)
          ? targetKey
          : originalKey;

  int? get semitoneShift =>
      Transposer.semitoneDifferenceBetween(originalKey, effectiveKey);

  /// Transposes [chords] from [originalKey] to [effectiveKey] for this segment.
  List<Chord> transposeChords(List<Chord> chords) {
    final source = Transposer.parseKey(originalKey);
    final target = Transposer.parseKey(effectiveKey);
    if (source == null || target == null) return chords;
    final semitones = source.semitonesTo(target);
    if (semitones == 0 && target == source) return chords;
    return chords
        .map((c) => Transposer.transpose(c, semitones, targetKey: target))
        .toList(growable: false);
  }

  MedleySegment copyWith({
    String? id,
    int? songId,
    String? songTitle,
    String? originalKey,
    String? targetKey,
    bool clearTargetKey = false,
    List<String>? selectedSectionNames,
    List<MedleySectionStep>? sectionSteps,
    MedleyBridge? bridgeAfter,
    bool clearBridgeAfter = false,
  }) => MedleySegment(
    id: id ?? this.id,
    songId: songId ?? this.songId,
    songTitle: songTitle ?? this.songTitle,
    originalKey: originalKey ?? this.originalKey,
    targetKey: clearTargetKey ? null : (targetKey ?? this.targetKey),
    selectedSectionNames: selectedSectionNames ?? this.selectedSectionNames,
    sectionSteps: sectionSteps ?? this.sectionSteps,
    bridgeAfter: clearBridgeAfter ? null : (bridgeAfter ?? this.bridgeAfter),
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'songId': songId,
    'songTitle': songTitle,
    if (originalKey != null) 'originalKey': originalKey,
    if (targetKey != null) 'targetKey': targetKey,
    'selectedSectionNames': selectedSectionNames,
    if (sectionSteps.isNotEmpty)
      'sectionSteps': sectionSteps.map((s) => s.toJson()).toList(),
    if (bridgeAfter != null) 'bridgeAfter': bridgeAfter!.toJson(),
  };

  factory MedleySegment.fromJson(Map<String, dynamic> json) => MedleySegment(
    id: json['id'] as String? ?? 'seg_0',
    songId: (json['songId'] as num).toInt(),
    songTitle: json['songTitle'] as String? ?? 'Canción',
    originalKey: json['originalKey'] as String?,
    targetKey: json['targetKey'] as String?,
    selectedSectionNames:
        (json['selectedSectionNames'] as List<dynamic>?)
            ?.map((e) => e.toString())
            .toList() ??
        const [],
    sectionSteps:
        (json['sectionSteps'] as List<dynamic>?)
            ?.whereType<Map<String, dynamic>>()
            .map(MedleySectionStep.fromJson)
            .toList() ??
        const [],
    bridgeAfter: json['bridgeAfter'] is Map<String, dynamic>
        ? MedleyBridge.fromJson(json['bridgeAfter'] as Map<String, dynamic>)
        : null,
  );
}

/// Complete medley arrangement combining multiple songs, sections, keys, and bridges.
class MedleyPlan {
  const MedleyPlan({
    this.id,
    required this.name,
    this.tempo = 120,
    this.timeSignature = '4/4',
    this.notes,
    this.segments = const [],
  });

  final int? id;
  final String name;
  final int tempo;
  final String timeSignature;
  final String? notes;
  final List<MedleySegment> segments;

  /// Summary of key flow across segments (e.g. `C → D → E`).
  String get keyProgressionLabel {
    final keys = segments
        .map((s) => s.effectiveKey)
        .whereType<String>()
        .where((k) => k.trim().isNotEmpty)
        .toList();
    return keys.join(' → ');
  }

  /// Resolves the ordered [MusicKey] targets for each segment.
  List<MusicKey?> get targetMusicKeys => segments
      .map((s) => Transposer.parseKey(s.effectiveKey))
      .toList(growable: false);

  MedleyPlan copyWith({
    int? id,
    String? name,
    int? tempo,
    String? timeSignature,
    String? notes,
    bool clearNotes = false,
    List<MedleySegment>? segments,
  }) => MedleyPlan(
    id: id ?? this.id,
    name: name ?? this.name,
    tempo: tempo ?? this.tempo,
    timeSignature: timeSignature ?? this.timeSignature,
    notes: clearNotes ? null : (notes ?? this.notes),
    segments: segments ?? this.segments,
  );

  Map<String, dynamic> toJson() => {
    'name': name,
    'tempo': tempo,
    'timeSignature': timeSignature,
    if (notes != null) 'notes': notes,
    'segments': segments.map((s) => s.toJson()).toList(),
  };

  factory MedleyPlan.fromJson(Map<String, dynamic> json, {int? id}) => MedleyPlan(
    id: id,
    name: json['name'] as String? ?? 'Medley',
    tempo: (json['tempo'] as num?)?.toInt() ?? 120,
    timeSignature: json['timeSignature'] as String? ?? '4/4',
    notes: json['notes'] as String?,
    segments:
        (json['segments'] as List<dynamic>?)
            ?.whereType<Map<String, dynamic>>()
            .map(MedleySegment.fromJson)
            .toList() ??
        const [],
  );
}
