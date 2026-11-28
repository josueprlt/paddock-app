import 'package:path/path.dart' as path;
import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../../features/paddock/domain/car_card_model.dart';
import '../../features/paddock/domain/paddock_snapshot.dart';
import '../../features/paddock/domain/spot_model.dart';
import '../../features/paddock/domain/spot_save_result.dart';
import '../../features/profile/domain/user_stats_model.dart';
import '../../features/scanner/domain/car_analysis_result.dart';
import '../utils/distance_utils.dart';

/// Local source of truth. Every collection change and its XP update is atomic.
///
/// Image files belong to the capture/reveal workflow: changing or deleting a
/// row deliberately leaves the corresponding file untouched.
class DatabaseHelper {
  DatabaseHelper._({
    DatabaseFactory? factory,
    String? databasePath,
    DateTime Function()? clock,
  })  : _factory = factory,
        _databasePath = databasePath,
        _clock = clock ?? DateTime.now;

  factory DatabaseHelper.forTesting({
    required DatabaseFactory databaseFactory,
    required String databasePath,
    DateTime Function()? clock,
  }) =>
      DatabaseHelper._(
        factory: databaseFactory,
        databasePath: databasePath,
        clock: clock,
      );

  static final DatabaseHelper instance = DatabaseHelper._();

  final DatabaseFactory? _factory;
  final String? _databasePath;
  final DateTime Function() _clock;
  final Uuid _uuid = const Uuid();
  Future<Database>? _opening;
  Future<void>? _closing;

  /// Concurrent callers share one open, and a failed open can be retried.
  Future<Database> get database => _getDatabase();

  Future<Database> _getDatabase() {
    final closing = _closing;
    if (closing != null) return closing.then((_) => _getDatabase());
    final opening = _opening;
    if (opening != null) return opening;

    late final Future<Database> pending;
    pending = _open().catchError((Object error, StackTrace stackTrace) {
      if (identical(_opening, pending)) _opening = null;
      Error.throwWithStackTrace(error, stackTrace);
    });
    _opening = pending;
    return pending;
  }

  Future<Database> _open() async {
    final factory = _factory ?? databaseFactory;
    final databasePath = _databasePath ??
        path.join(await factory.getDatabasesPath(), 'paddock.db');
    return factory.openDatabase(
      databasePath,
      options: OpenDatabaseOptions(
        version: 1,
        onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
        onCreate: (db, version) async {
          await db.execute('''
            CREATE TABLE cars (
              id TEXT PRIMARY KEY NOT NULL,
              brand TEXT NOT NULL CHECK(length(trim(brand)) > 0),
              model TEXT NOT NULL CHECK(length(trim(model)) > 0),
              brand_key TEXT NOT NULL,
              model_key TEXT NOT NULL,
              generation TEXT,
              estimated_hp INTEGER CHECK(estimated_hp IS NULL OR estimated_hp >= 0),
              body_type TEXT,
              color TEXT,
              rarity TEXT NOT NULL CHECK(rarity IN ('common', 'rare', 'epic', 'legendary')),
              tags TEXT NOT NULL DEFAULT '[]',
              anecdote TEXT,
              image_path TEXT NOT NULL,
              times_seen INTEGER NOT NULL DEFAULT 1 CHECK(times_seen >= 1),
              first_seen_at TEXT NOT NULL,
              last_seen_at TEXT NOT NULL,
              UNIQUE(brand_key, model_key)
            )
          ''');
          await db.execute('''
            CREATE TABLE spots (
              id TEXT PRIMARY KEY NOT NULL,
              car_id TEXT NOT NULL REFERENCES cars(id) ON DELETE CASCADE,
              latitude REAL NOT NULL CHECK(latitude BETWEEN -90 AND 90),
              longitude REAL NOT NULL CHECK(longitude BETWEEN -180 AND 180),
              spotted_at TEXT NOT NULL
            )
          ''');
          await db.execute('''
            CREATE INDEX spots_car_date ON spots(car_id, spotted_at)
          ''');
          await db.execute('''
            CREATE TABLE user_stats (
              id INTEGER PRIMARY KEY CHECK(id = 1),
              total_xp INTEGER NOT NULL DEFAULT 0 CHECK(total_xp >= 0)
            )
          ''');
          await db.insert('user_stats', {'id': 1, 'total_xp': 0});
        },
      ),
    );
  }

