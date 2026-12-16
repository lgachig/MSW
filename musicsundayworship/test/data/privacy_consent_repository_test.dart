import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:musicsundayworship/data/database.dart';
import 'package:musicsundayworship/data/privacy_consent_repository.dart';

void main() {
  late AppDatabase database;
  late DriftPrivacyConsentRepository repository;

  setUp(() {
    database = AppDatabase(executor: NativeDatabase.memory());
    repository = DriftPrivacyConsentRepository(database);
  });

  tearDown(() => database.close());

  test('defaults to undecided on first launch and persists updates across instances', () async {
    expect(await repository.readStatus(), CloudAiConsentStatus.undecided);

    await repository.saveStatus(CloudAiConsentStatus.deviceOnly);
    expect(await repository.readStatus(), CloudAiConsentStatus.deviceOnly);

    // Simulates reading persisted preference from a new repository instance.
    final reopened = DriftPrivacyConsentRepository(database);
    expect(await reopened.readStatus(), CloudAiConsentStatus.deviceOnly);

    await reopened.saveStatus(CloudAiConsentStatus.accepted);
    expect(await repository.readStatus(), CloudAiConsentStatus.accepted);

    await reopened.saveStatus(CloudAiConsentStatus.undecided);
    expect(await repository.readStatus(), CloudAiConsentStatus.undecided);
  });

  test('watchStatus emits initial and updated consent states', () async {
    final emitted = <CloudAiConsentStatus>[];
    final sub = repository.watchStatus().listen(emitted.add);
    addTearDown(sub.cancel);

    await pumpEventQueue();
    await repository.saveStatus(CloudAiConsentStatus.deviceOnly);
    await pumpEventQueue();
    await repository.saveStatus(CloudAiConsentStatus.accepted);
    await pumpEventQueue();

    expect(emitted, [
      CloudAiConsentStatus.undecided,
      CloudAiConsentStatus.deviceOnly,
      CloudAiConsentStatus.accepted,
    ]);
  });
}
