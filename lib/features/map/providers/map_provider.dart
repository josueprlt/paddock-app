import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/config/app_config.dart';

final mapApiKeyProvider = Provider<String>((ref) => AppConfig.cartoApiKey);
// A new provider for each mounted map/retry, since flutter_map disposes it.
final mapTileProviderFactory =
    Provider<TileProvider Function()>((ref) => () => NetworkTileProvider());
