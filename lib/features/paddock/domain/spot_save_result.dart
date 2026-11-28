import '../../profile/domain/badge_model.dart';
import 'car_card_model.dart';
import 'paddock_snapshot.dart';
import 'spot_model.dart';

class SpotSaveResult {
  SpotSaveResult({
    required this.car,
    required this.spot,
    required this.xpAwarded,
    required this.cooldownApplied,
    required this.snapshot,
    this.previousCar,
    List<BadgeModel> newlyUnlockedBadges = const [],
  }) : newlyUnlockedBadges = List.unmodifiable(newlyUnlockedBadges);

  final CarCardModel car;
  final SpotModel spot;
  final CarCardModel? previousCar;
  final int xpAwarded;
  final bool cooldownApplied;
  final PaddockSnapshot snapshot;
  final List<BadgeModel> newlyUnlockedBadges;

  bool get isDuplicate => previousCar != null;
}
