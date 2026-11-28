import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';
import '../domain/scan_failure.dart';

class PreparedPhoto {
  const PreparedPhoto(this.path, this.bytes);
  final String path;
  final Uint8List bytes;
}

abstract interface class PhotoStore {
  Future<PreparedPhoto> prepare(String capturePath);
  Future<void> deleteOwned(String imagePath);
  Future<void> discardCapture(String capturePath);
}

class LocalPhotoStore implements PhotoStore {
  LocalPhotoStore(
      {Future<Directory> Function()? documentsDirectory,
      Future<Directory> Function()? temporaryDirectory})
      : _documents = documentsDirectory ?? getApplicationDocumentsDirectory,
        _temporary = temporaryDirectory ?? getTemporaryDirectory;
  final Future<Directory> Function() _documents;
  final Future<Directory> Function() _temporary;
  static const maxDimension = 1024;

  static ({int width, int height}) targetSize(int width, int height) {
    if (width <= 0 || height <= 0) {
      throw ArgumentError('Invalid image dimensions');
    }
    final scale = math.min(1.0, maxDimension / math.max(width, height));
    return (
      width: math.max(1, (width * scale).floor()),
      height: math.max(1, (height * scale).floor())
    );
  }

  Future<Directory> _photoDirectory() async =>
      Directory(p.join((await _documents()).path, 'paddock_photos'));

  @override
  Future<PreparedPhoto> prepare(String capturePath) async {
    final buffer = await ui.ImmutableBuffer.fromFilePath(capturePath);
    late ({int width, int height}) dimensions;
    try {
      final descriptor = await ui.ImageDescriptor.encoded(buffer);
      try {
        dimensions = targetSize(descriptor.width, descriptor.height);
      } finally {
        descriptor.dispose();
      }
    } finally {
      buffer.dispose();
    }
    final bytes = await FlutterImageCompress.compressWithFile(
      capturePath,
      minWidth: dimensions.width,
      minHeight: dimensions.height,
      quality: 80,
      format: CompressFormat.jpeg,
      autoCorrectionAngle: true,
      keepExif: false,
    );
    if (bytes == null ||
        bytes.length < 3 ||
        bytes[0] != 0xff ||
        bytes[1] != 0xd8 ||
        bytes[2] != 0xff) {
      throw const ScanFailure(ScanFailureKind.storage,
          'Impossible de préparer la photo. Réessayez.');
    }
    final compressed = await ui.ImmutableBuffer.fromUint8List(bytes);
    try {
      final descriptor = await ui.ImageDescriptor.encoded(compressed);
      try {
        if (descriptor.width > maxDimension ||
            descriptor.height > maxDimension) {
          throw const ScanFailure(ScanFailureKind.storage,
              'La photo n’a pas pu être redimensionnée. Réessayez.');
        }
      } finally {
        descriptor.dispose();
      }
    } finally {
      compressed.dispose();
    }
    final directory = await _photoDirectory();
    await directory.create(recursive: true);
    final file = File(p.join(directory.path, '${const Uuid().v4()}.jpg'));
    try {
      await file.writeAsBytes(bytes, flush: true);
    } catch (_) {
      if (await file.exists()) await file.delete();
      rethrow;
    }
    return PreparedPhoto(file.path, bytes);
  }

  @override
  Future<void> deleteOwned(String imagePath) async {
    // Never remove a path from a different directory, a symlink or a legacy file.
    if (!RegExp(r'^[0-9a-f-]{36}\.jpg$').hasMatch(p.basename(imagePath))) {
      return;
    }
    await _deleteWithin(imagePath, await _photoDirectory());
  }

  @override
  Future<void> discardCapture(String capturePath) async =>
      _deleteWithin(capturePath, await _temporary());

  Future<void> _deleteWithin(String path, Directory root) async {
    if (!await root.exists()) return;
    final normalized = p.normalize(p.absolute(path));
    final rootPath = await root.resolveSymbolicLinks();
    if (await FileSystemEntity.type(normalized, followLinks: false) !=
        FileSystemEntityType.file) {
      return;
    }
    final parent =
        await Directory(p.dirname(normalized)).resolveSymbolicLinks();
    if (parent != rootPath && !p.isWithin(rootPath, parent)) return;
    await File(normalized).delete();
  }
}
