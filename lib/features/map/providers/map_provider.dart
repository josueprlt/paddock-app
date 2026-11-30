import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/config/service_settings.dart';

final mapApiKeyProvider = Provider<String>(
    (ref) => ref.watch(serviceSettingsProvider).valueOrNull?.cartoKey ?? '');
// A new provider for each mounted map/retry, since flutter_map disposes it.
final mapTileProviderFactory =
    Provider<TileProvider Function()>((ref) => () => NetworkTileProvider());
