import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:musicsundayworship/data/song_repository.dart';
import 'package:musicsundayworship/music_engine/song_structure.dart';
import 'package:musicsundayworship/features/capture/offline_photo_queue.dart';
import 'package:musicsundayworship/features/capture/remote_digitize_service.dart';
import 'package:musicsundayworship/features/library/library_page.dart';
import 'package:musicsundayworship/features/songs/song_review_correction_page.dart';

class _FakeSongRepository implements SongRepository {
  _FakeSongRepository(this.songs);

  final List<SongDocument> songs;

  @override
  Future<SongDocument> create(SongDocument song) => throw UnimplementedError();
  @override
  Future<void> delete(int id) async {
    songs.removeWhere((s) => s.id == id);
  }
  @override
  Future<List<SongArrangement>> readArrangements(int songId) =>
      throw UnimplementedError();
  @override
  Future<SongDocument?> read(int id) => throw UnimplementedError();
  @override
  Future<List<SongDocument>> readAll() async => songs;
  @override
  Future<SongDocument> update(SongDocument song) => throw UnimplementedError();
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
  Future<SongStructure> createStructure(SongStructure s) =>
      throw UnimplementedError();
  @override
  Future<List<SongStructure>> readStructures(int songId) async => [];
  @override
  Future<SongStructure> updateStructure(SongStructure s) =>
      throw UnimplementedError();
  @override
  Future<void> deleteStructure(int id) async {}
  @override
  Future<SongStructure> duplicateStructure(int id, {String? newName}) =>
      throw UnimplementedError();
  @override
  Future<SongDocument> updateTempoAndSignature(
    int songId, {
    int? tempo,
    String? timeSignature,
  }) =>
      throw UnimplementedError();
  @override
  Stream<List<SongDocument>> watchAll() => Stream.value(songs);
}

Widget _app(List<SongDocument> songs) => ProviderScope(
  overrides: [
    songRepositoryProvider.overrideWithValue(_FakeSongRepository(songs)),
  ],
  child: const MaterialApp(home: LibraryPage()),
);

