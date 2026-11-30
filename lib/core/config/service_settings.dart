import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'app_config.dart';

class ServiceSettings {
  const ServiceSettings(
      {this.provider = 'gemini',
      this.openaiModel = AppConfig.openaiModel,
      this.geminiModel = AppConfig.geminiModel,
      this.openaiKey = '',
      this.geminiKey = '',
      this.cartoKey = ''});
  const ServiceSettings.fromEnvironment()
      : provider = AppConfig.carAiProvider,
        openaiModel = AppConfig.openaiModel,
        geminiModel = AppConfig.geminiModel,
        openaiKey = AppConfig.openaiApiKey,
        geminiKey = AppConfig.geminiApiKey,
        cartoKey = AppConfig.cartoApiKey;
  final String provider,
      openaiModel,
      geminiModel,
      openaiKey,
      geminiKey,
      cartoKey;
  Map<String, String> toJson() => {
        'provider': provider,
        'openaiModel': openaiModel,
        'geminiModel': geminiModel,
        'openaiKey': openaiKey,
        'geminiKey': geminiKey,
        'cartoKey': cartoKey
      };
  factory ServiceSettings.fromJson(Map<String, dynamic> json) =>
      ServiceSettings(
          provider: json['provider'] == 'openai' ? 'openai' : 'gemini',
          openaiModel: json['openaiModel'] as String? ?? AppConfig.openaiModel,
          geminiModel: json['geminiModel'] as String? ?? AppConfig.geminiModel,
          openaiKey: json['openaiKey'] as String? ?? '',
          geminiKey: json['geminiKey'] as String? ?? '',
          cartoKey: json['cartoKey'] as String? ?? '');
}

class SettingsStore {
  static const _storage = FlutterSecureStorage();
  static const _key = 'paddock.service_settings.v1';
  Future<ServiceSettings> read() async {
    final value = await _storage.read(key: _key);
    return value == null
        ? const ServiceSettings.fromEnvironment()
        : ServiceSettings.fromJson(jsonDecode(value) as Map<String, dynamic>);
  }

  Future<void> write(ServiceSettings value) =>
      _storage.write(key: _key, value: jsonEncode(value.toJson()));
}

final settingsStoreProvider = Provider<SettingsStore>((ref) => SettingsStore());
final serviceSettingsProvider =
    AsyncNotifierProvider<ServiceSettingsNotifier, ServiceSettings>(
        ServiceSettingsNotifier.new);

class ServiceSettingsNotifier extends AsyncNotifier<ServiceSettings> {
  @override
  Future<ServiceSettings> build() => ref.watch(settingsStoreProvider).read();
  Future<void> save(ServiceSettings value) async {
    // Finish the initial read before writing so it cannot overwrite this save.
    await future;
    await ref.read(settingsStoreProvider).write(value);
    state = AsyncData(value);
  }
}
