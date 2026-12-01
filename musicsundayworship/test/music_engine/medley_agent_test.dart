import 'package:flutter_test/flutter_test.dart';
import 'package:musicsundayworship/music_engine/music_engine.dart';

void main() {
  group('MedleyAgent (MSW-43)', () {
    test('parses multi-page OCR output into individual song candidates', () {
      const page1 = '''
1. Alabaré (C)
Autor: Dominio Público
Fuente: Himnario
[Coro]
C         G
Alabaré a mi Señor

2. Cuan Grande Es Dios (E)
Autor: Chris Tomlin
''';
      const page2 = '''
[Verso 1]
E        C#m
El esplendor de un Rey

---
3. Grande Eres Tú (D)
Autor: Marcos Witt
[Coro]
D       A
Grande eres Tú
''';

      final candidates = MedleyAgent.parsePages([page1, page2]);
      expect(candidates.length, 3);

      expect(candidates[0].title, 'Alabaré');
      expect(candidates[0].author, 'Dominio Público');
      expect(candidates[0].source, 'Himnario');
      expect(candidates[0].detectedKey, 'C');
      expect(candidates[0].sectionNames, ['Coro']);

      expect(candidates[1].title, 'Cuan Grande Es Dios');
      expect(candidates[1].author, 'Chris Tomlin');
      expect(candidates[1].detectedKey, 'E');

      expect(candidates[2].title, 'Grande Eres Tú');
      expect(candidates[2].author, 'Marcos Witt');
      expect(candidates[2].detectedKey, 'D');
    });

    test('suggests harmonically compatible order, target keys, and bridges with confirmation required', () {
      const candidates = [
        MedleySongCandidate(
          title: 'Canción C',
          detectedKey: 'C',
          rawContent: '[Coro]\nC  G\nLetra',
        ),
        MedleySongCandidate(
          title: 'Canción E',
          detectedKey: 'E',
          rawContent: '[Coro]\nE  B\nLetra',
        ),
        MedleySongCandidate(
          title: 'Canción D',
          detectedKey: 'D',
          rawContent: '[Coro]\nD  A\nLetra',
        ),
      ];

      final proposal = MedleyAgent.suggestProposal(
        candidates,
        medleyName: 'Medley Sugerido',
      );

      expect(proposal.requiresConfirmation, isTrue);
      // C -> D (+2) -> E (+2) is smoother than C -> E (+4) -> D (-2)
      expect(
        proposal.candidates.map((c) => c.title).toList(),
        ['Canción C', 'Canción D', 'Canción E'],
      );
      expect(
        proposal.candidates.map((c) => c.suggestedTargetKey).toList(),
        ['C', 'D', 'E'],
      );
      expect(proposal.bridges.length, 3);
      expect(proposal.bridges[0]?.chords, ['A7sus4', 'A7']);
      expect(proposal.bridges[1]?.chords, ['B7sus4', 'B7']);
      expect(proposal.bridges[2], isNull);
    });
  });
}
