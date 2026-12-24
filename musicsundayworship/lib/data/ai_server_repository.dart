import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'database.dart';
import 'song_repository.dart';

/// Persists the configurable remote AI server base URL in local SQLite,
/// falling back to the compile-time `--dart-define=MSW_DIGITIZE_API_URL`
/// value when no override is saved on the device.
abstract interface class AiServerRepository {
  static const String compileTimeDefaultUrl = String.fromEnvironment(
    'MSW_DIGITIZE_API_URL',
  );

  Future<String> readBaseUrl();
  Stream<String> watchBaseUrl();
  Future<void> saveBaseUrl(String url);
}

String normalizeAiServerUrl(String raw) {
  var trimmed = raw.trim();
  while (trimmed.endsWith('/')) {
    trimmed = trimmed.substring(0, trimmed.length - 1);
  }
  return trimmed;
}

class DriftAiServerRepository implements AiServerRepository {
  DriftAiServerRepository(this.database);

  static const String preferenceKey = 'ai_server_base_url';

  final AppDatabase database;

  String _resolve(String? stored) {
    final normalized = normalizeAiServerUrl(stored ?? '');
    if (normalized.isNotEmpty) return normalized;
    return normalizeAiServerUrl(AiServerRepository.compileTimeDefaultUrl);
  }

  @override
  Future<String> readBaseUrl() async {
    try {
      final row = await (database.select(
        database.appPreferences,
      )..where((t) => t.key.equals(preferenceKey))).getSingleOrNull();
      return _resolve(row?.value);
    } on MissingPluginException {
      return _resolve(null);
    }
  }

  @override
  Stream<String> watchBaseUrl() {
    try {
      final query = database.select(database.appPreferences)
        ..where((t) => t.key.equals(preferenceKey));
      return query.watchSingleOrNull().map((row) => _resolve(row?.value));
    } on MissingPluginException {
      return Stream.value(_resolve(null));
    }
  }

  @override
  Future<void> saveBaseUrl(String url) async {
    final normalized = normalizeAiServerUrl(url);
    if (normalized.isEmpty) {
      await (database.delete(
        database.appPreferences,
      )..where((t) => t.key.equals(preferenceKey))).go();
      return;
    }
    await database
        .into(database.appPreferences)
        .insertOnConflictUpdate(
          AppPreferencesCompanion.insert(
            key: preferenceKey,
            value: normalized,
            updatedAt: clock.now(),
          ),
        );
  }
}

class InMemoryAiServerRepository implements AiServerRepository {
  InMemoryAiServerRepository([String? initial])
    : _url = normalizeAiServerUrl(
        initial ?? AiServerRepository.compileTimeDefaultUrl,
      );

  String _url;
  final _controller = StreamController<String>.broadcast();

  String get current => _url;

  @override
  Future<String> readBaseUrl() async => _url;

  @override
  Stream<String> watchBaseUrl() {
    return Stream.multi((controller) {
      controller.add(_url);
      final sub = _controller.stream.listen(controller.add);
      controller.onCancel = sub.cancel;
    });
  }

  @override
  Future<void> saveBaseUrl(String url) async {
    final normalized = normalizeAiServerUrl(url);
    _url = normalized.isNotEmpty
        ? normalized
        : normalizeAiServerUrl(AiServerRepository.compileTimeDefaultUrl);
    if (!_controller.isClosed) {
      _controller.add(_url);
    }
  }

  void dispose() {
    _controller.close();
  }
}

final aiServerRepositoryProvider = Provider<AiServerRepository>((ref) {
  final db = ref.watch(appDatabaseProvider);
  return DriftAiServerRepository(db);
});

final aiServerUrlProvider = StreamProvider<String>((ref) {
  final repo = ref.watch(aiServerRepositoryProvider);
  return repo.watchBaseUrl();
});
