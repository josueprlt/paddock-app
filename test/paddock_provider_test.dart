import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paddock/core/database/database_helper.dart';
import 'package:paddock/features/paddock/domain/car_card_model.dart';
import 'package:paddock/features/paddock/providers/paddock_provider.dart';
import 'package:paddock/features/scanner/domain/car_analysis_result.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

CarAnalysisResult _analysis({
  String brand = 'Ferrari',
  String model = 'F40',
  CarRarity rarity = CarRarity.legendary,
  List<String> tags = const ['Italienne', 'Supercar'],
}) =>
    CarAnalysisResult(
      isValidSpot: true,
      isPhotoOfScreen: false,
      isToyOrMiniature: false,
      brand: brand,
      model: model,
      rarity: rarity,
      tags: tags,
    );

class _FailOnceFactory implements DatabaseFactory {
  bool shouldFail = true;

  @override
  Future<Database> openDatabase(String path, {OpenDatabaseOptions? options}) {
    if (shouldFail) {
      shouldFail = false;
      return Future.error(StateError('Simulated database opening failure.'));
    }
    return databaseFactoryFfi.openDatabase(path, options: options);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  sqfliteFfiInit();
  late DatabaseHelper database;
  late ProviderContainer container;
  final now = DateTime.utc(2026, 11, 22, 12);

  setUp(() {
    database = DatabaseHelper.forTesting(
      databaseFactory: databaseFactoryFfi,
      databasePath: inMemoryDatabasePath,
      clock: () => now,
    );
    container = ProviderContainer(overrides: [
      databaseHelperProvider.overrideWithValue(database),
    ]);
  });

  tearDown(() async {
    container.dispose();
    await database.close();
  });

  test('a saved encounter updates all dependent views from one snapshot',
      () async {
    expect((await container.read(paddockProvider.future)).cars, isEmpty);
    final notifier = container.read(paddockProvider.notifier);
    final result = await notifier.recordSpot(
      analysis: _analysis(),
      imagePath: '/app/photos/f40.jpg',
      latitude: 43.7384,
      longitude: 7.4246,
    );
    expect(container.read(carByIdProvider(result.car.id)).requireValue!.model,
        'F40');
    expect(container.read(spotsProvider).requireValue, hasLength(1));
    expect(container.read(carSpotsProvider(result.car.id)).requireValue,
        hasLength(1));
    expect(container.read(userStatsProvider).requireValue.totalXp, 1000);
    expect(container.read(userStatsProvider).requireValue.level, 3);
    expect(
        container.read(rarityCountsProvider).requireValue[CarRarity.legendary],
        1);
    expect(container.read(topBrandProvider).requireValue, 'Ferrari');
    expect(
        container
            .read(badgesProvider)
            .requireValue
            .singleWhere((badge) => badge.id == 'legend_hunter')
            .isUnlocked,
        isTrue);
    expect(result.newlyUnlockedBadges.map((badge) => badge.id),
        contains('legend_hunter'));

    final duplicate = await notifier.recordSpot(
      analysis: _analysis(),
      imagePath: '/app/photos/f40-new.jpg',
      latitude: 43.7384,
      longitude: 7.4246,
      spottedAt: now.add(const Duration(minutes: 1)),
    );
    expect(duplicate.cooldownApplied, isTrue);
    expect(duplicate.newlyUnlockedBadges, isEmpty);
    expect(container.read(userStatsProvider).requireValue.totalXp, 1000);
    expect(
        container.read(carByIdProvider(result.car.id)).requireValue!.timesSeen,
        2);
    expect(
        container.read(carSpotsProvider(result.car.id)).requireValue.first.id,
        duplicate.spot.id);
  });

  test('search and rarity filters compose without changing stored collection',
      () async {
    final notifier = container.read(paddockProvider.notifier);
    await notifier.recordSpot(
      analysis: _analysis(),
      imagePath: '/app/photos/f40.jpg',
      latitude: 0,
      longitude: 0,
    );
    await notifier.recordSpot(
      analysis: _analysis(
          brand: 'Nissan',
          model: 'Skyline',
          rarity: CarRarity.epic,
          tags: ['JDM']),
      imagePath: '/app/photos/skyline.jpg',
      latitude: 0,
      longitude: 1,
    );
    container.read(paddockSearchProvider.notifier).state = '  JdM  ';
    expect(container.read(filteredCarsProvider).requireValue.single.model,
        'Skyline');
    container.read(paddockRarityFilterProvider.notifier).state =
        CarRarity.legendary;
    expect(container.read(filteredCarsProvider).requireValue, isEmpty);
    container.read(paddockSearchProvider.notifier).state = 'FERRARI F40';
    expect(
        container.read(filteredCarsProvider).requireValue.single.model, 'F40');
    await notifier.refresh();
    expect(
        container.read(filteredCarsProvider).requireValue.single.model, 'F40');
    expect(container.read(paddockProvider).requireValue.totalCars, 2);
  });

  test('refresh and concurrent writes cannot publish an older collection',
      () async {
    final notifier = container.read(paddockProvider.notifier);
    await Future.wait([
      notifier.recordSpot(
        analysis: _analysis(),
        imagePath: '/app/photos/1.jpg',
        latitude: 0,
        longitude: 0,
      ),
      notifier.refresh(),
      notifier.recordSpot(
        analysis: _analysis(),
        imagePath: '/app/photos/2.jpg',
        latitude: 0,
        longitude: 0,
      ),
      notifier.recordSpot(
        analysis: _analysis(model: 'F50'),
        imagePath: '/app/photos/3.jpg',
        latitude: 0,
        longitude: 0,
      ),
    ]);
    final snapshot = container.read(paddockProvider).requireValue;
    expect(snapshot.totalCars, 2);
    expect(snapshot.totalSpots, 3);
    expect(snapshot.userStats.totalXp, 2000);
    expect(snapshot.cars.singleWhere((car) => car.model == 'F40').timesSeen, 2);
  });

  test('failed mutation preserves data and does not poison the next write',
      () async {
    final notifier = container.read(paddockProvider.notifier);
    final first = await notifier.recordSpot(
      analysis: _analysis(),
      imagePath: '/app/photos/f40.jpg',
      latitude: 0,
      longitude: 0,
    );
    await expectLater(
      notifier.replaceCarPhoto(
          carId: 'missing', imagePath: '/app/photos/replacement.jpg'),
      throwsStateError,
    );
    final failed = container.read(paddockProvider);
    expect(failed.hasError, isTrue);
    expect(failed.requireValue.cars.single.id, first.car.id);
    expect(container.read(filteredCarsProvider).hasError, isTrue);
    expect(container.read(filteredCarsProvider).requireValue.single.id,
        first.car.id);
    expect(container.read(carByIdProvider(first.car.id)).requireValue!.model,
        'F40');
    expect(container.read(spotsProvider).requireValue, hasLength(1));
    expect(container.read(userStatsProvider).requireValue.totalXp, 1000);
    expect(container.read(badgesProvider).requireValue, hasLength(6));
    await notifier.replaceCarPhoto(
        carId: first.car.id, imagePath: '/app/photos/replacement.jpg');
    expect(container.read(paddockProvider).hasError, isFalse);
    expect(
        container.read(carByIdProvider(first.car.id)).requireValue!.imagePath,
        '/app/photos/replacement.jpg');
    expect(container.read(spotsProvider).requireValue, hasLength(1));
    expect(container.read(userStatsProvider).requireValue.totalXp, 1000);
  });

  test(
      'deleting a card refreshes details, map and badges while keeping lifetime XP',
      () async {
    final notifier = container.read(paddockProvider.notifier);
    final result = await notifier.recordSpot(
      analysis: _analysis(),
      imagePath: '/app/photos/f40.jpg',
      latitude: 0,
      longitude: 0,
    );
    await notifier.deleteCar(result.car.id);
    expect(container.read(carByIdProvider(result.car.id)).requireValue, isNull);
    expect(container.read(spotsProvider).requireValue, isEmpty);
    expect(container.read(filteredCarsProvider).requireValue, isEmpty);
    expect(container.read(topBrandProvider).requireValue, isNull);
    expect(container.read(userStatsProvider).requireValue.totalXp, 1000);
    expect(
        container
            .read(badgesProvider)
            .requireValue
            .every((badge) => !badge.isUnlocked),
        isTrue);
  });

  test('initial loading error can be recovered by explicit refresh', () async {
    container.dispose();
    await database.close();
    database = DatabaseHelper.forTesting(
      databaseFactory: _FailOnceFactory(),
      databasePath: inMemoryDatabasePath,
    );
    container = ProviderContainer(overrides: [
      databaseHelperProvider.overrideWithValue(database),
    ]);
    await expectLater(container.read(paddockProvider.future), throwsStateError);
    expect(container.read(paddockProvider).hasError, isTrue);
    await container.read(paddockProvider.notifier).refresh();
    expect(container.read(paddockProvider).hasError, isFalse);
    expect(container.read(paddockProvider).requireValue.cars, isEmpty);
  });
}
