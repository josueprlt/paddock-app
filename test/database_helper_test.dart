import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as path;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:paddock/core/database/database_helper.dart';
import 'package:paddock/core/utils/distance_utils.dart';
import 'package:paddock/features/paddock/domain/car_card_model.dart';
import 'package:paddock/features/paddock/domain/spot_save_result.dart';
import 'package:paddock/features/scanner/domain/car_analysis_result.dart';

final _now = DateTime.utc(2026, 11, 22, 12);

CarAnalysisResult _analysis({
  String brand = 'Ferrari',
  String model = 'F40',
  CarRarity rarity = CarRarity.rare,
  int? hp = 478,
}) =>
    CarAnalysisResult(
      isValidSpot: true,
      isPhotoOfScreen: false,
      isToyOrMiniature: false,
      brand: brand,
      model: model,
      generation: '1987–1992',
      estimatedHp: hp,
      bodyType: 'Coupé',
      color: 'Rouge',
      rarity: rarity,
      tags: ['Italienne', 'Supercar'],
      anecdote: 'Une automobile de collection.',
    );

Future<SpotSaveResult> _record(
  DatabaseHelper helper, {
  CarAnalysisResult? analysis,
  String imagePath = '/local/first.jpg',
  double latitude = 0,
  double longitude = 0,
  bool replaceExistingPhoto = false,
  DateTime? spottedAt,
}) =>
    helper.recordSpot(
      analysis: analysis ?? _analysis(),
      imagePath: imagePath,
      latitude: latitude,
      longitude: longitude,
      replaceExistingPhoto: replaceExistingPhoto,
      spottedAt: spottedAt,
    );

