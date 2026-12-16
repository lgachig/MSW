import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path_provider/path_provider.dart';

part 'database.g.dart';

class Songs extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get title => text()();
  TextColumn get author => text().nullable()();
  TextColumn get source => text().nullable()();
  TextColumn get originalKey => text().nullable()();
  TextColumn get label => text().nullable()();
  IntColumn get tempo => integer().nullable()();
  TextColumn get timeSignature => text().nullable()();
  TextColumn get photoPath => text().nullable()();
}

class Sections extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get songId =>
      integer().references(Songs, #id, onDelete: KeyAction.cascade)();
  TextColumn get name => text()();
  IntColumn get position => integer()();
}

class Lines extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get sectionId =>
      integer().references(Sections, #id, onDelete: KeyAction.cascade)();
  TextColumn get content => text()();
  IntColumn get position => integer()();
}

class ChordPlacements extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get lineId =>
      integer().references(Lines, #id, onDelete: KeyAction.cascade)();
  TextColumn get chord => text()();
  IntColumn get position => integer()();
}

class Arrangements extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get songId =>
      integer().references(Songs, #id, onDelete: KeyAction.cascade)();
  TextColumn get name => text()();
  TextColumn get content => text()();
}

class PhotoQueueItems extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get filePath => text()();
  TextColumn get songTitle => text().nullable()();
  TextColumn get status => text()();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
  TextColumn get errorMessage => text().nullable()();
  TextColumn get resultJson => text().nullable()();
}

class Playlists extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text()();
  DateTimeColumn get serviceDate => dateTime()();
  TextColumn get notes => text().nullable()();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
}

class PlaylistItems extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get playlistId =>
      integer().references(Playlists, #id, onDelete: KeyAction.cascade)();
  IntColumn get songId =>
      integer().references(Songs, #id, onDelete: KeyAction.cascade)();
  IntColumn get position => integer()();
  TextColumn get assignedKey => text().nullable()();
}

class Medleys extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text()();
  IntColumn get tempo => integer().withDefault(const Constant(120))();
  TextColumn get timeSignature =>
      text().withDefault(const Constant('4/4'))();
  TextColumn get notes => text().nullable()();
  TextColumn get segmentsJson => text()();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
}

class AiActivityLogs extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get agentName => text()();
  TextColumn get inputSummary => text()();
  TextColumn get outputSummary => text()();
  TextColumn get decision => text()();
  BoolColumn get isRemoteAi => boolean().withDefault(const Constant(false))();
  IntColumn get retryCount => integer().withDefault(const Constant(0))();
  TextColumn get errorMessage => text().nullable()();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get decidedAt => dateTime().nullable()();
}

class AppPreferences extends Table {
  TextColumn get key => text()();
  TextColumn get value => text()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {key};
}

@DriftDatabase(
  tables: [
    Songs,
    Sections,
    Lines,
    ChordPlacements,
    Arrangements,
    PhotoQueueItems,
    Playlists,
    PlaylistItems,
    Medleys,
    AiActivityLogs,
    AppPreferences,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase({QueryExecutor? executor}) : super(executor ?? _openConnection());

  @override
  int get schemaVersion => 9;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (Migrator m) => m.createAll(),
    onUpgrade: (Migrator m, int from, int to) async {
      if (from < 2) {
        await m.addColumn(songs, songs.label);
      }
      if (from < 3) {
        await m.createTable(arrangements);
      }
      if (from < 4) {
        await m.addColumn(songs, songs.photoPath);
      }
      if (from < 5) {
        await m.createTable(photoQueueItems);
      }
      if (from < 6) {
        await m.createTable(playlists);
        await m.createTable(playlistItems);
      }
      if (from < 7) {
        await m.createTable(medleys);
      }
      if (from < 8) {
        await m.createTable(aiActivityLogs);
      }
      if (from < 9) {
        await m.createTable(appPreferences);
      }
    },
  );
}

QueryExecutor _openConnection() {
  return LazyDatabase(() async {
    final directory = await getApplicationDocumentsDirectory();
    return NativeDatabase.createInBackground(
      File('${directory.path}/musicsundayworship.sqlite'),
    );
  });
}
