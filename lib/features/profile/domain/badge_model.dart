import '../../../core/utils/distance_utils.dart';
import '../../paddock/domain/car_card_model.dart';
import '../../paddock/domain/spot_model.dart';

class BadgeModel {
  BadgeModel({
    required this.id,
    required this.name,
    required this.description,
    required this.current,
    required this.target,
  }) {
    if (current < 0 || target < 1) {
      throw ArgumentError(
          'Une progression positive et un objectif non nul sont requis.');
    }
  }

  final String id;
  final String name;
  final String description;
  final int current;
  final int target;

  bool get isUnlocked => current >= target;
  double get progress => (current / target).clamp(0.0, 1.0);

  static List<BadgeModel> evaluate({
    required List<CarCardModel> cars,
    required List<SpotModel> spots,
  }) {
    final distinctCars = <(String, String), CarCardModel>{};
    for (final car in cars) {
      distinctCars.putIfAbsent(
        (normalizeCarIdentity(car.brand), normalizeCarIdentity(car.model)),
        () => car,
      );
    }
    final collection = distinctCars.values;
    int tagged(String tag) => collection
        .where((car) => car.tags.any((value) => _normalizeTag(value) == tag))
        .length;
    final italianBrands = collection
        .map((car) => normalizeCarIdentity(car.brand))
        .where(_italianBrands.contains)
        .toSet();

    return List.unmodifiable([
      BadgeModel(
        id: 'jdm_lover',
        name: 'JDM Lover',
        description: 'Collectionner 5 modèles portant le tag JDM.',
        current: tagged('jdm'),
        target: 5,
      ),
      BadgeModel(
        id: 'italian_stable',
        name: 'Écurie Italienne',
        description: 'Collectionner des voitures de 3 marques italiennes.',
        current: italianBrands.length,
        target: 3,
      ),
      BadgeModel(
        id: 'electric',
        name: 'Électrique',
        description: 'Collectionner 5 modèles portant le tag Électrique.',
        current: tagged('electrique'),
        target: 5,
      ),
      BadgeModel(
        id: 'legend_hunter',
        name: 'Chasseur de Légendes',
        description: 'Capturer une voiture légendaire.',
        current:
            collection.where((car) => car.rarity == CarRarity.legendary).length,
        target: 1,
      ),
      BadgeModel(
        id: 'collector',
        name: 'Collectionneur',
        description: 'Réunir 10 modèles dans le Paddock.',
        current: collection.length,
        target: 10,
      ),
      BadgeModel(
        id: 'globe_trotter',
        name: 'Globe-trotter',
        description: 'Enregistrer des rencontres dans 10 lieux distincts.',
        current: _distinctLocations(spots),
        target: 10,
      ),
    ]);
  }

  static const _italianBrands = {
    'abarth',
    'alfa romeo',
    'autobianchi',
    'dallara',
    'de tomaso',
    'ferrari',
    'fiat',
    'iso',
    'italdesign',
    'lamborghini',
    'lancia',
    'maserati',
    'mazzanti',
    'pagani',
    'pininfarina',
  };

  static String _normalizeTag(String value) {
    return value
        .trim()
        .toLowerCase()
        .replaceAll(RegExp('[éèêë]'), 'e')
        .replaceAll(RegExp('[àâä]'), 'a')
        .replaceAll(RegExp('[îï]'), 'i')
        .replaceAll(RegExp('[ôö]'), 'o')
        .replaceAll(RegExp('[ùûü]'), 'u')
        .replaceAll('ç', 'c')
        .replaceAll(RegExp(r'[\u0300-\u036f]'), '');
  }

  static int _distinctLocations(List<SpotModel> spots) {
    final chronological = [...spots]..sort((a, b) {
        final byDate = a.spottedAt.compareTo(b.spottedAt);
        return byDate != 0 ? byDate : a.id.compareTo(b.id);
      });
    final locations = <SpotModel>[];
    for (final spot in chronological) {
      final alreadyVisited = locations.any((location) =>
          DistanceUtils.distanceInMeters(
            latitude1: location.latitude,
            longitude1: location.longitude,
            latitude2: spot.latitude,
            longitude2: spot.longitude,
          ) <=
          DistanceUtils.cooldownRadiusMeters);
      if (!alreadyVisited) locations.add(spot);
    }
    return locations.length;
  }
}
