import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'database.dart';
import 'song_repository.dart';

extension ThemeModeLabels on ThemeMode {
  String get storageValue => switch (this) {
    ThemeMode.system => 'system',
    ThemeMode.light => 'light',
    ThemeMode.dark => 'dark',
  };

  String get spanishLabel => switch (this) {
    ThemeMode.system => 'Sistema',
    ThemeMode.light => 'Claro',
    ThemeMode.dark => 'Oscuro',
  };

  static ThemeMode fromStorage(String? raw) => switch (raw) {
    'light' => ThemeMode.light,
    'dark' => ThemeMode.dark,
    _ => ThemeMode.system,
  };
}

abstract interface class ThemeRepository {
  Future<ThemeMode> readThemeMode();
  Stream<ThemeMode> watchThemeMode();
  Future<void> saveThemeMode(ThemeMode mode);
}

class DriftThemeRepository implements ThemeRepository {
  DriftThemeRepository(this.database);

  static const String preferenceKey = 'app_theme_mode';

  final AppDatabase database;

  @override
  Future<ThemeMode> readThemeMode() async {
    final row = await (database.select(
      database.appPreferences,
    )..where((t) => t.key.equals(preferenceKey))).getSingleOrNull();
    return ThemeModeLabels.fromStorage(row?.value);
  }

  @override
  Stream<ThemeMode> watchThemeMode() {
    final query = database.select(database.appPreferences)
      ..where((t) => t.key.equals(preferenceKey));
    return query.watchSingleOrNull().map(
      (row) => ThemeModeLabels.fromStorage(row?.value),
    );
  }

  @override
  Future<void> saveThemeMode(ThemeMode mode) async {
    await database
        .into(database.appPreferences)
        .insertOnConflictUpdate(
          AppPreferencesCompanion.insert(
            key: preferenceKey,
            value: mode.storageValue,
            updatedAt: clock.now(),
          ),
        );
  }
}

class InMemoryThemeRepository implements ThemeRepository {
  InMemoryThemeRepository([ThemeMode initial = ThemeMode.system])
    : _mode = initial;

  ThemeMode _mode;
  final _controller = StreamController<ThemeMode>.broadcast();

  ThemeMode get current => _mode;

  @override
  Future<ThemeMode> readThemeMode() async => _mode;

  @override
  Stream<ThemeMode> watchThemeMode() {
    return Stream.multi((controller) {
      controller.add(_mode);
      final sub = _controller.stream.listen(controller.add);
      controller.onCancel = sub.cancel;
    });
  }

  @override
  Future<void> saveThemeMode(ThemeMode mode) async {
    _mode = mode;
    if (!_controller.isClosed) {
      _controller.add(_mode);
    }
  }

  void dispose() {
    _controller.close();
  }
}

final themeRepositoryProvider = Provider<ThemeRepository>((ref) {
  final db = ref.watch(appDatabaseProvider);
  return DriftThemeRepository(db);
});

final appThemeModeProvider = StreamProvider<ThemeMode>((ref) {
  final repo = ref.watch(themeRepositoryProvider);
  return repo.watchThemeMode();
});
