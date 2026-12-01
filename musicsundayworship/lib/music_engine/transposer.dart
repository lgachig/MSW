import 'chord.dart';
import 'music_key.dart';
import 'note_name.dart';

/// Transposes chord pitches without changing their quality.
class Transposer {
  const Transposer();

  /// Moves [chord] by [semitones]. A [targetKey] controls enharmonic spelling.
  static Chord transpose(Chord chord, int semitones, {MusicKey? targetKey}) {
    final previous = chord.transpositionState;
    final original =
        previous ??
        ChordTranspositionState(
          root: chord.root,
          bass: chord.bass,
          semitones: 0,
        );
    final accumulated = (original.semitones + semitones) % 12;
    if (targetKey == null && previous != null && accumulated == 0) {
      return Chord(
        root: original.root,
        quality: chord.quality,
        bass: original.bass,
      );
    }

    final flats =
        targetKey?.prefersFlats ??
        (chord.root.accidental == 'b' || chord.bass?.accidental == 'b');
    final result = Chord(
      root: _move(chord.root, semitones, preferFlats: flats),
      quality: chord.quality,
      bass: chord.bass == null
          ? null
          : _move(chord.bass!, semitones, preferFlats: flats),
    );
    return result.withTranspositionState(
      accumulated == 0
          ? null
          : ChordTranspositionState(
              root: original.root,
              bass: original.bass,
              semitones: accumulated,
            ),
    );
  }

  /// Moves a chord from [sourceKey] to [targetKey].
  static Chord transposeToKey(
    Chord chord,
    MusicKey sourceKey,
    MusicKey targetKey,
  ) => transpose(chord, sourceKey.semitonesTo(targetKey), targetKey: targetKey);

  /// Parses a key string (such as `C`, `F#m`, `Bb`, `Do`, `Solm`) into [MusicKey].
  static MusicKey? parseKey(String? value) {
    if (value == null) return null;
    final trimmed = value.trim();
    if (trimmed.isEmpty) return null;
    final root = Chord.parse(trimmed)?.root ?? NoteName.parse(trimmed);
    return root == null ? null : MusicKey(root);
  }

  /// Shortest signed semitone shift from [from] to [to] in `[-5, 6]`.
  static int signedSemitones(MusicKey from, MusicKey to) {
    final diff = (to.semitone - from.semitone) % 12;
    return diff > 6 ? diff - 12 : diff;
  }

  /// Signed semitone difference between [originalKey] and [churchKey],
  /// or `null` if either key cannot be parsed.
  static int? semitoneDifferenceBetween(
    String? originalKey,
    String? churchKey,
  ) {
    final from = parseKey(originalKey);
    final to = parseKey(churchKey);
    if (from == null || to == null) return null;
    return signedSemitones(from, to);
  }

  /// Formats a signed semitone shift (e.g. `+2 semitonos`, `-1 semitono`, `0 semitonos`).
  static String formatSemitoneDifference(
    int semitones, {
    bool compact = false,
  }) {
    final sign = semitones > 0 ? '+' : '';
    if (compact) return '$sign$semitones st';
    final abs = semitones.abs();
    final unit = abs == 1 ? 'semitono' : 'semitonos';
    return '$sign$semitones $unit';
  }

  Chord move(Chord chord, int semitones, {MusicKey? targetKey}) =>
      transpose(chord, semitones, targetKey: targetKey);

  Chord toKey(Chord chord, MusicKey sourceKey, MusicKey targetKey) =>
      transposeToKey(chord, sourceKey, targetKey);

  static NoteName _move(
    NoteName note,
    int semitones, {
    required bool preferFlats,
  }) {
    final pitch = (note.semitone + semitones) % 12 < 0
        ? (note.semitone + semitones) % 12 + 12
        : (note.semitone + semitones) % 12;
    const sharps = [
      'C',
      'C#',
      'D',
      'D#',
      'E',
      'F',
      'F#',
      'G',
      'G#',
      'A',
      'A#',
      'B',
    ];
    const flats = [
      'C',
      'Db',
      'D',
      'Eb',
      'E',
      'F',
      'Gb',
      'G',
      'Ab',
      'A',
      'Bb',
      'B',
    ];
    return NoteName.parse((preferFlats ? flats : sharps)[pitch])!;
  }
}
