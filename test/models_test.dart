import 'package:flutter_test/flutter_test.dart';
import 'package:paddock/features/paddock/domain/car_card_model.dart';
import 'package:paddock/features/paddock/domain/paddock_snapshot.dart';
import 'package:paddock/features/paddock/domain/spot_model.dart';
import 'package:paddock/features/profile/domain/badge_model.dart';
import 'package:paddock/features/profile/domain/user_stats_model.dart';
import 'package:paddock/features/scanner/domain/car_analysis_result.dart';

final _now = DateTime.utc(2026, 11, 22, 10);

CarCardModel _car({
  String id = 'car-1',
  String brand = 'Ferrari',
  String model = 'F40',
  CarRarity rarity = CarRarity.legendary,
  List<String> tags = const ['Italienne', 'Supercar'],
  int timesSeen = 1,
}) =>
    CarCardModel(
      id: id,
      brand: brand,
      model: model,
      rarity: rarity,
      tags: tags,
      generation: '1987 – 1992',
      estimatedHp: 478,
      bodyType: 'Coupé Berlinette',
      color: 'Rosso Corsa',
      anecdote: 'Dernier modèle validé par Enzo Ferrari.',
      imagePath: '/private/app/photos/f40.jpg',
      timesSeen: timesSeen,
      firstSeenAt: _now,
      lastSeenAt: _now,
    );

SpotModel _spot(int index, {double? latitude, DateTime? when}) => SpotModel(
      id: 'spot-$index',
      carId: 'car-1',
      latitude: latitude ?? index * 0.001,
      longitude: 0,
      spottedAt: when ?? _now.add(Duration(minutes: index)),
    );

Map<String, dynamic> _analysisJson() => {
      'is_valid_spot': true,
      'is_photo_of_screen': false,
      'is_toy_or_miniature': false,
      'rejection_reason': null,
      'brand': 'Ferrari',
      'model': 'F40',
      'generation': '1987 – 1992',
      'estimated_hp': 478,
      'body_type': 'Coupé Berlinette',
      'color': 'Rosso Corsa',
      'rarity': 'legendary',
      'tags': ['Italienne', 'Supercar'],
      'anecdote': 'Dernier modèle validé par Enzo Ferrari.',
    };

Map<String, BadgeModel> _badges({
  List<CarCardModel> cars = const [],
  List<SpotModel> spots = const [],
}) =>
    {
      for (final badge in BadgeModel.evaluate(cars: cars, spots: spots))
        badge.id: badge,
    };

