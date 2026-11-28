import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../scanner/providers/scanner_provider.dart';
import 'paddock_provider.dart';

/// The database commits first. File cleanup must never make deletion retryable.
final deleteCollectedCarProvider =
    Provider<Future<void> Function(String)>((ref) {
  final database = ref.watch(databaseHelperProvider);
  final photos = ref.watch(photoStoreProvider);
  final notifier = ref.watch(paddockProvider.notifier);
  return (id) async {
    final before = await database.loadPaddock();
    final paths = before.cars
        .where((car) => car.id == id)
        .map((car) => car.imagePath)
        .toSet();
    await notifier.deleteCar(id);
    try {
      final after = await database.loadPaddock();
      for (final path in paths) {
        if (!after.cars.any((car) => car.imagePath == path)) {
          await photos.deleteOwned(path);
        }
      }
    } catch (_) {
      /* A committed deletion stays successful even if cleanup fails. */
    }
  };
});
