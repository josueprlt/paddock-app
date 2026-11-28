import '../../profile/domain/badge_model.dart';
import '../../profile/domain/user_stats_model.dart';
import 'car_card_model.dart';
import 'spot_model.dart';

class PaddockSnapshot {
  PaddockSnapshot({
    required List<CarCardModel> cars,
    required List<SpotModel> spots,
    required this.userStats,
  })  : cars = List.unmodifiable(cars),
        spots = List.unmodifiable(spots);

  final List<CarCardModel> cars;
  final List<SpotModel> spots;
  final UserStatsModel userStats;

  int get totalCars => cars.length;
  int get totalSpots => spots.length;

  Map<CarRarity, int> get rarityCounts => Map.unmodifiable({
        for (final rarity in CarRarity.values)
          rarity: cars.where((car) => car.rarity == rarity).length,
      });

  String? get topBrand {
    if (cars.isEmpty) return null;
    final counts = <String, Set<String>>{};
    final displayNames = <String, String>{};
    for (final car in cars) {
      final brand = normalizeCarIdentity(car.brand);
      counts.putIfAbsent(brand, () => {}).add(normalizeCarIdentity(car.model));
      final previous = displayNames[brand];
      if (previous == null || car.brand.compareTo(previous) < 0) {
        displayNames[brand] = car.brand;
      }
    }
    final sorted = counts.keys.toList()
      ..sort((a, b) {
        final byCount = counts[b]!.length.compareTo(counts[a]!.length);
        return byCount != 0 ? byCount : a.compareTo(b);
      });
    return displayNames[sorted.first];
  }

  List<BadgeModel> get badges => BadgeModel.evaluate(cars: cars, spots: spots);
}
