import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paddock/core/database/database_helper.dart';
import 'package:paddock/features/paddock/providers/paddock_provider.dart';
import 'package:paddock/features/scanner/data/scanner_workflow.dart';
import 'package:paddock/features/scanner/domain/car_analysis_result.dart';
import 'package:paddock/features/scanner/domain/scan_failure.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'support/scanner_fakes.dart';

void main() {
  sqfliteFfiInit();
  late DatabaseHelper database;
  late ProviderContainer container;
  late FakeAnalyzer analyzer;
  late FakePhotos photos;
  late FakeLocation location;
  late ScannerWorkflow workflow;
  late int captures;
  setUp(() {
    database = DatabaseHelper.forTesting(
        databaseFactory: databaseFactoryFfi,
        databasePath: inMemoryDatabasePath);
    container = ProviderContainer(
        overrides: [databaseHelperProvider.overrideWithValue(database)]);
    analyzer = FakeAnalyzer();
    photos = FakePhotos();
    location = FakeLocation();
    captures = 0;
    final notifier = container.read(paddockProvider.notifier);
    workflow = ScannerWorkflow(
        analyzer: analyzer,
        photos: photos,
        location: location,
        clock: () => scanTime,
        save: (analysis, path, position, time) => notifier.recordSpot(
            analysis: analysis,
            imagePath: path,
            latitude: position.latitude,
            longitude: position.longitude,
            spottedAt: time),
        replacePhoto: (id, path) =>
            notifier.replaceCarPhoto(carId: id, imagePath: path),
        readCollection: database.loadPaddock);
  });
  tearDown(() async {
    container.dispose();
    await database.close();
  });
  Future<ScanOutcome> scan(
          {ScanCancellation? token, void Function(ScanStage)? onStage}) =>
      workflow.scan(
          capture: () async {
            captures++;
            return '/cache/capture-$captures.jpg';
          },
          cancellation: token ?? ScanCancellation(),
          onStage: onStage);

  test('accepted live capture persists once and reports XP/badges', () async {
    final stages = <ScanStage>[];
    final outcome = await scan(onStage: stages.add);
    expect(stages, ScanStage.values);
    expect(outcome.saved!.xpAwarded, 1000);
    expect(outcome.saved!.newlyUnlockedBadges.single.id, 'legend_hunter');
    expect(outcome.needsPhotoChoice, isFalse);
    expect((await database.loadPaddock()).cars.single.imagePath,
        '/app/photos/new-1.jpg');
    expect(photos.deleted, isEmpty);
    expect(photos.discarded, ['/cache/capture-1.jpg']);
  });

  test('rejected scene and failed analysis leave no card, spot or XP',
      () async {
    analyzer.result = rejectedAnalysis();
    final outcome = await scan();
    expect(outcome.saved, isNull);
    expect(photos.deleted, ['/app/photos/new-1.jpg']);
    analyzer.respond =
        () async => throw const ScanFailure(ScanFailureKind.network, 'offline');
    await expectLater(scan(), throwsA(isA<ScanFailure>()));
    final state = await database.loadPaddock();
    expect(state.cars, isEmpty);
    expect(state.spots, isEmpty);
    expect(state.userStats.totalXp, 0);
    expect(photos.deleted, ['/app/photos/new-1.jpg', '/app/photos/new-2.jpg']);
  });

  test('GPS failure discards capture; missing configuration prevents capture',
      () async {
    location.error = const ScanFailure(ScanFailureKind.permission, 'denied');
    await expectLater(scan(), throwsA(isA<ScanFailure>()));
    location.error = null;
    analyzer.isConfigured = false;
    await expectLater(scan(), throwsA(isA<ScanFailure>()));
    expect(captures, 1);
    expect(photos.discarded, ['/cache/capture-1.jpg']);
    expect((await database.loadPaddock()).spots, isEmpty);
    expect(photos.prepared, 0);
    expect(analyzer.calls, 0);
  });

  test('duplicate keeps both photos until choice and applies cooldown',
      () async {
    final first = await scan();
    final duplicate = await scan();
    expect(duplicate.saved!.previousCar!.imagePath, first.saved!.car.imagePath);
    expect(duplicate.needsPhotoChoice, isTrue);
    expect(duplicate.saved!.xpAwarded, 0);
    expect(photos.deleted, isEmpty);
    await workflow.settle(duplicate);
    await workflow.settle(duplicate, useNewPhoto: true);
    final snapshot = await database.loadPaddock();
    expect(snapshot.cars.single.imagePath, '/app/photos/new-1.jpg');
    expect(snapshot.cars.single.timesSeen, 2);
    expect(snapshot.userStats.totalXp, 1000);
    expect(photos.deleted, ['/app/photos/new-2.jpg']);
  });

  test('replacement updates the chosen photo before deleting the old one',
      () async {
    await scan();
    final duplicate = await scan();
    await Future.wait([
      workflow.settle(duplicate, useNewPhoto: true),
      workflow.settle(duplicate, useNewPhoto: true)
    ]);
    final snapshot = await database.loadPaddock();
    expect(snapshot.cars.single.imagePath, '/app/photos/new-2.jpg');
    expect(snapshot.spots, hasLength(2));
    expect(snapshot.userStats.totalXp, 1000);
    expect(photos.deleted, ['/app/photos/new-1.jpg']);
    expect(duplicate.usesNewPhoto, isTrue);
  });

  test('failed replacement preserves both files and permits retry', () async {
    await scan();
    final duplicate = await scan();
    final db = await database.database;
    await db.execute(
        "CREATE TRIGGER fail_photo BEFORE UPDATE OF image_path ON cars BEGIN SELECT RAISE(ABORT, 'test'); END");
    await expectLater(workflow.settle(duplicate, useNewPhoto: true),
        throwsA(isA<DatabaseException>()));
    expect(photos.deleted, isEmpty);
    expect(duplicate.needsPhotoChoice, isTrue);
    await db.execute('DROP TRIGGER fail_photo');
    await workflow.settle(duplicate, useNewPhoto: true);
    expect((await database.loadPaddock()).cars.single.imagePath,
        '/app/photos/new-2.jpg');
  });

  test('cancellation after analysis cleans the photo without saving', () async {
    final token = ScanCancellation();
    analyzer.respond = () async {
      token.cancel();
      return acceptedAnalysis();
    };
    await expectLater(scan(token: token), throwsA(isA<ScanCancelled>()));
    expect((await database.loadPaddock()).spots, isEmpty);
    expect(photos.deleted, ['/app/photos/new-1.jpg']);
  });

  test('two shutter calls cannot launch simultaneous captures or analyses',
      () async {
    final started = Completer<void>();
    final response = Completer<CarAnalysisResult>();
    analyzer.respond = () {
      started.complete();
      return response.future;
    };
    final first = scan();
    await started.future;
    await expectLater(scan(), throwsA(isA<ScanFailure>()));
    response.complete(acceptedAnalysis());
    await first;
    expect(captures, 1);
    expect(analyzer.calls, 1);
    expect((await database.loadPaddock()).spots, hasLength(1));
  });

  test('database failure removes the candidate and a retry adds one encounter',
      () async {
    final db = await database.database;
    await db.execute(
        "CREATE TRIGGER fail_spot BEFORE INSERT ON spots BEGIN SELECT RAISE(ABORT, 'test'); END");
    await expectLater(scan(), throwsA(isA<DatabaseException>()));
    expect(photos.deleted, ['/app/photos/new-1.jpg']);
    expect((await database.loadPaddock()).cars, isEmpty);
    await db.execute('DROP TRIGGER fail_spot');
    await scan();
    expect((await database.loadPaddock()).spots, hasLength(1));
  });
}
