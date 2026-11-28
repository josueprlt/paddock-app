import 'dart:io';
import 'dart:typed_data';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:paddock/features/scanner/data/photo_store.dart';
import 'package:paddock/features/scanner/domain/scan_failure.dart';

class _Compressor extends UnsupportedFlutterImageCompress {
  Uint8List? result;
  late ({
    int width,
    int height,
    int quality,
    bool keepExif,
    bool correctAngle,
    CompressFormat format
  }) settings;
  @override
  Future<Uint8List?> compressWithFile(
    String path, {
    int minWidth = 1920,
    int minHeight = 1080,
    int inSampleSize = 1,
    int quality = 95,
    int rotate = 0,
    bool autoCorrectionAngle = true,
    CompressFormat format = CompressFormat.jpeg,
    bool keepExif = false,
    int numberOfRetries = 5,
  }) async {
    settings = (
      width: minWidth,
      height: minHeight,
      quality: quality,
      keepExif: keepExif,
      correctAngle: autoCorrectionAngle,
      format: format
    );
    return result;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory root, documents, temporary;
  late LocalPhotoStore store;
  late _Compressor compressor;
  late FlutterImageCompressPlatform original;
  setUp(() async {
    root = await Directory.systemTemp.createTemp('paddock-photo-test-');
    documents = await Directory(p.join(root.path, 'documents')).create();
    temporary = await Directory(p.join(root.path, 'temporary')).create();
    store = LocalPhotoStore(
        documentsDirectory: () async => documents,
        temporaryDirectory: () async => temporary);
    original = FlutterImageCompressPlatform.instance;
    compressor = _Compressor()
      ..result = await File('test/fixtures/tiny.jpg').readAsBytes();
    FlutterImageCompressPlatform.instance = compressor;
  });
  tearDown(() async {
    FlutterImageCompressPlatform.instance = original;
    await root.delete(recursive: true);
  });

  test('JPEG is compressed to a bounded size at quality 80 without EXIF',
      () async {
    final photo = await store.prepare('test/fixtures/wide.jpg');
    expect(compressor.settings, (
      width: 1024,
      height: 512,
      quality: 80,
      keepExif: false,
      correctAngle: true,
      format: CompressFormat.jpeg
    ));
    expect(p.dirname(photo.path), p.join(documents.path, 'paddock_photos'));
    expect(await File(photo.path).readAsBytes(), compressor.result);
    expect(photo.bytes, compressor.result);
    await store.deleteOwned(photo.path);
    expect(await File(photo.path).exists(), isFalse);
  });

  test('EXIF-rotated input uses the displayed portrait dimensions', () async {
    await store.prepare('test/fixtures/rotated.jpg');
    expect(compressor.settings.width, 512);
    expect(compressor.settings.height, 1024);
    expect(compressor.settings.correctAngle, isTrue);
  });

  test('portrait, square and small photos preserve ratio without upscaling',
      () {
    expect(LocalPhotoStore.targetSize(1200, 2400), (width: 512, height: 1024));
    expect(LocalPhotoStore.targetSize(2400, 2400), (width: 1024, height: 1024));
    expect(LocalPhotoStore.targetSize(640, 480), (width: 640, height: 480));
  });

  test('null and non-JPEG compressor output never become stored photos',
      () async {
    for (final output in [
      null,
      Uint8List.fromList([1, 2, 3, 4])
    ]) {
      compressor.result = output;
      await expectLater(
          store.prepare('test/fixtures/wide.jpg'), throwsA(isA<ScanFailure>()));
    }
    expect(await documents.list().toList(), isEmpty);
  });

  test('oversized native output is rejected before persistence', () async {
    compressor.result = await File('test/fixtures/wide.jpg').readAsBytes();
    await expectLater(
        store.prepare('test/fixtures/wide.jpg'), throwsA(isA<ScanFailure>()));
    expect(await documents.list().toList(), isEmpty);
  });

  test('photo cleanup preserves foreign files and symbolic links', () async {
    final photo = await store.prepare('test/fixtures/tiny.jpg');
    final foreign = await File(p.join(root.path, p.basename(photo.path)))
        .writeAsBytes(photo.bytes);
    final legacy = await File(p.join(p.dirname(photo.path), 'legacy.jpg'))
        .writeAsBytes(photo.bytes);
    final link = await Link(p.join(
            p.dirname(photo.path), '12345678-1234-1234-1234-123456789abc.jpg'))
        .create(foreign.path);
    await store.deleteOwned(foreign.path);
    await store.deleteOwned(legacy.path);
    await store.deleteOwned(link.path);
    expect(await foreign.exists(), isTrue);
    expect(await legacy.exists(), isTrue);
    expect(await link.exists(), isTrue);
    expect(await File(photo.path).exists(), isTrue);
  });

  test('raw capture cleanup only removes files inside the temporary directory',
      () async {
    final raw =
        await File(p.join(temporary.path, 'capture.jpg')).writeAsString('raw');
    final stored =
        await File(p.join(documents.path, 'capture.jpg')).writeAsString('keep');
    await store.discardCapture(raw.path);
    await store.discardCapture(stored.path);
    expect(await raw.exists(), isFalse);
    expect(await stored.exists(), isTrue);
  });
}