void main() {
  sqfliteFfiInit();
  late Directory temporaryDirectory;
  late String databasePath;
  late DatabaseHelper helper;

  setUp(() async {
    temporaryDirectory =
        await Directory.systemTemp.createTemp('paddock_sqlite_');
    databasePath = path.join(temporaryDirectory.path, 'paddock.db');
    helper = DatabaseHelper.forTesting(
      databaseFactory: databaseFactoryFfi,
      databasePath: databasePath,
      clock: () => _now,
    );
  });

  tearDown(() async {
    await helper.close();
    await temporaryDirectory.delete(recursive: true);
  });

  test('initializes a single stats row and shares concurrent opens', () async {
    final databases =
        await Future.wait(List.generate(4, (_) => helper.database));
    expect(databases.every((db) => identical(db, databases.first)), isTrue);
    final snapshot = await helper.loadPaddock();
    expect(snapshot.cars, isEmpty);
    expect(snapshot.spots, isEmpty);
    expect(snapshot.userStats.totalXp, 0);
    expect(snapshot.userStats.level, 1);
    final db = databases.first;
    expect((await db.rawQuery('PRAGMA foreign_keys')).single.values.single, 1);
    expect(await db.query('user_stats'), [
      {'id': 1, 'total_xp': 0},
    ]);
    await expectLater(
      db.insert('user_stats', {'id': 2, 'total_xp': 0}),
      throwsA(isA<DatabaseException>()),
    );
    expect(() => snapshot.cars.clear(), throwsUnsupportedError);
    expect(() => snapshot.spots.clear(), throwsUnsupportedError);
  });

  test('persists cars, spots and XP across close and reopen', () async {
    final result = await _record(helper);
    expect(result.isDuplicate, isFalse);
    expect(result.previousCar, isNull);
    expect(result.xpAwarded, 150);
    expect(result.cooldownApplied, isFalse);
    expect(result.car.timesSeen, 1);
    expect(result.spot.spottedAt, _now);
    expect(result.car.firstSeenAt, _now);
    expect(result.car.lastSeenAt, _now);
    expect(result.car.id, isNot(result.spot.id));
    expect(result.spot.carId, result.car.id);
    await helper.close();

    // The same helper can reopen; a fresh helper also reads the same disk file.
    expect((await helper.loadPaddock()).cars.single.id, result.car.id);
    await helper.close();
    helper = DatabaseHelper.forTesting(
      databaseFactory: databaseFactoryFfi,
      databasePath: databasePath,
    );
    final restored = await helper.loadPaddock();
    expect(restored.cars.single.toMap(), result.car.toMap());
    expect(restored.spots.single.toMap(), result.spot.toMap());
    expect(restored.userStats.totalXp, 150);
  });

  test('retries opening after the original file error is repaired', () async {
    final blockedPath = path.join(temporaryDirectory.path, 'blocked.db');
    await Directory(blockedPath).create();
    helper = DatabaseHelper.forTesting(
      databaseFactory: databaseFactoryFfi,
      databasePath: blockedPath,
    );
    await expectLater(helper.database, throwsA(isA<DatabaseException>()));
    await Directory(blockedPath).delete();
    expect((await helper.loadPaddock()).userStats.totalXp, 0);
  });

  test('matches trimmed Unicode case and keeps canonical specs and rarity',
      () async {
    final original = await _record(
      helper,
      analysis: _analysis(brand: ' ÉCURIE ', model: ' F40 '),
    );
    final duplicate = await _record(
      helper,
      analysis: _analysis(
          brand: 'écurie', model: 'f40', rarity: CarRarity.legendary, hp: 900),
      imagePath: '/local/second.jpg',
      longitude: 1,
    );
    expect(duplicate.isDuplicate, isTrue);
    expect(duplicate.car.id, original.car.id);
    expect(duplicate.previousCar!.toMap(), original.car.toMap());
    expect(duplicate.car.brand, 'ÉCURIE');
    expect(duplicate.car.model, 'F40');
    expect(duplicate.car.rarity, CarRarity.rare);
    expect(duplicate.car.estimatedHp, 478);
    expect(duplicate.car.imagePath, '/local/first.jpg');
    expect(duplicate.car.timesSeen, 2);
    expect(duplicate.xpAwarded, 150);
    expect(duplicate.snapshot.cars, hasLength(1));
    expect(duplicate.snapshot.spots, hasLength(2));
    expect(duplicate.snapshot.userStats.totalXp, 300);
  });

  test('records duplicate photo choice without deleting either image file',
      () async {
    final originalFile =
        File(path.join(temporaryDirectory.path, 'original.jpg'));
    final newFile = File(path.join(temporaryDirectory.path, 'new.jpg'));
    await originalFile.writeAsBytes([1]);
    await newFile.writeAsBytes([2]);
    final original = await _record(helper, imagePath: originalFile.path);
    final replacement = await _record(
      helper,
      imagePath: newFile.path,
      replaceExistingPhoto: true,
    );
    expect(replacement.previousCar!.imagePath, originalFile.path);
    expect(replacement.car.imagePath, newFile.path);
    expect(replacement.car.id, original.car.id);
    expect(replacement.car.timesSeen, 2);
    expect(replacement.cooldownApplied, isTrue);
    expect(replacement.xpAwarded, 0);
    expect(replacement.snapshot.spots, hasLength(2));
    await helper.deleteCar(original.car.id);
    expect(await originalFile.exists(), isTrue);
    expect(await newFile.exists(), isTrue);
  });

  for (final boundary in [
    (meters: 49.9, cooldown: true),
    (meters: 50.1, cooldown: false),
  ]) {
    test('cooldown radius at ${boundary.meters} meters', () async {
      await _record(helper);
      final longitude =
          boundary.meters / DistanceUtils.earthRadiusMeters * 180 / math.pi;
      final result = await _record(
        helper,
        longitude: longitude,
        spottedAt: _now.add(const Duration(hours: 1)),
      );
      expect(result.cooldownApplied, boundary.cooldown);
      expect(result.xpAwarded, boundary.cooldown ? 0 : 150);
      expect(result.car.timesSeen, 2);
      expect(result.snapshot.spots, hasLength(2));
    });
  }

  for (final boundary in [
    (
      elapsed: const Duration(hours: 24) - const Duration(microseconds: 1),
      cooldown: true
    ),
    (elapsed: const Duration(hours: 24), cooldown: false),
  ]) {
    test('cooldown expires at exactly 24 hours (${boundary.elapsed})',
        () async {
      await _record(helper);
      final result =
          await _record(helper, spottedAt: _now.add(boundary.elapsed));
      expect(result.cooldownApplied, boundary.cooldown);
      expect(result.xpAwarded, boundary.cooldown ? 0 : 150);
    });
  }

  test('a different model can earn XP at the same location and time', () async {
    await _record(helper);
    final otherCar = await _record(helper, analysis: _analysis(model: 'F50'));
    expect(otherCar.cooldownApplied, isFalse);
    expect(otherCar.xpAwarded, 150);
    expect(otherCar.snapshot.cars, hasLength(2));
    expect(otherCar.snapshot.userStats.totalXp, 300);
  });

  test('past imports ignore future sightings and retain min/max dates',
      () async {
    final future = _now.add(const Duration(hours: 25));
    final original = await _record(helper, spottedAt: future);
    final imported = await _record(helper, spottedAt: _now);
    expect(imported.car.id, original.car.id);
    expect(imported.car.firstSeenAt, _now);
    expect(imported.car.lastSeenAt, future);
    expect(imported.cooldownApplied, isFalse);
    expect(imported.xpAwarded, 150);
    expect(
        imported.snapshot.spots.map((spot) => spot.spottedAt), [_now, future]);
  });

  test('orders microsecond sightings and cars chronologically', () async {
    final later = _now.add(const Duration(microseconds: 1));
    final newer = await _record(helper, spottedAt: later);
    final earlier = await _record(helper,
        analysis: _analysis(model: 'F50'), spottedAt: _now);
    final snapshot = await helper.loadPaddock();
    expect(snapshot.cars.map((car) => car.id), [newer.car.id, earlier.car.id]);
    expect(snapshot.spots.map((spot) => spot.spottedAt), [_now, later]);
    final rows = await (await helper.database).query('spots');
    expect(
        rows.map((row) => (row['spotted_at'] as String).length).toSet(), {27});
  });

  test(
      'rejects invalid captures, coordinates and nonlocal paths without writes',
      () async {
    for (final coordinates in [
      (double.nan, 0.0),
      (double.infinity, 0.0),
      (91.0, 0.0),
      (-91.0, 0.0),
      (0.0, double.negativeInfinity),
      (0.0, 181.0),
      (0.0, -181.0),
    ]) {
      await expectLater(
        _record(helper, latitude: coordinates.$1, longitude: coordinates.$2),
        throwsArgumentError,
      );
    }
    for (final imagePath in [
      '',
      ' ',
      'relative.jpg',
      'https://example.com/car.jpg',
      'file:///photo.jpg'
    ]) {
      await expectLater(
          _record(helper, imagePath: imagePath), throwsArgumentError);
    }
    for (final flags in [
      (false, false, false),
      (true, true, false),
      (true, false, true)
    ]) {
      final rejection = CarAnalysisResult(
        isValidSpot: flags.$1,
        isPhotoOfScreen: flags.$2,
        isToyOrMiniature: flags.$3,
        rarity: CarRarity.common,
        tags: [],
      );
      await expectLater(
          _record(helper, analysis: rejection), throwsArgumentError);
    }
    final snapshot = await helper.loadPaddock();
    expect(snapshot.cars, isEmpty);
    expect(snapshot.spots, isEmpty);
    expect(snapshot.userStats.totalXp, 0);
  });

  test('rolls back the new card and spot when the XP write fails', () async {
    final db = await helper.database;
    await db.execute('''
      CREATE TRIGGER fail_xp_update BEFORE UPDATE ON user_stats
      BEGIN SELECT RAISE(ABORT, 'test XP write failure'); END
    ''');
    await expectLater(_record(helper), throwsA(isA<DatabaseException>()));
    final snapshot = await helper.loadPaddock();
    expect(snapshot.cars, isEmpty);
    expect(snapshot.spots, isEmpty);
    expect(snapshot.userStats.totalXp, 0);
    await db.execute('DROP TRIGGER fail_xp_update');
    expect((await _record(helper)).xpAwarded, 150);
  });

  test('rolls back duplicate count and photo when the spot write fails',
      () async {
    final original = await _record(helper);
    final db = await helper.database;
    await db.execute('''
      CREATE TRIGGER fail_spot_insert BEFORE INSERT ON spots
      BEGIN SELECT RAISE(ABORT, 'test spot write failure'); END
    ''');
    await expectLater(
      _record(helper,
          imagePath: '/local/replacement.jpg',
          replaceExistingPhoto: true,
          longitude: 1),
      throwsA(isA<DatabaseException>()),
    );
    final snapshot = await helper.loadPaddock();
    expect(snapshot.cars.single.toMap(), original.car.toMap());
    expect(snapshot.spots.single.toMap(), original.spot.toMap());
    expect(snapshot.userStats.totalXp, 150);
  });

  test('cascade deletion retains lifetime XP and is idempotent', () async {
    final first = await _record(helper);
    await _record(helper, longitude: 1);
    final other = await _record(helper, analysis: _analysis(model: 'F50'));
    final after = await helper.deleteCar(first.car.id);
    expect(after.cars.single.id, other.car.id);
    expect(after.spots.single.carId, other.car.id);
    expect(after.userStats.totalXp, 450);
    final repeated = await helper.deleteCar(first.car.id);
    expect(repeated.cars.single.id, other.car.id);
    expect(repeated.spots, hasLength(1));
    expect(repeated.userStats.totalXp, 450);
  });

  test('photo-only replacement does not alter counts, dates, sightings or XP',
      () async {
    final original = await _record(helper);
    final after = await helper.replaceCarPhoto(
      carId: original.car.id,
      imagePath: '/local/preferred.jpg',
    );
    expect(after.cars.single.toMap(), {
      ...original.car.toMap(),
      'image_path': '/local/preferred.jpg',
    });
    expect(after.spots.single.toMap(), original.spot.toMap());
    expect(after.userStats.totalXp, 150);
    await expectLater(
      helper.replaceCarPhoto(
          carId: 'missing', imagePath: '/local/replacement.jpg'),
      throwsStateError,
    );
    await expectLater(
      helper.replaceCarPhoto(carId: original.car.id, imagePath: 'relative.jpg'),
      throwsArgumentError,
    );
    expect((await helper.loadPaddock()).cars.single.imagePath,
        '/local/preferred.jpg');
  });

  test('returns newly unlocked badges without adding badge bonus XP', () async {
    final first =
        await _record(helper, analysis: _analysis(rarity: CarRarity.legendary));
    expect(
        first.newlyUnlockedBadges.map((badge) => badge.id), ['legend_hunter']);
    expect(first.xpAwarded, 1000);
    expect(first.snapshot.userStats.totalXp, 1000);
    final second = await _record(helper, longitude: 1);
    expect(second.newlyUnlockedBadges, isEmpty);
    expect(second.xpAwarded, 1000);
    expect(second.snapshot.userStats.totalXp, 2000);
  });

  test('serializes concurrent captures of one car without duplicate rows or XP',
      () async {
    final results = await Future.wait(List.generate(
        8,
        (index) => _record(
              helper,
              analysis:
                  _analysis(brand: index.isEven ? 'Ferrari' : ' FERRARI '),
              imagePath: '/local/capture_$index.jpg',
            )));
    final snapshot = await helper.loadPaddock();
    expect(results.where((result) => !result.isDuplicate), hasLength(1));
    expect(results.where((result) => result.cooldownApplied), hasLength(7));
    expect(
        results.fold<int>(0, (total, result) => total + result.xpAwarded), 150);
    expect(snapshot.cars, hasLength(1));
    expect(snapshot.cars.single.timesSeen, 8);
    expect(snapshot.spots, hasLength(8));
    expect(snapshot.spots.map((spot) => spot.id).toSet(), hasLength(8));
    expect(snapshot.userStats.totalXp, 150);
  });
}
