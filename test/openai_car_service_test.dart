import 'dart:async';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:paddock/core/config/service_settings.dart';
import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:paddock/core/config/app_config.dart';
import 'package:paddock/features/scanner/data/openai_car_service.dart';
import 'package:paddock/features/scanner/data/gemini_car_service.dart';
import 'package:paddock/features/scanner/domain/scan_failure.dart';
import 'package:paddock/features/scanner/providers/scanner_provider.dart';
import 'support/scanner_fakes.dart';

http.Response reply(Object data, {String status = 'completed'}) =>
    http.Response(
        jsonEncode({
          'status': status,
          'output': [
            {
              'type': 'message',
              'content': [
                {'type': 'output_text', 'text': jsonEncode(data)}
              ]
            }
          ]
        }),
        200,
        headers: {'content-type': 'application/json; charset=utf-8'});
void main() {
  test('provider selects the configured service', () async {
    FlutterSecureStorage.setMockInitialValues({});
    final container = ProviderContainer();
    addTearDown(container.dispose);
    await container.read(serviceSettingsProvider.future);
    expect(
        container.read(carAnalyzerProvider),
        AppConfig.carAiProvider == 'openai'
            ? isA<OpenAiCarService>()
            : isA<GeminiCarService>());
  });
  test(
      'uploads JPEG with strict schema and parses accepted and rejected results',
      () async {
    for (final result in [acceptedAnalysis(), rejectedAnalysis()]) {
      final client = TrackedClient((request) async {
        expect(request.url.toString(), 'https://api.openai.com/v1/responses');
        expect(request.headers['authorization'], 'Bearer test-key');
        final body = jsonDecode(request.body);
        expect(body['store'], false);
        expect(body['model'], AppConfig.openaiModel);
        expect(body['input'][0]['content'][1]['image_url'],
            'data:image/jpeg;base64,${base64Encode(jpegBytes)}');
        expect(body['text']['format']['strict'], true);
        expect(body['text']['format']['schema']['additionalProperties'], false);
        expect(body['text']['format']['schema']['required'], hasLength(13));
        expect(request.body, isNot(contains('latitude')));
        return reply(result.toJson());
      });
      final actual = await OpenAiCarService(
          apiKey: 'test-key', clientFactory: () => client).analyze(jpegBytes);
      expect(actual.isAccepted, result.isAccepted);
      expect(client.closed, true);
      expect(client.calls, 1);
    }
  });
  test('missing credentials and invalid image do not create a client',
      () async {
    var calls = 0;
    http.Client client() {
      calls++;
      return MockClient((_) async => reply({}));
    }

    for (final service in [
      OpenAiCarService(apiKey: '', clientFactory: client),
      OpenAiCarService(apiKey: 'key', model: '', clientFactory: client)
    ]) {
      await expectLater(
          service.analyze(jpegBytes), throwsA(isA<ScanFailure>()));
    }
    await expectLater(
        OpenAiCarService(apiKey: 'key', clientFactory: client)
            .analyze(Uint8List(0)),
        throwsA(isA<ScanFailure>()));
    expect(calls, 0);
  });
  test('HTTP errors are classified without exposing the response or key',
      () async {
    for (final (status, kind) in [
      (400, ScanFailureKind.configuration),
      (401, ScanFailureKind.configuration),
      (403, ScanFailureKind.configuration),
      (404, ScanFailureKind.configuration),
      (429, ScanFailureKind.quota),
      (503, ScanFailureKind.network)
    ]) {
      final client =
          TrackedClient((_) async => http.Response('secret', status));
      await expectLater(
          OpenAiCarService(apiKey: 'secret', clientFactory: () => client)
              .analyze(jpegBytes),
          throwsA(isA<ScanFailure>().having((e) => e.kind, 'kind', kind).having(
              (e) => e.message, 'safe message', isNot(contains('secret')))));
      expect(client.calls, 1);
      expect(client.closed, true);
    }
  });
  test('refusals, incomplete responses and malformed fields fail closed',
      () async {
    for (final response in [
      reply({}),
      reply(acceptedAnalysis().toJson(), status: 'incomplete'),
      http.Response('not json', 200),
      http.Response('{"status":"completed","output":[null]}', 200),
      http.Response(
          '{"status":"completed","output":[{"type":"message","content":[{"type":"refusal","refusal":"no"}]}]}',
          200),
      reply({...acceptedAnalysis().toJson(), 'estimated_hp': -1})
    ]) {
      final client = TrackedClient((_) async => response);
      await expectLater(
          OpenAiCarService(apiKey: 'key', clientFactory: () => client)
              .analyze(jpegBytes),
          throwsA(isA<ScanFailure>()
              .having((e) => e.kind, 'kind', ScanFailureKind.analysis)));
      expect(client.closed, true);
    }
  });
  test('deadline closes the connection without another upload', () async {
    final pending = Completer<http.Response>();
    final client = TrackedClient((_) => pending.future);
    await expectLater(
        OpenAiCarService(
                apiKey: 'key',
                clientFactory: () => client,
                timeout: const Duration(milliseconds: 5))
            .analyze(jpegBytes),
        throwsA(isA<ScanFailure>()
            .having((e) => e.kind, 'kind', ScanFailureKind.network)));
    expect(client.closed, true);
    expect(client.calls, 1);
    pending.complete(reply(acceptedAnalysis().toJson()));
  });
}

class TrackedClient extends MockClient {
  TrackedClient(super.handler);
  bool closed = false;
  int calls = 0;
  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    calls++;
    return super.send(request);
  }

  @override
  void close() {
    closed = true;
    super.close();
  }
}
