import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paddock/core/database/database_helper.dart';
import 'package:paddock/features/paddock/providers/paddock_provider.dart';
import 'package:paddock/features/paddock/providers/car_actions_provider.dart';
import 'package:paddock/features/scanner/providers/scanner_provider.dart';
import 'package:paddock/features/scanner/domain/car_analysis_result.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'support/scanner_fakes.dart';

class FailingCleanup extends FakePhotos {
  @override
  Future<void> deleteOwned(String path) async => throw StateError('disk');
}

void main() {
  sqfliteFfiInit();
  late DatabaseHelper db;
  late ProviderContainer container;
  late FakePhotos photos;
  setUp(() {
    db = DatabaseHelper.forTesting(
        databaseFactory: databaseFactoryFfi,
        databasePath: inMemoryDatabasePath);
    photos = FakePhotos();
    container = ProviderContainer(overrides: [
      databaseHelperProvider.overrideWithValue(db),
      photoStoreProvider.overrideWithValue(photos)
    ]);
  });
  tearDown(() async {
    container.dispose();
    await db.close();
  });
  Future<String> seed({String model = 'F40'}) async {
    final json = acceptedAnalysis().toJson()..['model'] = model;
    final result = await container.read(paddockProvider.notifier).recordSpot(
        analysis: CarAnalysisResult.fromJson(json),
        imagePath: '/app/photos/shared.jpg',
        latitude: 0,
        longitude: 0);
    return result.car.id;
  }

  test(
      'deleting removes sightings, retains lifetime XP and cleans unreferenced photo',
      () async {
    final id = await seed();
    await container.read(deleteCollectedCarProvider)(id);
    final data = container.read(paddockProvider).requireValue;
    expect(data.cars, isEmpty);
    expect(data.spots, isEmpty);
    expect(data.userStats.totalXp, 1000);
    expect(photos.deleted, ['/app/photos/shared.jpg']);
    expect(data.badges.every((badge) => !badge.isUnlocked), isTrue);
  });
  test('failed database deletion keeps the card and never deletes its photo',
      () async {
    final id = await seed();
    await (await db.database).execute(
        "CREATE TRIGGER reject_delete BEFORE DELETE ON cars BEGIN SELECT RAISE(ABORT, 'blocked'); END");
    await expectLater(
        container.read(deleteCollectedCarProvider)(id), throwsA(anything));
    expect((await db.loadPaddock()).cars, hasLength(1));
    expect(photos.deleted, isEmpty);
  });
  test('shared image remains until its last card is removed', () async {
    final first = await seed();
    final second = await seed(model: 'F50');
    await container.read(deleteCollectedCarProvider)(first);
    expect(photos.deleted, isEmpty);
    await container.read(deleteCollectedCarProvider)(second);
    expect(photos.deleted, hasLength(1));
  });
  test('cleanup failure does not undo or fail a committed deletion', () async {
    final id = await seed();
    container.updateOverrides([
      databaseHelperProvider.overrideWithValue(db),
      photoStoreProvider.overrideWithValue(FailingCleanup())
    ]);
    await container.read(deleteCollectedCarProvider)(id);
    expect((await db.loadPaddock()).cars, isEmpty);
  });
}
