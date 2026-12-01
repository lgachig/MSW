import 'package:flutter_test/flutter_test.dart';
import 'package:musicsundayworship/music_engine/music_engine.dart';

void main() {
  group('Transposer', () {
    test('moves roots and slash basses', () {
      expect(Transposer.transpose(Chord.parse('D/F#')!, 2).toString(), 'E/G#');
      expect(Transposer.transpose(Chord.parse('D/F#')!, -2).toString(), 'C/E');
    });

    test('uses the destination key spelling', () {
      expect(
        Transposer.transposeToKey(
          Chord.parse('Em')!,
          MusicKey.parse('G')!,
          MusicKey.parse('A')!,
        ).toString(),
        'F#m',
      );
      expect(
        Transposer.transposeToKey(
          Chord.parse('D')!,
          MusicKey.parse('G')!,
          MusicKey.parse('Eb')!,
        ).toString(),
        'Bb',
      );
      expect(
        Transposer.transposeToKey(
          Chord.parse('Em')!,
          MusicKey.parse('G')!,
          MusicKey.parse('Eb')!,
        ).toString(),
        'Cm',
      );
    });

    test('calculates intervals and wraps octaves', () {
      expect(MusicKey.parse('G')!.semitonesTo(MusicKey.parse('A')!), 2);
      expect(MusicKey.parse('A')!.semitonesTo(MusicKey.parse('G')!), 10);
      expect(Transposer.transpose(Chord.parse('C')!, 12).toString(), 'C');
      expect(Transposer.transpose(Chord.parse('C')!, -12).toString(), 'C');
      expect(Transposer.transpose(Chord.parse('C')!, -1).toString(), 'B');
    });

    test('restores original sharp and flat spellings on a round trip', () {
      for (final name in ['C#', 'Bb']) {
        final chord = Chord.parse(name)!;
        final moved = Transposer.transpose(chord, 1);
        expect(Transposer.transpose(moved, -1).toString(), name);
      }
    });

    test('restores root and slash bass spellings on a round trip', () {
      final chord = Chord.parse('Db/F#')!;
      final moved = Transposer.transpose(chord, 2);
      expect(Transposer.transpose(moved, -2).toString(), 'Db/F#');
    });

    test('supports instance APIs and accumulated transposition state', () {
      const transposer = Transposer();
      final chord = Chord.parse('C/E')!;
      expect(transposer.move(chord, 4).toString(), 'E/G#');
      expect(
        transposer
            .toKey(chord, MusicKey.parse('C')!, MusicKey.parse('D')!)
            .toString(),
        'D/F#',
      );
      final moved = transposer.move(chord, 5);
      expect(transposer.move(moved, 7).toString(), 'C/E');
    });

    test('uses flat source spellings and restores after a full cycle', () {
      final chord = Chord.parse('Bb/D')!;
      final moved = Transposer.transpose(chord, -1);
      expect(moved.toString(), 'A/Db');
      expect(Transposer.transpose(moved, 1).toString(), 'Bb/D');
      expect(
        Transposer.transpose(
          Chord.parse('C')!,
          -1,
          targetKey: MusicKey.parse('F')!,
        ).toString(),
        'B',
      );
    });

    test('MSW-41: calculates signed semitone differences accurately', () {
      expect(Transposer.semitoneDifferenceBetween('C', 'D'), 2);
      expect(Transposer.semitoneDifferenceBetween('C', 'B'), -1);
      expect(Transposer.semitoneDifferenceBetween('B', 'C'), 1);
      expect(Transposer.semitoneDifferenceBetween('G', 'F'), -2);
      expect(Transposer.semitoneDifferenceBetween('E', 'G'), 3);
      expect(Transposer.semitoneDifferenceBetween('A', 'Ab'), -1);
      expect(Transposer.semitoneDifferenceBetween('D', 'D'), 0);
      expect(Transposer.semitoneDifferenceBetween('C', 'F#'), 6);
      expect(Transposer.semitoneDifferenceBetween('Am', 'Bm'), 2);
      expect(Transposer.semitoneDifferenceBetween('F#m', 'Em'), -2);
      expect(Transposer.semitoneDifferenceBetween('Do', 'Re'), 2);
      expect(Transposer.semitoneDifferenceBetween(null, 'D'), isNull);
      expect(Transposer.semitoneDifferenceBetween('C', ''), isNull);

      expect(Transposer.formatSemitoneDifference(0), '0 semitonos');
      expect(Transposer.formatSemitoneDifference(1), '+1 semitono');
      expect(Transposer.formatSemitoneDifference(2), '+2 semitonos');
      expect(Transposer.formatSemitoneDifference(-1), '-1 semitono');
      expect(Transposer.formatSemitoneDifference(-3), '-3 semitonos');
      expect(
        Transposer.formatSemitoneDifference(2, compact: true),
        '+2 st',
      );
      expect(
        Transposer.formatSemitoneDifference(-1, compact: true),
        '-1 st',
      );
    });
  });
}
