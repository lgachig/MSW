import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:musicsundayworship/data/database.dart';
import 'package:musicsundayworship/data/theme_repository.dart';

void main() {
  late AppDatabase database;
  late DriftThemeRepository repository;

  setUp(() {
    database = AppDatabase(executor: NativeDatabase.memory());
    repository = DriftThemeRepository(database);
  });

  tearDown(() => database.close());

  test('defaults to ThemeMode.system and persists light/dark changes in SQLite', () async {
    expect(await repository.readThemeMode(), ThemeMode.system);

    await repository.saveThemeMode(ThemeMode.dark);
    expect(await DriftThemeRepository(database).readThemeMode(), ThemeMode.dark);

    await repository.saveThemeMode(ThemeMode.light);
    expect(await DriftThemeRepository(database).readThemeMode(), ThemeMode.light);
  });

  test('watchThemeMode emits initial and updated theme modes', () async {
    final emitted = <ThemeMode>[];
    final sub = repository.watchThemeMode().listen(emitted.add);
    addTearDown(sub.cancel);

    await pumpEventQueue();
    await repository.saveThemeMode(ThemeMode.dark);
    await pumpEventQueue();
    await repository.saveThemeMode(ThemeMode.system);
    await pumpEventQueue();

    expect(emitted, [ThemeMode.system, ThemeMode.dark, ThemeMode.system]);
  });
}
