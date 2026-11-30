import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/config/service_settings.dart';
import '../../paddock/providers/paddock_provider.dart';
import '../data/gemini_car_service.dart';
import '../data/openai_car_service.dart';
import '../data/photo_store.dart';
import '../data/scanner_camera.dart';
import '../data/scanner_workflow.dart';
import '../data/spot_location_service.dart';

final carAnalyzerProvider = Provider<CarAnalyzer>((ref) {
  final settings = ref.watch(serviceSettingsProvider).valueOrNull;
  if (settings == null) return OpenAiCarService(apiKey: '');
  return switch (settings.provider) {
    'openai' =>
      OpenAiCarService(apiKey: settings.openaiKey, model: settings.openaiModel),
    'gemini' => GeminiCarService(
        apiKey: settings.geminiKey, modelName: settings.geminiModel),
    _ => OpenAiCarService(apiKey: ''),
  };
});
final photoStoreProvider = Provider<PhotoStore>((ref) => LocalPhotoStore());
final spotLocationProvider =
    Provider<SpotLocationService>((ref) => DeviceSpotLocationService());
final scannerCameraFactoryProvider =
    Provider<ScannerCamera Function()>((ref) => DeviceScannerCamera.new);

final scannerWorkflowProvider = Provider<ScannerWorkflow>((ref) {
  final notifier = ref.read(paddockProvider.notifier);
  return ScannerWorkflow(
    analyzer: ref.watch(carAnalyzerProvider),
    photos: ref.watch(photoStoreProvider),
    location: ref.watch(spotLocationProvider),
    save: (analysis, path, location, time) => notifier.recordSpot(
      analysis: analysis,
      imagePath: path,
      latitude: location.latitude,
      longitude: location.longitude,
      spottedAt: time,
    ),
    replacePhoto: (id, path) =>
        notifier.replaceCarPhoto(carId: id, imagePath: path),
    readCollection: () => ref.read(databaseHelperProvider).loadPaddock(),
  );
});
