import 'dart:io';
import 'package:camera/camera.dart';
import '../../paddock/domain/paddock_snapshot.dart';
import '../../paddock/domain/spot_save_result.dart';
import '../domain/car_analysis_result.dart';
import '../domain/scan_failure.dart';
import 'gemini_car_service.dart';
import 'photo_store.dart';
import 'spot_location_service.dart';

class ScanOutcome {
  ScanOutcome({required this.analysis, this.saved, this.candidatePhotoPath})
      : _settled = saved?.isDuplicate != true;
  final CarAnalysisResult analysis;
  final SpotSaveResult? saved;
  final String? candidatePhotoPath;
  bool _settled;
  bool _usesNewPhoto = false;
  Future<void>? _resolution;
  bool get needsPhotoChoice => !_settled;
  bool get usesNewPhoto => _usesNewPhoto;
}

typedef SaveCapture = Future<SpotSaveResult> Function(
    CarAnalysisResult analysis,
    String path,
    SpotLocation location,
    DateTime capturedAt);

class ScannerWorkflow {
  ScannerWorkflow(
      {required this.analyzer,
      required this.photos,
      required this.location,
      required this.save,
      required this.replacePhoto,
      required this.readCollection,
      DateTime Function()? clock})
      : _clock = clock ?? DateTime.now;
  final CarAnalyzer analyzer;
  final PhotoStore photos;
  final SpotLocationService location;
  final SaveCapture save;
  final Future<void> Function(String carId, String imagePath) replacePhoto;
  final Future<PaddockSnapshot> Function() readCollection;
  final DateTime Function() _clock;
  bool _inFlight = false;

  Future<ScanOutcome> scan(
      {required Future<String> Function() capture,
      required ScanCancellation cancellation,
      void Function(ScanStage)? onStage}) async {
    if (_inFlight) {
      throw const ScanFailure(
          ScanFailureKind.camera, 'Une analyse est déjà en cours.');
    }
    if (!analyzer.isConfigured) {
      throw const ScanFailure(ScanFailureKind.configuration,
          'L’identification n’est pas configurée sur cet appareil.');
    }
    _inFlight = true;
    String? rawPath;
    PreparedPhoto? photo;
    bool committed = false;
    try {
      cancellation.check();
      onStage?.call(ScanStage.capturing);
      rawPath = await capture();
      final capturedAt = _clock().toUtc();
      cancellation.check();
      onStage?.call(ScanStage.locating);
      final position = await location.currentLocation();
      cancellation.check();
      onStage?.call(ScanStage.compressing);
      photo = await photos.prepare(rawPath);
      cancellation.check();
      onStage?.call(ScanStage.analyzing);
      final analysis = await analyzer.analyze(photo.bytes);
      cancellation.check();
      if (!analysis.isAccepted) return ScanOutcome(analysis: analysis);
      onStage?.call(ScanStage.saving);
      cancellation.check();
      final result = await save(analysis, photo.path, position, capturedAt);
      committed = true;
      final outcome = ScanOutcome(
          analysis: analysis, saved: result, candidatePhotoPath: photo.path);
      // An atomic save cannot be undone by closing a route. Keep the saved card,
      // but settle the pending duplicate photo if the route has since closed.
      try {
        cancellation.check();
      } on ScanCancelled {
        await settle(outcome);
        rethrow;
      }
      return outcome;
    } on FileSystemException {
      throw const ScanFailure(ScanFailureKind.storage,
          'La photo n’a pas pu être enregistrée. Vérifiez l’espace disponible.');
    } on CameraException {
      throw const ScanFailure(ScanFailureKind.camera,
          'La capture a été interrompue. Reprenez une photo.');
    } finally {
      if (photo != null && !committed) {
        await _cleanup(() => photos.deleteOwned(photo!.path));
      }
      if (rawPath != null) {
        await _cleanup(() => photos.discardCapture(rawPath!));
      }
      _inFlight = false;
    }
  }

  /// Back/close means "keep the previous photo". A failed replacement can be
  /// retried; double taps share one in-flight decision and never award XP again.
  Future<void> settle(ScanOutcome outcome, {bool useNewPhoto = false}) async {
    if (!outcome.needsPhotoChoice) return;
    final pending = outcome._resolution;
    if (pending != null) return pending;
    final result = outcome.saved!;
    final candidate = outcome.candidatePhotoPath!;
    final operation = () async {
      if (useNewPhoto) await replacePhoto(result.car.id, candidate);
      outcome._usesNewPhoto = useNewPhoto;
      outcome._settled = true;
      final unused = useNewPhoto ? result.previousCar!.imagePath : candidate;
      await _cleanup(() async {
        final snapshot = await readCollection();
        if (!snapshot.cars.any((car) => car.imagePath == unused)) {
          await photos.deleteOwned(unused);
        }
      });
    }();
    outcome._resolution = operation;
    try {
      await operation;
    } finally {
      outcome._resolution = null;
    }
  }

  Future<void> _cleanup(Future<void> Function() operation) async {
    try {
      await operation();
    } catch (_) {
      // Cleanup failures must not turn a committed save into a retryable capture.
    }
  }
}