void main() {
  group('Persisted domain models', () {
    test('car serialization preserves nullable fields, JSON tags and UTC dates',
        () {
      final map = _car().toMap();
      expect(map['rarity'], 'legendary');
      expect(map['tags'], '["Italienne","Supercar"]');
      final restored = CarCardModel.fromMap(map);
      expect(restored.toMap(), map);
      expect(restored.firstSeenAt.isUtc, isTrue);
      expect(restored.tags, ['Italienne', 'Supercar']);

      final unknown = {
        ...map,
        'generation': null,
        'estimated_hp': null,
        'body_type': null,
        'color': null,
        'anecdote': null
      };
      expect(CarCardModel.fromMap(unknown).toMap(), unknown);
      final offsetMap = {
        ...map,
        'first_seen_at': '2026-11-22T11:00:00+01:00',
        'last_seen_at': '2026-11-22T12:00:00+01:00'
      };
      expect(CarCardModel.fromMap(offsetMap).firstSeenAt, _now);
      expect(CarCardModel.fromMap(offsetMap).lastSeenAt,
          _now.add(const Duration(hours: 1)));
    });

    test(
        'collections are defensively copied and duplicate photo update is isolated',
        () {
      final tags = ['JDM'];
      final original = _car(tags: tags);
      tags.add('Électrique');
      expect(original.tags, ['JDM']);
      expect(() => original.tags.add('Nouveau'), throwsUnsupportedError);
      final updated = original.copyWith(
        imagePath: '/private/app/photos/new.jpg',
        timesSeen: 2,
        lastSeenAt: _now.add(const Duration(days: 1)),
      );
      expect(updated.id, original.id);
      expect(updated.firstSeenAt, original.firstSeenAt);
      expect(updated.timesSeen, 2);
      expect(updated.imagePath, endsWith('new.jpg'));
      expect(original.timesSeen, 1);
      expect(original.imagePath, endsWith('f40.jpg'));
    });

    test('corrupt persisted car records fail explicitly', () {
      for (final invalid in [
        {'times_seen': 0},
        {'estimated_hp': -1},
        {'estimated_hp': 478.5},
        {'brand': ' '},
        {'rarity': 'mythic'},
        {'tags': '["JDM", 5]'},
        {'tags': 'not JSON'},
        {'last_seen_at': '2020-01-01T00:00:00Z'},
      ]) {
        expect(() => CarCardModel.fromMap({..._car().toMap(), ...invalid}),
            throwsFormatException,
            reason: '$invalid');
      }
      expect(normalizeCarIdentity('  FERRARI '), 'ferrari');
    });

    test('spot serializes numeric coordinates and rejects invalid positions',
        () {
      final spot = _spot(1);
      expect(SpotModel.fromMap(spot.toMap()).toMap(), spot.toMap());
      final integerCoordinates = {
        ...spot.toMap(),
        'latitude': 0,
        'longitude': 180
      };
      expect(SpotModel.fromMap(integerCoordinates).longitude, 180);
      for (final position in [
        {'latitude': 90.001},
        {'latitude': double.nan},
        {'longitude': double.infinity},
        {'longitude': -180.001},
      ]) {
        expect(() => SpotModel.fromMap({...spot.toMap(), ...position}),
            throwsFormatException);
      }
    });

    test('rarity rewards and XP level boundaries follow the brief', () {
      expect(CarRarity.values.map((rarity) => rarity.xpReward),
          [50, 150, 400, 1000]);
      expect(UserStatsModel().level, 1);
      expect(UserStatsModel(totalXp: 499).level, 1);
      expect(
          UserStatsModel(totalXp: 499).levelProgress, closeTo(0.998, 0.0001));
      final nextLevel = UserStatsModel(totalXp: 500);
      expect(nextLevel.level, 2);
      expect(nextLevel.xpIntoLevel, 0);
      expect(nextLevel.xpForNextLevel, 500);
      expect(UserStatsModel(totalXp: 1000).level, 3);
      expect(UserStatsModel.fromMap({'total_xp': 650}).levelProgress, 0.3);
      expect(() => UserStatsModel(totalXp: -1), throwsArgumentError);
      expect(() => UserStatsModel.fromMap({'total_xp': 50.0}),
          throwsFormatException);
    });
  });

  group('AI contract', () {
    test('valid response round trips and unknown specs can remain null', () {
      final json = _analysisJson();
      final parsed = CarAnalysisResult.fromJson(json);
      expect(parsed.isAccepted, isTrue);
      expect(parsed.toJson(), json);
      expect(() => parsed.tags.add('JDM'), throwsUnsupportedError);
      final unknown = {
        ...json,
        'generation': null,
        'estimated_hp': null,
        'body_type': null,
        'color': null,
        'anecdote': null
      };
      expect(CarAnalysisResult.fromJson(unknown).isAccepted, isTrue);
    });

    test('rejected scenes permit null identity without granting acceptance',
        () {
      final rejected = {
        ..._analysisJson(),
        'is_valid_spot': false,
        'is_toy_or_miniature': true,
        'brand': null,
        'model': null,
        'generation': null,
        'estimated_hp': null,
        'body_type': null,
        'color': null,
        'anecdote': null,
        'rarity': 'common',
        'tags': <String>[],
        'rejection_reason':
            'Belle miniature, mais elle ne roule pas dans la rue !',
      };
      final result = CarAnalysisResult.fromJson(rejected);
      expect(result.isAccepted, isFalse);
      expect(result.brand, isNull);
      expect(result.rejectionReason, isNotEmpty);
      expect(result.toJson(), rejected);
    });

    test('screen and toy flags override contradictory positive validity', () {
      for (final flag in ['is_photo_of_screen', 'is_toy_or_miniature']) {
        final result =
            CarAnalysisResult.fromJson({..._analysisJson(), flag: true});
        expect(result.isValidSpot, isTrue);
        expect(result.isAccepted, isFalse);
      }
    });

    test('malformed flags, identity, rarity, power or tags fail closed', () {
      for (final invalid in [
        {'is_valid_spot': 'true'},
        {'is_photo_of_screen': null},
        {'is_toy_or_miniature': 0},
        {'brand': null},
        {'model': '   '},
        {'rarity': 'Legendary'},
        {'estimated_hp': '478'},
        {'estimated_hp': 478.0},
        {'estimated_hp': -1},
        {'tags': 'JDM'},
        {
          'tags': ['JDM', false]
        },
        {'anecdote': 123},
      ]) {
        expect(
            () => CarAnalysisResult.fromJson({..._analysisJson(), ...invalid}),
            throwsFormatException,
            reason: '$invalid');
      }
      final missing = _analysisJson()..remove('is_photo_of_screen');
      expect(() => CarAnalysisResult.fromJson(missing), throwsFormatException);
      final missingNullable = _analysisJson()..remove('color');
      expect(() => CarAnalysisResult.fromJson(missingNullable),
          throwsFormatException);
    });
  });

  group('Badge progression and snapshot', () {
    test('empty collection starts with all six badges locked', () {
      final badges = _badges();
      expect(badges.length, 6);
      expect(
          badges.values
              .every((badge) => !badge.isUnlocked && badge.progress == 0),
          isTrue);
    });

    test('JDM and electric badges count models, not sightings or repeated tags',
        () {
      final cars = List.generate(
          5,
          (index) => _car(
                id: 'car-$index',
                brand: 'Nissan',
                model: 'Model $index',
                tags: [
                  ' jdm ',
                  'JDM',
                  index.isEven ? 'ÉLECTRIQUE' : 'e\u0301lectrique'
                ],
                timesSeen: 20,
              ));
      var badges = _badges(cars: [cars.first, cars.first]);
      expect(badges['jdm_lover']!.current, 1);
      expect(badges['electric']!.current, 1);
      badges = _badges(cars: [...cars, cars.first]);
      expect(badges['jdm_lover']!.current, 5);
      expect(badges['electric']!.isUnlocked, isTrue);
      expect(badges['collector']!.current, 5);
    });

    test('Italian collection requires distinct Italian brands', () {
      final cars = [
        _car(model: 'F40'),
        _car(id: 'f50', brand: 'ferrari', model: 'F50'),
        _car(
            id: 'tesla', brand: 'Tesla', model: 'Model 3', tags: ['Italienne']),
      ];
      expect(_badges(cars: cars)['italian_stable']!.current, 1);
      cars.addAll([
        _car(id: 'lambo', brand: 'Lamborghini', model: 'Countach'),
        _car(id: 'alfa', brand: ' Alfa Romeo ', model: '33 Stradale'),
      ]);
      expect(_badges(cars: cars)['italian_stable']!.current, 3);
      expect(_badges(cars: cars)['italian_stable']!.isUnlocked, isTrue);
    });

    test('legend and collection unlock at one legendary and ten models', () {
      final cars = List.generate(
          10,
          (index) => _car(
                id: 'car-$index',
                model: 'Model $index',
                rarity: index == 0 ? CarRarity.legendary : CarRarity.common,
              ));
      final badges = _badges(cars: cars);
      expect(badges['legend_hunter']!.isUnlocked, isTrue);
      expect(badges['collector']!.isUnlocked, isTrue);
      expect(badges['collector']!.progress, 1);
      expect(
          _badges(cars: [...cars, _car(model: 'Extra')])['collector']!.progress,
          1);
    });

    test('globe-trotter deduplicates nearby GPS positions across all dates',
        () {
      final first = _spot(0, latitude: 0);
      final same =
          _spot(1, latitude: 0, when: _now.add(const Duration(days: 3)));
      final nearby = _spot(2, latitude: 0.00044);
      final outside = _spot(3, latitude: 0.00046);
      final spots = [outside, same, nearby, first];
      expect(_badges(spots: spots)['globe_trotter']!.current, 2);
      expect(
          _badges(spots: spots.reversed.toList())['globe_trotter']!.current, 2);
      expect(
          _badges(spots: List.generate(10, (i) => _spot(i)))['globe_trotter']!
              .isUnlocked,
          isTrue);
    });

    test('snapshot uses model counts for top brand and remains immutable', () {
      final cars = [
        _car(
            brand: 'Toyota',
            model: 'Supra',
            timesSeen: 1,
            rarity: CarRarity.rare),
        _car(
            id: 'gr',
            brand: 'Toyota',
            model: 'GR Yaris',
            rarity: CarRarity.rare),
        _car(id: 'porsche', brand: 'Porsche', model: '911', timesSeen: 99),
      ];
      final spots = [_spot(1)];
      final snapshot = PaddockSnapshot(
          cars: cars, spots: spots, userStats: UserStatsModel(totalXp: 300));
      cars.clear();
      spots.clear();
      expect(snapshot.totalCars, 3);
      expect(snapshot.totalSpots, 1);
      expect(snapshot.topBrand, 'Toyota');
      expect(snapshot.rarityCounts, {
        CarRarity.common: 0,
        CarRarity.rare: 2,
        CarRarity.epic: 0,
        CarRarity.legendary: 1,
      });
      expect(() => snapshot.cars.clear(), throwsUnsupportedError);
      expect(() => snapshot.spots.clear(), throwsUnsupportedError);
      expect(() => snapshot.rarityCounts.clear(), throwsUnsupportedError);
      expect(() => snapshot.badges.clear(), throwsUnsupportedError);
      final empty =
          PaddockSnapshot(cars: [], spots: [], userStats: UserStatsModel());
      expect(empty.topBrand, isNull);
    });
  });
}
