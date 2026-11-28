import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/database/database_helper.dart';
import '../../profile/domain/badge_model.dart';
import '../../profile/domain/user_stats_model.dart';
import '../../scanner/domain/car_analysis_result.dart';
import '../domain/car_card_model.dart';
import '../domain/paddock_snapshot.dart';
import '../domain/spot_model.dart';
import '../domain/spot_save_result.dart';

final databaseHelperProvider = Provider<DatabaseHelper>(
  (ref) => DatabaseHelper.instance,
);

final paddockProvider = AsyncNotifierProvider<PaddockNotifier, PaddockSnapshot>(
  PaddockNotifier.new,
);

/// One collection state feeds the gallery, map, detail and profile together.
/// Writes and refreshes are serialized so an older read cannot replace a save.
class PaddockNotifier extends AsyncNotifier<PaddockSnapshot> {
  Future<void> _pending = Future<void>.value();
  bool _disposed = false;
  int _generation = 0;

  @override
  Future<PaddockSnapshot> build() {
    _disposed = false;
    _generation++;
    ref.onDispose(() {
      _disposed = true;
      _generation++;
    });
    return ref.watch(databaseHelperProvider).loadPaddock();
  }

  Future<T> _enqueue<T>(Future<T> Function() operation) {
    final result = _pending.then((_) {
      if (_disposed) {
        throw StateError('The Paddock provider has been disposed.');
      }
      return operation();
    });
    // A failed operation must not prevent subsequent retries or writes.
    _pending = result.then<void>((_) {}, onError: (Object _, StackTrace __) {});
    return result;
  }

  Future<T> _write<T>(
    Future<T> Function(DatabaseHelper database) operation,
    PaddockSnapshot Function(T result) snapshotOf,
  ) {
    return _enqueue(() async {
      // Wait for the initial read before publishing a mutation's snapshot.
      if (!state.hasValue) await future;
      if (_disposed) {
        throw StateError('The Paddock provider has been disposed.');
      }
      final generation = _generation;
      final previous = state;
      final database = ref.read(databaseHelperProvider);
      state = const AsyncLoading<PaddockSnapshot>().copyWithPrevious(previous);
      try {
        final result = await operation(database);
        if (!_disposed && generation == _generation) {
          state = AsyncData(snapshotOf(result));
        }
        return result;
      } catch (error, stackTrace) {
        if (!_disposed && generation == _generation) {
          state = AsyncError<PaddockSnapshot>(error, stackTrace)
              .copyWithPrevious(previous);
        }
        rethrow;
      }
    });
  }

  Future<void> refresh() => _enqueue(() async {
        // If initialization fails, a refresh should still retry the database.
        if (state.isLoading && !state.hasValue) {
          try {
            await future;
          } catch (_) {
            // The retry below publishes the new result or error.
          }
        }
        if (_disposed) {
          throw StateError('The Paddock provider has been disposed.');
        }
        final generation = _generation;
        final previous = state;
        final database = ref.read(databaseHelperProvider);
        state =
            const AsyncLoading<PaddockSnapshot>().copyWithPrevious(previous);
        try {
          final snapshot = await database.loadPaddock();
          if (!_disposed && generation == _generation) {
            state = AsyncData(snapshot);
          }
        } catch (error, stackTrace) {
          if (!_disposed && generation == _generation) {
            state = AsyncError<PaddockSnapshot>(error, stackTrace)
                .copyWithPrevious(previous);
          }
          rethrow;
        }
      });

  Future<SpotSaveResult> recordSpot({
    required CarAnalysisResult analysis,
    required String imagePath,
    required double latitude,
    required double longitude,
    bool replaceExistingPhoto = false,
    DateTime? spottedAt,
  }) =>
      _write(
        (database) => database.recordSpot(
          analysis: analysis,
          imagePath: imagePath,
          latitude: latitude,
          longitude: longitude,
          replaceExistingPhoto: replaceExistingPhoto,
          spottedAt: spottedAt,
        ),
        (result) => result.snapshot,
      );

  Future<void> deleteCar(String carId) async {
    await _write(
        (database) => database.deleteCar(carId), (snapshot) => snapshot);
  }

  Future<void> replaceCarPhoto({
    required String carId,
    required String imagePath,
  }) async {
    await _write(
      (database) =>
          database.replaceCarPhoto(carId: carId, imagePath: imagePath),
      (snapshot) => snapshot,
    );
  }
}

final paddockSearchProvider = StateProvider<String>((ref) => '');
final paddockRarityFilterProvider = StateProvider<CarRarity?>((ref) => null);

final filteredCarsProvider = Provider<AsyncValue<List<CarCardModel>>>((ref) {
  final query = ref.watch(paddockSearchProvider).trim().toLowerCase();
  final rarity = ref.watch(paddockRarityFilterProvider);
  return ref.watch(paddockProvider).project((snapshot) {
    return List.unmodifiable(snapshot.cars.where((car) {
      final matchesRarity = rarity == null || car.rarity == rarity;
      final searchable =
          '${car.brand} ${car.model} ${car.tags.join(' ')}'.toLowerCase();
      return matchesRarity && (query.isEmpty || searchable.contains(query));
    }));
  });
});

final carByIdProvider =
    Provider.family<AsyncValue<CarCardModel?>, String>((ref, id) {
  return ref.watch(paddockProvider).project((snapshot) {
    for (final car in snapshot.cars) {
      if (car.id == id) return car;
    }
    return null;
  });
});

final spotsProvider = Provider<AsyncValue<List<SpotModel>>>((ref) {
  return ref.watch(paddockProvider).project((snapshot) => snapshot.spots);
});

final carSpotsProvider =
    Provider.family<AsyncValue<List<SpotModel>>, String>((ref, carId) {
  return ref.watch(paddockProvider).project((snapshot) {
    final spots = snapshot.spots.where((spot) => spot.carId == carId).toList()
      ..sort((a, b) {
        final timeOrder = b.spottedAt.compareTo(a.spottedAt);
        return timeOrder != 0 ? timeOrder : a.id.compareTo(b.id);
      });
    return List.unmodifiable(spots);
  });
});

final userStatsProvider = Provider<AsyncValue<UserStatsModel>>((ref) {
  return ref.watch(paddockProvider).project((snapshot) => snapshot.userStats);
});

final badgesProvider = Provider<AsyncValue<List<BadgeModel>>>((ref) {
  return ref.watch(paddockProvider).project((snapshot) => snapshot.badges);
});

final rarityCountsProvider = Provider<AsyncValue<Map<CarRarity, int>>>((ref) {
  return ref
      .watch(paddockProvider)
      .project((snapshot) => snapshot.rarityCounts);
});

final topBrandProvider = Provider<AsyncValue<String?>>((ref) {
  return ref.watch(paddockProvider).project((snapshot) => snapshot.topBrand);
});

// Riverpod 2's whenData drops the previous value on AsyncError. Keep it for
// all screens so a failed refresh does not hide the locally saved collection.
extension _PaddockProjection on AsyncValue<PaddockSnapshot> {
  AsyncValue<T> project<T>(T Function(PaddockSnapshot snapshot) convert) {
    if (!hasValue) return whenData(convert);
    AsyncValue<T> result;
    try {
      result = AsyncData(convert(requireValue));
    } catch (error, stackTrace) {
      return AsyncError<T>(error, stackTrace);
    }
    if (hasError) {
      result = AsyncError<T>(error!, stackTrace!).copyWithPrevious(result);
    }
    if (isLoading) {
      result =
          AsyncLoading<T>().copyWithPrevious(result, isRefresh: isRefreshing);
    }
    return result;
  }
}
