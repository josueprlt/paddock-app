import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:paddock/features/scanner/data/gemini_car_service.dart';
import 'package:paddock/features/scanner/domain/scan_failure.dart';
import 'support/scanner_fakes.dart';

http.Response responseFor(Object json, {String finish = 'STOP'}) =>
    http.Response(
        jsonEncode({
          'candidates': [
            {
              'content': {
                'role': 'model',
                'parts': [
                  {'text': jsonEncode(json)}
                ]
              },
              'finishReason': finish
            }
          ],
        }),
        200,
        headers: {'content-type': 'application/json; charset=utf-8'});
Matcher failsWith(ScanFailureKind kind) =>
    throwsA(isA<ScanFailure>().having((e) => e.kind, 'kind', kind));

void main() {
  test(
      'HTTP status distinguishes API refusals without relying on error wording',
      () async {
    for (final (status, kind, fragment) in [
      (400, ScanFailureKind.configuration, 'refusé la requête'),
      (401, ScanFailureKind.configuration, 'clé Gemini'),
      (402, ScanFailureKind.configuration, 'facturation'),
      (403, ScanFailureKind.configuration, 'accès à Gemini'),
      (404, ScanFailureKind.configuration, 'modèle'),
      (429, ScanFailureKind.quota, 'limite'),
      (503, ScanFailureKind.network, 'surchargé'),
    ]) {
      for (final body in [
        jsonEncode({
          'error': {'code': status, 'message': 'Request failed'}
        }),
        '<html>Request failed</html>',
      ]) {
        final client = _TrackedClient((_) async => http.Response(body, status));
        final service = GeminiCarService(
            apiKey: 'test-key',
            retryDelay: (_) => Duration.zero,
            clientFactory: () => client);
        await expectLater(
            service.analyze(jpegBytes),
            throwsA(isA<ScanFailure>()
                .having((e) => e.kind, 'kind', kind)
                .having((e) => e.message, 'actionable message',
                    contains(fragment))));
        expect(client.closed, isTrue);
        expect(client.calls, status == 503 ? 3 : 1);
      }
    }
  });

  test('503 retries preserve the photo and recover without switching models',
      () async {
    final bodies = <String>[];
    final delays = <int>[];
    final client = _TrackedClient((request) async {
      bodies.add(request.body);
      expect(
          request.url.path, '/v1beta/models/gemini-3.8-flash:generateContent');
      return bodies.length < 3
          ? http.Response('{"error":{"message":"High demand"}}', 503)
          : responseFor(acceptedAnalysis().toJson());
    });
    final service = GeminiCarService(
        apiKey: 'test-key',
        modelName: 'gemini-3.8-flash',
        retryDelay: (attempt) {
          delays.add(attempt);
          return Duration.zero;
        },
        clientFactory: () => client);
    expect((await service.analyze(jpegBytes)).isAccepted, isTrue);
    expect(client.calls, 3);
    expect(bodies.toSet(), hasLength(1));
    expect(delays, [0, 1]);
    expect(client.closed, isTrue);
  });

  test('a quota refusal after a 503 stops retries immediately', () async {
    var calls = 0;
    final client = _TrackedClient((_) async => http.Response(
        '{"error":{"message":"Request failed"}}', ++calls == 1 ? 503 : 429));
    final service = GeminiCarService(
        apiKey: 'test',
        retryDelay: (_) => Duration.zero,
        clientFactory: () => client);
    await expectLater(
        service.analyze(jpegBytes), failsWith(ScanFailureKind.quota));
    expect(client.calls, 2);
    expect(client.closed, isTrue);
  });

  test('deadline during retry delay prevents any later HTTP request', () async {
    final client = _TrackedClient(
        (_) async => http.Response('{"error":{"message":"High demand"}}', 503));
    final service = GeminiCarService(
        apiKey: 'test',
        timeout: const Duration(milliseconds: 5),
        retryDelay: (_) => const Duration(milliseconds: 30),
        clientFactory: () => client);
    await expectLater(
        service.analyze(jpegBytes), failsWith(ScanFailureKind.network));
    expect(client.closed, isTrue);
    await Future<void>.delayed(const Duration(milliseconds: 60));
    expect(client.calls, 1);
  });

  test('debug diagnostic includes HTTP status and model but redacts API keys',
      () async {
    final logs = <String?>[];
    final originalDebugPrint = debugPrint;
    debugPrint = (String? message, {int? wrapWidth}) => logs.add(message);
    addTearDown(() => debugPrint = originalDebugPrint);
    final service = GeminiCarService(
        apiKey: 'test-secret',
        clientFactory: () => MockClient((_) async => http.Response(
            jsonEncode({
              'error': {'message': 'Blocked test-secret AIzaOtherSecret'}
            }),
            403)));
    await expectLater(
        service.analyze(jpegBytes), failsWith(ScanFailureKind.configuration));
    expect(
        logs.join(), contains('[Gemini] model=gemini-3.5-flash-lite HTTP=403'));
    expect(logs.join(), isNot(contains('test-secret')));
    expect(logs.join(), isNot(contains('AIzaOtherSecret')));
  });

  test('configured model is used without legacy temperature override',
      () async {
    final service = GeminiCarService(
        apiKey: 'test',
        modelName: ' gemini-3.5-flash-lite ',
        clientFactory: () => MockClient((request) async {
              expect(request.url.path,
                  '/v1beta/models/gemini-3.5-flash-lite:generateContent');
              final body = jsonDecode(request.body) as Map<String, dynamic>;
              expect(body['generationConfig'], isNot(contains('temperature')));
              return responseFor(acceptedAnalysis().toJson());
            }));
    expect((await service.analyze(jpegBytes)).isAccepted, isTrue);
  });

  test(
      'sends exact system prompt, forced JSON schema and only JPEG photo to requested model',
      () async {
    var calls = 0;
    final service = GeminiCarService(
        apiKey: 'test-key',
        clientFactory: () => MockClient((request) async {
              calls++;
              expect(request.url.path,
                  '/v1beta/models/gemini-3.5-flash-lite:generateContent');
              expect(request.url.query, isEmpty);
              expect(request.headers['x-goog-api-key'], 'test-key');
              final body = jsonDecode(request.body) as Map<String, dynamic>;
              expect(body['systemInstruction']['parts'][0]['text'],
                  GeminiCarService.systemPrompt);
              expect(body['generationConfig']['responseMimeType'],
                  'application/json');
              expect(body['generationConfig']['responseSchema']['required'],
                  hasLength(13));
              expect(body['contents'][0]['parts'][1]['inlineData'],
                  {'mimeType': 'image/jpeg', 'data': base64Encode(jpegBytes)});
              expect(request.body, isNot(contains('latitude')));
              return responseFor(acceptedAnalysis().toJson());
            }));
    final result = await service.analyze(jpegBytes);
    expect(result.isAccepted, isTrue);
    expect(result.model, 'F40');
    expect(calls, 1);
  });

  test('missing configuration and non-JPEG input never send requests',
      () async {
    var clients = 0;
    http.Client client() {
      clients++;
      return MockClient((_) async => responseFor({}));
    }

    await expectLater(
        GeminiCarService(apiKey: '', clientFactory: client).analyze(jpegBytes),
        failsWith(ScanFailureKind.configuration));
    await expectLater(
        GeminiCarService(apiKey: 'test', modelName: ' ', clientFactory: client)
            .analyze(jpegBytes),
        failsWith(ScanFailureKind.configuration));
    await expectLater(
        GeminiCarService(apiKey: 'test', clientFactory: client)
            .analyze(Uint8List(2)),
        failsWith(ScanFailureKind.analysis));
    expect(clients, 0);
  });

  test('rejection and contradictory anti-cheat flags remain rejected',
      () async {
    for (final json in [
      rejectedAnalysis().toJson(),
      {...acceptedAnalysis().toJson(), 'is_toy_or_miniature': true}
    ]) {
      final service = GeminiCarService(
          apiKey: 'test',
          clientFactory: () => MockClient((_) async => responseFor(json)));
      expect((await service.analyze(jpegBytes)).isAccepted, isFalse);
    }
  });

  test('malformed, incomplete and truncated responses fail closed', () async {
    final replies = [
      http.Response('not-json', 200),
      responseFor({'brand': 'Ferrari'}),
      responseFor([]),
      responseFor(acceptedAnalysis().toJson(), finish: 'MAX_TOKENS'),
      http.Response(jsonEncode({'candidates': []}), 200),
    ];
    for (final reply in replies) {
      final service = GeminiCarService(
          apiKey: 'test', clientFactory: () => MockClient((_) async => reply));
      await expectLater(
          service.analyze(jpegBytes), failsWith(ScanFailureKind.analysis));
    }
  });

  test(
      'quota, invalid key, unavailable model and transport failures are actionable',
      () async {
    for (final (error, kind) in [
      ({'message': 'Quota exhausted', 'code': 429}, ScanFailureKind.quota),
      (
        {
          'message': 'Invalid key: test-secret',
          'details': [
            {'reason': 'API_KEY_INVALID'}
          ]
        },
        ScanFailureKind.configuration
      ),
      ({'message': 'model not found'}, ScanFailureKind.configuration),
    ]) {
      final service = GeminiCarService(
          apiKey: 'test-secret',
          clientFactory: () => MockClient(
              (_) async => http.Response(jsonEncode({'error': error}), 400)));
      await expectLater(
          service.analyze(jpegBytes),
          throwsA(isA<ScanFailure>().having((e) => e.kind, 'kind', kind).having(
              (e) => e.message,
              'safe message',
              isNot(contains('test-secret')))));
    }
    final network = GeminiCarService(
        apiKey: 'test',
        clientFactory: () =>
            MockClient((_) async => throw http.ClientException('offline')));
    await expectLater(
        network.analyze(jpegBytes), failsWith(ScanFailureKind.network));
  });

  test('timeout closes client without an automatic retry', () async {
    final pending = Completer<http.Response>();
    final client = _TrackedClient((_) => pending.future);
    final service = GeminiCarService(
        apiKey: 'test',
        timeout: const Duration(milliseconds: 5),
        clientFactory: () => client);
    await expectLater(
        service.analyze(jpegBytes), failsWith(ScanFailureKind.network));
    expect(client.closed, isTrue);
    expect(client.calls, 1);
    pending.complete(responseFor(acceptedAnalysis().toJson()));
  });

  test('timeout after a 503 preserves the service failure context', () async {
    final pending = Completer<http.Response>();
    var calls = 0;
    final client = _TrackedClient((_) async {
      if (++calls == 1) {
        return http.Response('{"error":{"message":"High demand"}}', 503);
      }
      return pending.future;
    });
    final service = GeminiCarService(
        apiKey: 'test',
        timeout: const Duration(milliseconds: 50),
        retryDelay: (_) => Duration.zero,
        clientFactory: () => client);
    await expectLater(
        service.analyze(jpegBytes),
        throwsA(isA<ScanFailure>()
            .having((e) => e.kind, 'kind', ScanFailureKind.network)
            .having((e) => e.message, 'service failure',
                contains('indisponibilité'))));
    expect(client.closed, isTrue);
    expect(calls, 2);
    pending.complete(responseFor(acceptedAnalysis().toJson()));
  });
}

class _TrackedClient extends MockClient {
  _TrackedClient(super.handler);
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
