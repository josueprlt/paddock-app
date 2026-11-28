import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:paddock/features/scanner/data/spot_location_service.dart';
import 'package:paddock/features/scanner/domain/scan_failure.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('flutter.baseflow.com/geolocator');
  var permission = 3, requests = 0, positions = 0;
  var enabled = true;
  var accuracy = 10.0;
  late DateTime timestamp;
  setUp(() {
    permission = 3;
    requests = 0;
    positions = 0;
    enabled = true;
    accuracy = 10;
    timestamp = DateTime.now();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      switch (call.method) {
        case 'isLocationServiceEnabled':
          return enabled;
        case 'checkPermission':
          return permission;
        case 'requestPermission':
          requests++;
          return permission;
        case 'getCurrentPosition':
          positions++;
          return {
            'latitude': 43.7384,
            'longitude': 7.4246,
            'accuracy': accuracy,
            'timestamp': timestamp.millisecondsSinceEpoch,
          };
      }
      throw UnsupportedError(call.method);
    });
  });
  tearDown(() => TestDefaultBinaryMessengerBinding
      .instance.defaultBinaryMessenger
      .setMockMethodCallHandler(channel, null));
  test('fresh precise position is used without a last-known fallback',
      () async {
    final point = await DeviceSpotLocationService().currentLocation();
    expect(point.latitude, 43.7384);
    expect(positions, 1);
    expect(requests, 0);
  });
  test('denied and permanently denied permissions never request a position',
      () async {
    for (final (value, kind) in [
      (0, ScanFailureKind.permission),
      (1, ScanFailureKind.permissionForever)
    ]) {
      permission = value;
      await expectLater(DeviceSpotLocationService().currentLocation(),
          throwsA(isA<ScanFailure>().having((e) => e.kind, 'kind', kind)));
    }
    expect(positions, 0);
    expect(requests, 1);
  });
  test('disabled GPS and imprecise or stale fixes are rejected', () async {
    enabled = false;
    await expectLater(
        DeviceSpotLocationService().currentLocation(),
        throwsA(isA<ScanFailure>()
            .having((e) => e.kind, 'kind', ScanFailureKind.locationDisabled)));
    enabled = true;
    accuracy = 300;
    await expectLater(DeviceSpotLocationService().currentLocation(),
        throwsA(isA<ScanFailure>()));
    accuracy = 10;
    timestamp = DateTime.now().subtract(const Duration(minutes: 5));
    await expectLater(DeviceSpotLocationService().currentLocation(),
        throwsA(isA<ScanFailure>()));
  });
}
