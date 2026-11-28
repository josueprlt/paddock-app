import 'dart:async';
import 'package:geolocator/geolocator.dart';
import '../../../core/utils/distance_utils.dart';
import '../domain/scan_failure.dart';

class SpotLocation {
  const SpotLocation(this.latitude, this.longitude);
  final double latitude;
  final double longitude;
}

abstract interface class SpotLocationService {
  Future<SpotLocation> currentLocation();
}

class DeviceSpotLocationService implements SpotLocationService {
  @override
  Future<SpotLocation> currentLocation() async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      throw const ScanFailure(ScanFailureKind.locationDisabled,
          'Activez la localisation pour situer cette rencontre.');
    }
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.deniedForever) {
      throw const ScanFailure(ScanFailureKind.permissionForever,
          'Autorisez la localisation dans les réglages de Paddock.');
    }
    if (permission != LocationPermission.always &&
        permission != LocationPermission.whileInUse) {
      throw const ScanFailure(ScanFailureKind.permission,
          'La localisation est nécessaire pour enregistrer ce spot.');
    }
    try {
      final position = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.high,
        timeLimit: Duration(seconds: 20),
      ));
      DistanceUtils.validateCoordinates(position.latitude, position.longitude);
      if (!position.accuracy.isFinite ||
          position.accuracy < 0 ||
          position.accuracy > 50 ||
          DateTime.now().difference(position.timestamp).abs() >
              const Duration(minutes: 2)) {
        throw const ScanFailure(ScanFailureKind.locationAccuracy,
            'La position est encore imprécise. Activez la position précise ou rejoignez un endroit dégagé.');
      }
      return SpotLocation(position.latitude, position.longitude);
    } on TimeoutException {
      throw const ScanFailure(ScanFailureKind.locationAccuracy,
          'La position est introuvable pour le moment. Réessayez à l’extérieur.');
    } on LocationServiceDisabledException {
      throw const ScanFailure(ScanFailureKind.locationDisabled,
          'La localisation a été désactivée. Réactivez-la pour continuer.');
    } on PermissionDeniedException {
      throw const ScanFailure(ScanFailureKind.permission,
          'Autorisez la localisation pour enregistrer ce spot.');
    }
  }
}