  /// Returns one consistent, immutable view of cars, sightings and lifetime XP.
  Future<PaddockSnapshot> loadPaddock() async {
    final db = await database;
    return db.transaction(_loadSnapshot, exclusive: false);
  }

  Future<PaddockSnapshot> _loadSnapshot(DatabaseExecutor executor) async {
    final carRows = await executor.query('cars');
    final spotRows = await executor.query('spots');
    final statsRows = await executor.query(
      'user_stats',
      where: 'id = ?',
      whereArgs: [1],
    );
    if (statsRows.length != 1) {
      throw StateError('Les statistiques du Paddock sont introuvables.');
    }

    // DateTime ordering also handles imported ISO dates with differing precision.
    final cars = carRows.map(CarCardModel.fromMap).toList()
      ..sort((a, b) {
        final byDate = b.lastSeenAt.compareTo(a.lastSeenAt);
        return byDate != 0 ? byDate : a.id.compareTo(b.id);
      });
    final spots = spotRows.map(SpotModel.fromMap).toList()
      ..sort((a, b) {
        final byDate = a.spottedAt.compareTo(b.spottedAt);
        return byDate != 0 ? byDate : a.id.compareTo(b.id);
      });
    return PaddockSnapshot(
      cars: cars,
      spots: spots,
      userStats: UserStatsModel.fromMap(statsRows.single),
    );
  }

  /// Persists an accepted live capture, including sightings suppressed by the
  /// cooldown. A duplicate retains the original specs and rarity; only its
  /// count, date bounds and (when requested) photo are updated.
  Future<SpotSaveResult> recordSpot({
    required CarAnalysisResult analysis,
    required String imagePath,
    required double latitude,
    required double longitude,
    bool replaceExistingPhoto = false,
    DateTime? spottedAt,
  }) async {
    if (!analysis.isAccepted ||
        analysis.brand == null ||
        analysis.brand!.trim().isEmpty ||
        analysis.model == null ||
        analysis.model!.trim().isEmpty) {
      throw ArgumentError(
          'Seule une voiture identifiée et validée peut être enregistrée.');
    }
    if (analysis.estimatedHp != null && analysis.estimatedHp! < 0) {
      throw ArgumentError.value(analysis.estimatedHp, 'estimatedHp');
    }
    _validateImagePath(imagePath);
    DistanceUtils.validateCoordinates(latitude, longitude);
    final timestamp = (spottedAt ?? _clock()).toUtc();
    final brandKey = normalizeCarIdentity(analysis.brand!);
    final modelKey = normalizeCarIdentity(analysis.model!);
    final db = await database;

    return db.transaction((transaction) async {
      final before = await _loadSnapshot(transaction);
      final matches = await transaction.query(
        'cars',
        where: 'brand_key = ? AND model_key = ?',
        whereArgs: [brandKey, modelKey],
        limit: 1,
      );
      final previousCar =
          matches.isEmpty ? null : CarCardModel.fromMap(matches.single);
      final carId = previousCar?.id ?? _uuid.v4();
      final cooldownStart = timestamp.subtract(DistanceUtils.cooldownDuration);
      final cooldownApplied = previousCar != null &&
          before.spots.any((spot) =>
              spot.carId == carId &&
              spot.spottedAt.isAfter(cooldownStart) &&
              !spot.spottedAt.isAfter(timestamp) &&
              DistanceUtils.distanceInMeters(
                    latitude1: latitude,
                    longitude1: longitude,
                    latitude2: spot.latitude,
                    longitude2: spot.longitude,
                  ) <=
                  DistanceUtils.cooldownRadiusMeters);

      if (previousCar == null) {
        final car = CarCardModel(
          id: carId,
          brand: analysis.brand!,
          model: analysis.model!,
          generation: analysis.generation,
          estimatedHp: analysis.estimatedHp,
          bodyType: analysis.bodyType,
          color: analysis.color,
          rarity: analysis.rarity,
          tags: analysis.tags,
          anecdote: analysis.anecdote,
          imagePath: imagePath,
          firstSeenAt: timestamp,
          lastSeenAt: timestamp,
        );
        await transaction.insert('cars', {
          ...car.toMap(),
          'brand_key': brandKey,
          'model_key': modelKey,
          'first_seen_at': _timestampText(timestamp),
          'last_seen_at': _timestampText(timestamp),
        });
      } else {
        final firstSeen = timestamp.isBefore(previousCar.firstSeenAt)
            ? timestamp
            : previousCar.firstSeenAt;
        final lastSeen = timestamp.isAfter(previousCar.lastSeenAt)
            ? timestamp
            : previousCar.lastSeenAt;
        await transaction.update(
          'cars',
          {
            'times_seen': previousCar.timesSeen + 1,
            'first_seen_at': _timestampText(firstSeen),
            'last_seen_at': _timestampText(lastSeen),
            if (replaceExistingPhoto) 'image_path': imagePath,
          },
          where: 'id = ?',
          whereArgs: [carId],
        );
      }

      final spot = SpotModel(
        id: _uuid.v4(),
        carId: carId,
        latitude: latitude,
        longitude: longitude,
        spottedAt: timestamp,
      );
      await transaction.insert('spots', {
        ...spot.toMap(),
        'spotted_at': _timestampText(timestamp),
      });
      final xpAwarded = cooldownApplied
          ? 0
          : (previousCar?.rarity ?? analysis.rarity).xpReward;
      if (xpAwarded != 0) {
        await transaction.rawUpdate(
          'UPDATE user_stats SET total_xp = total_xp + ? WHERE id = ?',
          [xpAwarded, 1],
        );
      }
      final after = await _loadSnapshot(transaction);
      final unlockedBefore = before.badges
          .where((badge) => badge.isUnlocked)
          .map((badge) => badge.id)
          .toSet();
      return SpotSaveResult(
        car: after.cars.firstWhere((car) => car.id == carId),
        spot: spot,
        previousCar: previousCar,
        xpAwarded: xpAwarded,
        cooldownApplied: cooldownApplied,
        snapshot: after,
        newlyUnlockedBadges: after.badges
            .where((badge) =>
                badge.isUnlocked && !unlockedBefore.contains(badge.id))
            .toList(),
      );
    });
  }