void main() {
  testWidgets('filters songs while typing title or author', (tester) async {
    await tester.pumpWidget(
      _app([
        const SongDocument(title: 'Casa de Dios', author: 'Música Uno'),
        const SongDocument(title: 'Santo', author: 'Música Dos'),
      ]),
    );
    await tester.pump();

    expect(find.text('Casa de Dios'), findsOneWidget);
    expect(find.text('Santo'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'dos');
    await tester.pump();

    expect(find.text('Casa de Dios'), findsNothing);
    expect(find.text('Santo'), findsOneWidget);
  });

  testWidgets('shows author and source for each song', (tester) async {
    await tester.pumpWidget(
      _app([
        const SongDocument(
          title: 'Canción visible',
          author: 'Autor visible',
          source: 'Fuente visible',
        ),
      ]),
    );
    await tester.pump();

    expect(find.text('Autor visible · Fuente visible'), findsOneWidget);
  });

  testWidgets('shows empty state and first-song action', (tester) async {
    var pressed = false;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          songRepositoryProvider.overrideWithValue(_FakeSongRepository([])),
        ],
        child: MaterialApp(home: LibraryPage(onAddSong: () => pressed = true)),
      ),
    );
    await tester.pump();

    expect(find.text('Tu biblioteca está vacía'), findsOneWidget);
    await tester.tap(find.text('Agregar primera canción'));
    expect(pressed, isTrue);
  });

  testWidgets('shows empty state before the repository stream emits', (
    tester,
  ) async {
    final repository = _NeverEmitsSongRepository();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [songRepositoryProvider.overrideWithValue(repository)],
        child: const MaterialApp(home: LibraryPage()),
      ),
    );

    expect(find.text('Tu biblioteca está vacía'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });

  testWidgets('filters by key and sorts by title', (tester) async {
    await tester.pumpWidget(
      _app([
        const SongDocument(title: 'Zeta', originalKey: 'G', label: 'Alabanza'),
        const SongDocument(title: 'Alfa', originalKey: 'C', label: 'Adoración'),
      ]),
    );
    await tester.pump();
    await tester.tap(find.byKey(const Key('library-filter-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('sort-option-title')));
    await tester.tap(find.byKey(const Key('filter-key-C')));
    await tester.tap(find.byKey(const Key('apply-filters-button')));
    await tester.pumpAndSettle();

    expect(find.text('Alfa'), findsOneWidget);
    expect(find.text('Zeta'), findsNothing);
  });

  testWidgets('opens Nueva canción sheet with manual and scan options', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app([
        const SongDocument(title: 'Fiel hasta el final', originalKey: 'G'),
      ]),
    );
    await tester.pump();

    await tester.tap(find.byKey(const Key('add-song-button')));
    await tester.pumpAndSettle();

    expect(find.text('Crear manualmente'), findsOneWidget);
    expect(find.text('Escanear foto con IA'), findsOneWidget);
  });

  testWidgets(
    'displays offline queue section with items in pending, processing, ready and error states',
    (tester) async {
      final now = DateTime.now();
      final items = [
        PhotoQueueItem(
          id: 1,
          filePath: '/tmp/p1.jpg',
          songTitle: 'Foto Uno',
          status: QueueStatus.pending,
          createdAt: now,
          updatedAt: now,
        ),
        PhotoQueueItem(
          id: 2,
          filePath: '/tmp/p2.jpg',
          songTitle: 'Foto Dos',
          status: QueueStatus.processing,
          createdAt: now,
          updatedAt: now,
        ),
        PhotoQueueItem(
          id: 3,
          filePath: '/tmp/p3.jpg',
          songTitle: 'Foto Tres',
          status: QueueStatus.ready,
          createdAt: now,
          updatedAt: now,
          resultJson: '{"title":"Foto Tres","key":"G","sections":[]}',
        ),
        PhotoQueueItem(
          id: 4,
          filePath: '/tmp/p4.jpg',
          songTitle: 'Foto Cuatro',
          status: QueueStatus.error,
          createdAt: now,
          updatedAt: now,
          errorMessage: 'Timeout de red',
        ),
      ];

      final queueRepo = InMemoryPhotoQueueRepository(items);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            songRepositoryProvider.overrideWithValue(_FakeSongRepository([])),
            photoQueueRepositoryProvider.overrideWithValue(queueRepo),
            photoQueueProcessorProvider
                .overrideWithValue(_FakePhotoQueueProcessor(queueRepo)),
          ],
          child: const MaterialApp(home: LibraryPage()),
        ),
      );
      await tester.pump();

      expect(find.byKey(const Key('offline-queue-section')), findsOneWidget);
      expect(find.text('Cola de digitalización (4)'), findsOneWidget);
      expect(find.text('Foto Uno'), findsOneWidget);
      expect(find.text('Estado: pendiente'), findsOneWidget);
      expect(find.byKey(const Key('status-pending-1')), findsOneWidget);

      expect(find.text('Foto Dos'), findsOneWidget);
      expect(find.text('Estado: procesando'), findsOneWidget);
      expect(find.byKey(const Key('status-processing-2')), findsOneWidget);

      expect(find.text('Foto Tres'), findsOneWidget);
      expect(find.text('Estado: listo'), findsOneWidget);
      expect(find.byKey(const Key('status-ready-3')), findsOneWidget);
      expect(find.byKey(const Key('open-queue-item-3')), findsOneWidget);

      expect(find.text('Foto Cuatro'), findsOneWidget);
      expect(find.text('Error: Timeout de red'), findsOneWidget);
      expect(find.byKey(const Key('status-error-4')), findsOneWidget);
    },
  );

  testWidgets('opens ready queue item into SongReviewCorrectionPage', (
    tester,
  ) async {
    final now = DateTime.now();
    final items = [
      PhotoQueueItem(
        id: 10,
        filePath: '/tmp/ready_song.jpg',
        songTitle: 'Grande y Fuerte',
        status: QueueStatus.ready,
        createdAt: now,
        updatedAt: now,
        resultJson:
            '{"title":"Grande y Fuerte","key":"Am","sections":[{"name":"Verso","lines":[{"text":"Tu amor es grande","chords":[{"chord":"Am","position":0}]}]}]}',
      ),
    ];

    final queueRepo = InMemoryPhotoQueueRepository(items);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          songRepositoryProvider.overrideWithValue(_FakeSongRepository([])),
          photoQueueRepositoryProvider.overrideWithValue(queueRepo),
        ],
        child: const MaterialApp(home: LibraryPage()),
      ),
    );
    await tester.pump();

    expect(find.byKey(const Key('open-queue-item-10')), findsOneWidget);
    await tester.tap(find.byKey(const Key('open-queue-item-10')));
    await tester.pumpAndSettle();

    expect(find.byType(SongReviewCorrectionPage), findsOneWidget);
    expect(find.widgetWithText(TextFormField, 'Grande y Fuerte'), findsOneWidget);
    expect(find.widgetWithText(TextFormField, 'Am'), findsOneWidget);
  });

  testWidgets('canceling swipe dismiss keeps the song in the library', (tester) async {
    final songs = [
      const SongDocument(id: 1, title: 'Canción a conservar', author: 'Autor 1'),
      const SongDocument(id: 2, title: 'Otra Canción', author: 'Autor 2'),
    ];
    await tester.pumpWidget(_app(songs));
    await tester.pump();

    expect(find.text('Canción a conservar'), findsOneWidget);

    // Swipe the first song to the left
    await tester.drag(find.text('Canción a conservar'), const Offset(-500, 0));
    await tester.pumpAndSettle();

    // Confirmation dialog should be visible
    expect(find.text('¿Eliminar canción?'), findsOneWidget);
    expect(
      find.text('¿Estás seguro de que deseas eliminar "Canción a conservar"? Esta acción no se puede deshacer.'),
      findsOneWidget,
    );

    // Tap "Cancelar"
    await tester.tap(find.byKey(const Key('cancel-delete-song-button')));
    await tester.pumpAndSettle();

    // Song is still visible
    expect(find.text('Canción a conservar'), findsOneWidget);
  });

  testWidgets('confirming swipe dismiss deletes the song from library and calls delete', (tester) async {
    final songs = [
      const SongDocument(id: 1, title: 'Canción a borrar', author: 'Autor 1'),
      const SongDocument(id: 2, title: 'Canción a mantener', author: 'Autor 2'),
    ];
    await tester.pumpWidget(_app(songs));
    await tester.pump();

    expect(find.text('Canción a borrar'), findsOneWidget);

    // Swipe the song to the left
    await tester.drag(find.text('Canción a borrar'), const Offset(-500, 0));
    await tester.pumpAndSettle();

    // Tap "Eliminar" in dialog
    await tester.tap(find.byKey(const Key('confirm-delete-song-button')));
    await tester.pumpAndSettle();

    // Song is gone from the UI
    expect(find.text('Canción a borrar'), findsNothing);
    expect(find.text('Canción a mantener'), findsOneWidget);
    expect(find.text('Canción "Canción a borrar" eliminada'), findsOneWidget);
  });
}

class _NeverEmitsSongRepository extends _FakeSongRepository {
  _NeverEmitsSongRepository() : super([]);

  @override
  Stream<List<SongDocument>> watchAll() => const Stream.empty();
}

class _FakePhotoQueueProcessor extends PhotoQueueProcessor {
  _FakePhotoQueueProcessor(PhotoQueueRepository repository)
      : super(
          repository: repository,
          digitizeService: _NoopDigitizeService(),
        );

  @override
  Future<int> processPendingQueue() async => 0;
}

class _NoopDigitizeService implements RemoteDigitizeService {
  @override
  Future<DigitizedSong> digitize(String imagePath) async =>
      const DigitizedSong(title: '', key: '', sections: []);
}
