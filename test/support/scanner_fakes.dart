import 'dart:async';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:paddock/features/paddock/domain/car_card_model.dart';
import 'package:paddock/features/paddock/domain/paddock_snapshot.dart';
import 'package:paddock/features/paddock/domain/spot_model.dart';
import 'package:paddock/features/paddock/domain/spot_save_result.dart';
import 'package:paddock/features/profile/domain/user_stats_model.dart';
import 'package:paddock/features/scanner/data/gemini_car_service.dart';
import 'package:paddock/features/scanner/data/photo_store.dart';
import 'package:paddock/features/scanner/data/scanner_camera.dart';
import 'package:paddock/features/scanner/data/scanner_workflow.dart';
import 'package:paddock/features/scanner/data/spot_location_service.dart';
import 'package:paddock/features/scanner/domain/car_analysis_result.dart';

final scanTime = DateTime.utc(2026, 11, 22, 12);
final jpegBytes = Uint8List.fromList([0xff, 0xd8, 0xff, 0xd9]);
CarAnalysisResult acceptedAnalysis() => CarAnalysisResult(
      isValidSpot: true,
      isPhotoOfScreen: false,
      isToyOrMiniature: false,
      brand: 'Ferrari',
      model: 'F40',
      generation: '1987 – 1992',
      estimatedHp: 478,
      bodyType: 'Coupé',
      color: 'Rosso Corsa',
      anecdote: 'Une supercar iconique.',
      rarity: CarRarity.legendary,
      tags: ['Italienne', 'Supercar'],
    );
CarAnalysisResult rejectedAnalysis() => CarAnalysisResult(
      isValidSpot: false,
      isPhotoOfScreen: true,
      isToyOrMiniature: false,
      rarity: CarRarity.common,
      tags: [],
      rejectionReason: 'Cette voiture préfère les pixels au bitume !',
    );

class FakeAnalyzer implements CarAnalyzer {
  @override
  bool isConfigured = true;
  CarAnalysisResult result = acceptedAnalysis();
  Future<CarAnalysisResult> Function()? respond;
  int calls = 0;
  @override
  Future<CarAnalysisResult> analyze(Uint8List jpeg) async {
    calls++;
    return respond == null ? result : await respond!();
  }
}

class FakePhotos implements PhotoStore {
  int prepared = 0;
  final deleted = <String>[];
  final discarded = <String>[];
  @override
  Future<PreparedPhoto> prepare(String path) async =>
      PreparedPhoto('/app/photos/new-${++prepared}.jpg', jpegBytes);
  @override
  Future<void> deleteOwned(String path) async {
    deleted.add(path);
  }

  @override
  Future<void> discardCapture(String path) async {
    discarded.add(path);
  }
}

class FakeLocation implements SpotLocationService {
  Object? error;
  Completer<SpotLocation>? response;
  int calls = 0;
  @override
  Future<SpotLocation> currentLocation() async {
    calls++;
    if (error != null) throw error!;
    if (response != null) return response!.future;
    return const SpotLocation(43.7384, 7.4246);
  }
}

class FakeCamera implements ScannerCamera {
  bool disposed = false, initialized = false, flash = false;
  int captures = 0;
  Completer<void>? initialization;
  Object? error;
  @override
  Future<void> initialize() async {
    if (initialization != null) await initialization!.future;
    if (error != null) throw error!;
    initialized = true;
  }

  @override
  Widget preview() => const ColoredBox(
      key: ValueKey('fake-camera-preview'), color: Color(0xff28374a));
  @override
  Future<String> capture() async {
    if (disposed) throw StateError('Camera disposed');
    captures++;
    return '/cache/live.jpg';
  }

  @override
  Future<void> setFlash(bool enabled) async {
    flash = enabled;
  }

  @override
  Future<void> dispose() async {
    disposed = true;
  }
}

ScanOutcome fixtureOutcome({bool duplicate = false}) {
  final analysis = acceptedAnalysis();
  final old = CarCardModel(
      id: 'car',
      brand: 'Ferrari',
      model: 'F40',
      generation: analysis.generation,
      estimatedHp: 478,
      rarity: CarRarity.legendary,
      tags: analysis.tags,
      imagePath: '/app/photos/old.jpg',
      firstSeenAt: scanTime,
      lastSeenAt: scanTime);
  final car = duplicate
      ? old.copyWith(timesSeen: 2)
      : old.copyWith(imagePath: '/app/photos/new-1.jpg');
  final spot = SpotModel(
      id: 'spot',
      carId: car.id,
      latitude: 43.7384,
      longitude: 7.4246,
      spottedAt: scanTime);
  final snapshot = PaddockSnapshot(
      cars: [car], spots: [spot], userStats: UserStatsModel(totalXp: 1000));
  return ScanOutcome(
      analysis: analysis,
      candidatePhotoPath: '/app/photos/new-1.jpg',
      saved: SpotSaveResult(
        car: car,
        previousCar: duplicate ? old : null,
        spot: spot,
        xpAwarded: duplicate ? 0 : 1000,
        cooldownApplied: duplicate,
        snapshot: snapshot,
        newlyUnlockedBadges: duplicate
            ? []
            : snapshot.badges.where((b) => b.isUnlocked).toList(),
      ));
}

class MemoryScanHarness {
  final analyzer = FakeAnalyzer();
  final photos = FakePhotos();
  final location = FakeLocation();
  int saves = 0, replacements = 0;
  Object? replacementError;
  PaddockSnapshot snapshot = fixtureOutcome().saved!.snapshot;
  late final workflow = ScannerWorkflow(
    analyzer: analyzer,
    photos: photos,
    location: location,
    clock: () => scanTime,
    save: (analysis, path, location, time) async {
      saves++;
      return fixtureOutcome().saved!;
    },
    replacePhoto: (id, path) async {
      if (replacementError != null) throw replacementError!;
      replacements++;
      snapshot = PaddockSnapshot(
          cars: [snapshot.cars.single.copyWith(imagePath: path)],
          spots: snapshot.spots,
          userStats: snapshot.userStats);
    },
    readCollection: () async => snapshot,
  );
}
