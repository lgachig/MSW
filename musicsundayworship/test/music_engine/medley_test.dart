import 'package:flutter_test/flutter_test.dart';
import 'package:musicsundayworship/music_engine/music_engine.dart';

void main() {
  group('Medley model (MSW-42)', () {
    test('transposes chords per segment transition key', () {
      const seg1 = MedleySegment(
        id: 'seg_1',
        songId: 1,
        songTitle: 'Canción 1',
        originalKey: 'C',
        targetKey: 'C',
        selectedSectionNames: ['Coro'],
      );
      const seg2 = MedleySegment(
        id: 'seg_2',
        songId: 2,
        songTitle: 'Canción 2',
        originalKey: 'G',
        targetKey: 'D', // -5 / +7 semitones
        selectedSectionNames: ['Verso 1', 'Coro'],
      );
      const seg3 = MedleySegment(
        id: 'seg_3',
        songId: 3,
        songTitle: 'Canción 3',
        originalKey: 'D',
        targetKey: 'E', // +2 semitones
      );

      final chords1 = [Chord.parse('C')!, Chord.parse('G')!];
      final chords2 = [Chord.parse('G')!, Chord.parse('Em')!];
      final chords3 = [Chord.parse('D')!, Chord.parse('A')!];

      expect(
        seg1.transposeChords(chords1).map((c) => c.toString()).toList(),
        ['C', 'G'],
      );
      expect(
        seg2.transposeChords(chords2).map((c) => c.toString()).toList(),
        ['D', 'Bm'],
      );
      expect(
        seg3.transposeChords(chords3).map((c) => c.toString()).toList(),
        ['E', 'B'],
      );
      expect(seg3.semitoneShift, 2);
    });

    test('MedleyBridge.suggestTransition computes modulation dominant chords', () {
      final modBridge = MedleyBridge.suggestTransition('C', 'D', bars: 4);
      expect(modBridge.label, 'Modulación C → D');
      expect(modBridge.chords, ['A7sus4', 'A7']);
      expect(modBridge.bars, 4);
      expect(modBridge.notes, contains('+2 semitonos'));

      final sameKeyBridge = MedleyBridge.suggestTransition('G', 'G', bars: 2);
      expect(sameKeyBridge.chords, ['G']);
      expect(sameKeyBridge.bars, 2);
    });

    test('MedleyPlan serializes and deserializes with segments and bridges', () {
      const plan = MedleyPlan(
        id: 5,
        name: 'Medley Dominical',
        tempo: 128,
        timeSignature: '4/4',
        segments: [
          MedleySegment(
            id: 's1',
            songId: 10,
            songTitle: 'Intro Song',
            originalKey: 'C',
            targetKey: 'C',
            selectedSectionNames: ['Coro'],
            bridgeAfter: MedleyBridge(
              label: 'Sube a Re',
              chords: ['A7sus4', 'A7'],
              bars: 4,
              notes: 'Crescendo',
            ),
          ),
          MedleySegment(
            id: 's2',
            songId: 11,
            songTitle: 'Second Song',
            originalKey: 'G',
            targetKey: 'D',
            selectedSectionNames: ['Verso 1'],
          ),
        ],
      );

      expect(plan.keyProgressionLabel, 'C → D');

      final roundtrip = MedleyPlan.fromJson(plan.toJson(), id: 5);
      expect(roundtrip.id, 5);
      expect(roundtrip.name, 'Medley Dominical');
      expect(roundtrip.tempo, 128);
      expect(roundtrip.segments.length, 2);
      expect(roundtrip.segments[0].bridgeAfter?.chords, ['A7sus4', 'A7']);
      expect(roundtrip.segments[1].targetKey, 'D');
    });
  });
}
