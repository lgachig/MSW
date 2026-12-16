import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'database.dart';
import 'song_repository.dart';

/// User privacy preference regarding sending cropped song/medley photos to
/// the remote AI digitization backend.
enum CloudAiConsentStatus {
  undecided(
    'undecided',
    'Sin decidir',
    'Se mostrará el aviso de privacidad antes de subir la primera foto.',
  ),
  accepted(
    'accepted',
    'Permitido (IA en la nube)',
    'Las fotos recortadas pueden enviarse al servidor y proveedor de IA al solicitarlo.',
  ),
  deviceOnly(
    'device_only',
    'Solo en el dispositivo',
    'Bloquea cualquier envío de fotos a la nube; solo se usa OCR local en tu dispositivo.',
  );

  const CloudAiConsentStatus(this.storageValue, this.label, this.description);

  final String storageValue;
  final String label;
  final String description;

  bool get allowsCloudUpload => this == CloudAiConsentStatus.accepted;

  static CloudAiConsentStatus fromStorage(String? raw) {
    if (raw == null) return CloudAiConsentStatus.undecided;
    return CloudAiConsentStatus.values.firstWhere(
      (s) => s.storageValue == raw,
      orElse: () => CloudAiConsentStatus.undecided,
    );
  }
}

abstract interface class PrivacyConsentRepository {
  Future<CloudAiConsentStatus> readStatus();
  Stream<CloudAiConsentStatus> watchStatus();
  Future<void> saveStatus(CloudAiConsentStatus status);
}

class DriftPrivacyConsentRepository implements PrivacyConsentRepository {
  DriftPrivacyConsentRepository(this.database);

  static const String preferenceKey = 'cloud_ai_consent';

  final AppDatabase database;

  @override
  Future<CloudAiConsentStatus> readStatus() async {
    final row = await (database.select(
      database.appPreferences,
    )..where((t) => t.key.equals(preferenceKey))).getSingleOrNull();
    return CloudAiConsentStatus.fromStorage(row?.value);
  }

  @override
  Stream<CloudAiConsentStatus> watchStatus() {
    final query = database.select(database.appPreferences)
      ..where((t) => t.key.equals(preferenceKey));
    return query.watchSingleOrNull().map(
      (row) => CloudAiConsentStatus.fromStorage(row?.value),
    );
  }

  @override
  Future<void> saveStatus(CloudAiConsentStatus status) async {
    await database
        .into(database.appPreferences)
        .insertOnConflictUpdate(
          AppPreferencesCompanion.insert(
            key: preferenceKey,
            value: status.storageValue,
            updatedAt: clock.now(),
          ),
        );
  }
}

class InMemoryPrivacyConsentRepository implements PrivacyConsentRepository {
  InMemoryPrivacyConsentRepository([
    CloudAiConsentStatus initial = CloudAiConsentStatus.undecided,
  ]) : _status = initial;

  CloudAiConsentStatus _status;
  final _controller = StreamController<CloudAiConsentStatus>.broadcast();

  CloudAiConsentStatus get current => _status;

  @override
  Future<CloudAiConsentStatus> readStatus() async => _status;

  @override
  Stream<CloudAiConsentStatus> watchStatus() {
    return Stream.multi((controller) {
      controller.add(_status);
      final sub = _controller.stream.listen(controller.add);
      controller.onCancel = sub.cancel;
    });
  }

  @override
  Future<void> saveStatus(CloudAiConsentStatus status) async {
    _status = status;
    if (!_controller.isClosed) {
      _controller.add(_status);
    }
  }

  void dispose() {
    _controller.close();
  }
}

final privacyConsentRepositoryProvider = Provider<PrivacyConsentRepository>((
  ref,
) {
  final db = ref.watch(appDatabaseProvider);
  return DriftPrivacyConsentRepository(db);
});

final cloudAiConsentProvider = StreamProvider<CloudAiConsentStatus>((ref) {
  final repo = ref.watch(privacyConsentRepositoryProvider);
  return repo.watchStatus();
});
