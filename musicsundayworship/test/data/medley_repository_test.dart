import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:musicsundayworship/data/database.dart';
import 'package:musicsundayworship/data/medley_repository.dart';
import 'package:musicsundayworship/data/song_repository.dart';
import 'package:musicsundayworship/music_engine/music_engine.dart';

void main() {
  late AppDatabase database;
  late DriftSongRepository songRepo;
  late DriftMedleyRepository medleyRepo;

  setUp(() {
    database = AppDatabase(executor: NativeDatabase.memory());
    songRepo = DriftSongRepository(database);
    medleyRepo = DriftMedleyRepository(database);
  });

  tearDown(() => database.close());

  test('DriftMedleyRepository creates, reads, updates, watches, and deletes medleys', () async {
    const draft = MedleyPlan(
      name: 'Medley Vigilia',
      tempo: 110,
      timeSignature: '4/4',
      segments: [
        MedleySegment(
          id: 'seg_1',
          songId: 1,
          songTitle: 'Canción A',
          originalKey: 'C',
          targetKey: 'D',
          selectedSectionNames: ['Coro'],
          bridgeAfter: MedleyBridge(
            label: 'Puente a Mi',
            chords: ['B7sus4', 'B7'],
            bars: 4,
          ),
        ),
      ],
    );

    final created = await medleyRepo.create(draft);
    expect(created.id, isNotNull);
    expect(created.segments.single.bridgeAfter?.chords, ['B7sus4', 'B7']);

    final updated = await medleyRepo.update(
      created.copyWith(name: 'Medley Domingo', tempo: 124),
    );
    expect(updated.name, 'Medley Domingo');
    expect(updated.tempo, 124);

    final all = await medleyRepo.readAll();
    expect(all.single.name, 'Medley Domingo');
    expect((await medleyRepo.watchAll().first).single.id, created.id);

    await medleyRepo.delete(created.id!);
    expect(await medleyRepo.read(created.id!), isNull);
  });

  test('compileMedleyToRehearsalPlan transposes all 3 songs across bridges into RehearsalSongPlan', () async {
    final s1 = await songRepo.create(
      const SongDocument(
        title: 'Canción Uno',
        originalKey: 'C',
        sections: [
          SongSection(
            name: 'Verso 1',
            lines: [
              SongLine(
                content: 'Verso uno',
                chords: [ChordPlacementData(chord: 'C', position: 0)],
              ),
            ],
          ),
          SongSection(
            name: 'Coro',
            lines: [
              SongLine(
                content: 'Coro uno',
                chords: [
                  ChordPlacementData(chord: 'F', position: 0),
                  ChordPlacementData(chord: 'G', position: 6),
                ],
              ),
            ],
          ),
        ],
      ),
    );

    final s2 = await songRepo.create(
      const SongDocument(
        title: 'Canción Dos',
        originalKey: 'C',
        sections: [
          SongSection(
            name: 'Coro',
            lines: [
              SongLine(
                content: 'Coro dos',
                chords: [
                  ChordPlacementData(chord: 'C', position: 0),
                  ChordPlacementData(chord: 'G', position: 6),
                ],
              ),
            ],
          ),
        ],
      ),
    );

    final s3 = await songRepo.create(
      const SongDocument(
        title: 'Canción Tres',
        originalKey: 'D',
        sections: [
          SongSection(
            name: 'Puente',
            lines: [
              SongLine(
                content: 'Puente tres',
                chords: [ChordPlacementData(chord: 'D', position: 0)],
              ),
            ],
          ),
        ],
      ),
    );

    final medley = MedleyPlan(
      name: 'Medley 3 Canciones',
      tempo: 120,
      timeSignature: '4/4',
      segments: [
        MedleySegment(
          id: 'seg_1',
          songId: s1.id!,
          songTitle: s1.title,
          originalKey: 'C',
          targetKey: 'C',
          selectedSectionNames: const ['Coro'], // omit Verso 1
          bridgeAfter: MedleyBridge.suggestTransition('C', 'D', bars: 4),
        ),
        MedleySegment(
          id: 'seg_2',
          songId: s2.id!,
          songTitle: s2.title,
          originalKey: 'C',
          targetKey: 'D', // transposed +2 from C to D (C->D, G->A)
          selectedSectionNames: const ['Coro'],
          bridgeAfter: MedleyBridge.suggestTransition('D', 'E', bars: 4),
        ),
        MedleySegment(
          id: 'seg_3',
          songId: s3.id!,
          songTitle: s3.title,
          originalKey: 'D',
          targetKey: 'E', // transposed +2 from D to E (D->E)
          selectedSectionNames: const ['Puente'],
        ),
      ],
    );

    final songsById = {s1.id!: s1, s2.id!: s2, s3.id!: s3};
    final rehearsalPlan = compileMedleyToRehearsalPlan(medley, songsById);

    // 5 sections: Song1(Coro) + Bridge1 + Song2(Coro in D) + Bridge2 + Song3(Puente in E)
    expect(rehearsalPlan.sections.length, 5);
    expect(rehearsalPlan.sections[0].name, 'Canción Uno · Coro (C)');
    expect(
      rehearsalPlan.sections[0].allChords.map((c) => c.chord).toList(),
      ['F', 'G'],
    );

    expect(rehearsalPlan.sections[1].type, SectionType.puente);
    expect(rehearsalPlan.sections[1].name, contains('Modulación C → D'));
    expect(
      rehearsalPlan.sections[1].allChords.map((c) => c.chord).toList(),
      ['A7sus4', 'A7'],
    );

    expect(rehearsalPlan.sections[2].name, 'Canción Dos · Coro (D)');
    expect(
      rehearsalPlan.sections[2].allChords.map((c) => c.chord).toList(),
      ['D', 'A'],
    );

    expect(rehearsalPlan.sections[3].type, SectionType.puente);
    expect(rehearsalPlan.sections[3].name, contains('Modulación D → E'));
    expect(
      rehearsalPlan.sections[3].allChords.map((c) => c.chord).toList(),
      ['B7sus4', 'B7'],
    );

    expect(rehearsalPlan.sections[4].name, 'Canción Tres · Puente (E)');
    expect(
      rehearsalPlan.sections[4].allChords.map((c) => c.chord).toList(),
      ['E'],
    );
  });

  test('compileMedleyToRehearsalPlan expands sectionSteps repeatCount and repeated songs across medley', () async {
    final s1 = await songRepo.create(
      const SongDocument(
        title: 'Alabaré',
        originalKey: 'C',
        sections: [
          SongSection(
            name: 'Coro',
            lines: [
              SongLine(
                content: 'Alabaré',
                chords: [ChordPlacementData(chord: 'C', position: 0)],
              ),
            ],
          ),
        ],
      ),
    );
    final s2 = await songRepo.create(
      const SongDocument(
        title: 'Grande eres Tú',
        originalKey: 'D',
        sections: [
          SongSection(
            name: 'Puente',
            lines: [
              SongLine(
                content: 'Grande',
                chords: [ChordPlacementData(chord: 'D', position: 0)],
              ),
            ],
          ),
        ],
      ),
    );

    final medley = MedleyPlan(
      name: 'Medley con Repeticiones',
      segments: [
        MedleySegment(
          id: 'seg_1',
          songId: s1.id!,
          songTitle: s1.title,
          originalKey: 'C',
          targetKey: 'C',
          sectionSteps: const [
            MedleySectionStep(name: 'Coro', repeatCount: 2),
          ],
          bridgeAfter: MedleyBridge.suggestTransition('C', 'D', bars: 2),
        ),
        MedleySegment(
          id: 'seg_2',
          songId: s2.id!,
          songTitle: s2.title,
          originalKey: 'D',
          targetKey: 'D',
          sectionSteps: const [
            MedleySectionStep(name: 'Puente', repeatCount: 1),
          ],
        ),
        MedleySegment(
          id: 'seg_3_repeat_s1',
          songId: s1.id!,
          songTitle: s1.title,
          originalKey: 'C',
          targetKey: 'D', // Alabaré returns at the end modulated up to D!
          sectionSteps: const [
            MedleySectionStep(name: 'Coro', repeatCount: 2),
          ],
        ),
      ],
    );

    final plan = compileMedleyToRehearsalPlan(medley, {s1.id!: s1, s2.id!: s2});
    // 2 (s1 Coro x2) + 1 (bridge) + 1 (s2 Puente) + 2 (s1 repeat Coro x2 in D) = 6
    expect(plan.sections.length, 6);
    expect(plan.sections[0].displayTitle, 'Alabaré · Coro (C) (1/2)');
    expect(plan.sections[1].displayTitle, 'Alabaré · Coro (C) (2/2)');
    expect(plan.sections[2].type, SectionType.puente);
    expect(plan.sections[3].displayTitle, 'Grande eres Tú · Puente (D)');
    expect(plan.sections[4].displayTitle, 'Alabaré · Coro (D) (1/2)');
    expect(plan.sections[4].allChords.single.chord, 'D');
    expect(plan.sections[5].displayTitle, 'Alabaré · Coro (D) (2/2)');
    expect(plan.sections[5].allChords.single.chord, 'D');
  });
}
