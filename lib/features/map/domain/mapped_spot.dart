import '../../paddock/domain/car_card_model.dart';
import '../../paddock/domain/spot_model.dart';
import '../../paddock/domain/paddock_snapshot.dart';

class MappedSpot {
  const MappedSpot(this.spot, this.car);
  final SpotModel spot;
  final CarCardModel car;
}

List<MappedSpot> mappedSpots(PaddockSnapshot snapshot) {
  final cars = {for (final car in snapshot.cars) car.id: car};
  return [
    for (final spot in snapshot.spots)
      if (cars.containsKey(spot.carId)) MappedSpot(spot, cars[spot.carId]!)
  ]..sort((a, b) {
      final order = b.spot.spottedAt.compareTo(a.spot.spottedAt);
      return order != 0 ? order : a.spot.id.compareTo(b.spot.id);
    });
}

/// Keep every encounter accessible when several cars share exactly one point.
List<List<MappedSpot>> groupMapSpots(List<MappedSpot> spots) {
  final groups = <(double, double), List<MappedSpot>>{};
  for (final entry in spots) {
    groups.putIfAbsent(
        (entry.spot.latitude, entry.spot.longitude), () => []).add(entry);
  }
  return groups.values.toList();
}
