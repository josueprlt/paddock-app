import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:paddock/core/utils/distance_utils.dart';

void main() {
  test('distance is zero at the same place and symmetric across the date line',
      () {
    expect(
      DistanceUtils.distanceInMeters(
        latitude1: 43.7384,
        longitude1: 7.4246,
        latitude2: 43.7384,
        longitude2: 7.4246,
      ),
      0,
    );
    final distance = DistanceUtils.distanceInMeters(
      latitude1: 0,
      longitude1: 179.999,
      latitude2: 0,
      longitude2: -179.999,
    );
    expect(distance, closeTo(222.39, 0.1));
    expect(
      DistanceUtils.distanceInMeters(
        latitude1: 0,
        longitude1: -179.999,
        latitude2: 0,
        longitude2: 179.999,
      ),
      closeTo(distance, 0.000001),
    );
  });

  test('50 meter threshold and antipodal points remain numerically stable', () {
    final fiftyMetersInDegrees =
        50 / DistanceUtils.earthRadiusMeters * 180 / math.pi;
    expect(
      DistanceUtils.distanceInMeters(
        latitude1: 0,
        longitude1: 0,
        latitude2: fiftyMetersInDegrees,
        longitude2: 0,
      ),
      closeTo(50, 0.000001),
    );
    expect(
      DistanceUtils.distanceInMeters(
        latitude1: 90,
        longitude1: 0,
        latitude2: -90,
        longitude2: 180,
      ),
      closeTo(math.pi * DistanceUtils.earthRadiusMeters, 0.1),
    );
  });

  test('invalid and non-finite coordinates fail before distance calculation',
      () {
    for (final coordinate in [double.nan, double.infinity, 91.0, -91.0]) {
      expect(
        () => DistanceUtils.validateCoordinates(coordinate, 0),
        throwsArgumentError,
      );
    }
    for (final coordinate in [
      double.nan,
      double.negativeInfinity,
      181.0,
      -181.0
    ]) {
      expect(
        () => DistanceUtils.validateCoordinates(0, coordinate),
        throwsArgumentError,
      );
    }
  });
}
