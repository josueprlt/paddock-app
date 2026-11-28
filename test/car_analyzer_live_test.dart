import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:paddock/features/scanner/data/gemini_car_service.dart';
import 'package:paddock/features/scanner/data/openai_car_service.dart';

// Opt-in only: sends the small, non-car JPEG fixture to the chosen provider.
void main() {
  final provider = Platform.environment['PADDOCK_LIVE_PROVIDER'];
  test('real image analysis returns a valid rejection for the blank fixture',
      () async {
    final CarAnalyzer analyzer = switch (provider) {
      'openai' =>
        OpenAiCarService(apiKey: Platform.environment['OPENAI_API_KEY'] ?? ''),
      'gemini' =>
        GeminiCarService(apiKey: Platform.environment['GEMINI_API_KEY'] ?? ''),
      _ => throw StateError('Choose PADDOCK_LIVE_PROVIDER=openai or gemini'),
    };
    expect(analyzer.isConfigured, isTrue,
        reason: 'Configure the provider API key locally.');
    final result = await analyzer
        .analyze(await File('test/fixtures/tiny.jpg').readAsBytes());
    expect(result.isAccepted, isFalse);
    expect(result.rejectionReason, isNotEmpty);
  }, skip: provider == null, timeout: const Timeout(Duration(seconds: 90)));
}
