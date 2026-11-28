import 'dart:math' as math;

abstract final class DistanceUtils {
  static const earthRadiusMeters = 6371000.0;
  static const cooldownRadiusMeters = 50.0;
  static const cooldownDuration = Duration(hours: 24);

  static void validateCoordinates(double latitude, double longitude) {
    if (!latitude.isFinite || latitude < -90 || latitude > 90) {
      throw ArgumentError.value(latitude, 'latitude', 'Expected -90 to 90.');
    }
    if (!longitude.isFinite || longitude < -180 || longitude > 180) {
      throw ArgumentError.value(
          longitude, 'longitude', 'Expected -180 to 180.');
    }
  }

  /// Great-circle distance; handles the antimeridian and antipodal rounding.
  static double distanceInMeters({
    required double latitude1,
    required double longitude1,
    required double latitude2,
    required double longitude2,
  }) {
    validateCoordinates(latitude1, longitude1);
    validateCoordinates(latitude2, longitude2);
    const radiansPerDegree = math.pi / 180;
    final latitudeDelta = (latitude2 - latitude1) * radiansPerDegree;
    final longitudeDelta = (longitude2 - longitude1) * radiansPerDegree;
    final sinLatitude = math.sin(latitudeDelta / 2);
    final sinLongitude = math.sin(longitudeDelta / 2);
    final haversine = sinLatitude * sinLatitude +
        math.cos(latitude1 * radiansPerDegree) *
            math.cos(latitude2 * radiansPerDegree) *
            sinLongitude *
            sinLongitude;
    final bounded = haversine.clamp(0.0, 1.0);
    return 2 *
        earthRadiusMeters *
        math.atan2(math.sqrt(bounded), math.sqrt(1 - bounded));
  }
}