  /// Deleting a missing card is a no-op. Lifetime XP and image files are kept.
  Future<PaddockSnapshot> deleteCar(String carId) async {
    final db = await database;
    return db.transaction((transaction) async {
      await transaction.delete('cars', where: 'id = ?', whereArgs: [carId]);
      return _loadSnapshot(transaction);
    });
  }

  /// Changes only the chosen photo, without creating a sighting or awarding XP.
  Future<PaddockSnapshot> replaceCarPhoto({
    required String carId,
    required String imagePath,
  }) async {
    _validateImagePath(imagePath);
    final db = await database;
    return db.transaction((transaction) async {
      final count = await transaction.update(
        'cars',
        {'image_path': imagePath},
        where: 'id = ?',
        whereArgs: [carId],
      );
      if (count == 0) {
        throw StateError('Cette carte ne fait plus partie du Paddock.');
      }
      return _loadSnapshot(transaction);
    });
  }

  static void _validateImagePath(String imagePath) {
    if (imagePath.trim().isEmpty || !path.isAbsolute(imagePath)) {
      throw ArgumentError.value(
        imagePath,
        'imagePath',
        'Un chemin local absolu est requis.',
      );
    }
  }

  static String _timestampText(DateTime timestamp) {
    final utc = timestamp.toUtc();
    final iso = utc.toIso8601String();
    // Dart omits the last three digits when microsecond == 0.
    return utc.microsecond == 0
        ? '${iso.substring(0, iso.length - 1)}000Z'
        : iso;
  }

  /// Waits for an in-flight open, closes it, then permits a fresh open.
  Future<void> close() {
    final closing = _closing;
    if (closing != null) return closing;
    final opening = _opening;
    if (opening == null) return Future.value();
    _opening = null;

    late final Future<void> pending;
    pending = (() async {
      try {
        Database db;
        try {
          db = await opening;
        } catch (_) {
          // A failed open has no database to close.
          return;
        }
        await db.close();
      } finally {
        if (identical(_closing, pending)) _closing = null;
      }
    })();
    _closing = pending;
    return pending;
  }
}
