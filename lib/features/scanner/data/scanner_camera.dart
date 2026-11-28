import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import '../domain/scan_failure.dart';

abstract interface class ScannerCamera {
  Future<void> initialize();
  Widget preview();
  Future<String> capture();
  Future<void> setFlash(bool enabled);
  Future<void> dispose();
}

abstract interface class ZoomableCamera {
  double get minZoom;
  double get maxZoom;
  Future<void> setZoom(double value);
}

class DeviceScannerCamera implements ScannerCamera, ZoomableCamera {
  @override
  double minZoom = 1;
  @override
  double maxZoom = 1;
  @override
  Future<void> setZoom(double value) =>
      _controller!.setZoomLevel(value.clamp(minZoom, maxZoom));
  CameraController? _controller;
  @override
  Future<void> initialize() async {
    final cameras = await availableCameras();
    if (cameras.isEmpty) {
      throw const ScanFailure(ScanFailureKind.camera,
          'Aucune caméra n’est disponible sur cet appareil.');
    }
    final camera = cameras.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.back,
        orElse: () => cameras.first);
    final controller =
        CameraController(camera, ResolutionPreset.high, enableAudio: false);
    _controller = controller;
    await controller.initialize();
    try {
      minZoom = await controller.getMinZoomLevel();
      maxZoom = await controller.getMaxZoomLevel();
    } on CameraException {
      minZoom = maxZoom = 1;
    }
    try {
      await controller.setFlashMode(FlashMode.off);
    } on CameraException {/* Some cameras have no flash. */}
  }

  @override
  Widget preview() {
    final controller = _controller!;
    return LayoutBuilder(builder: (context, constraints) {
      final portrait =
          MediaQuery.orientationOf(context) == Orientation.portrait;
      final size = controller.value.previewSize!;
      return ClipRect(
          child: SizedBox.expand(
              child: FittedBox(
        fit: BoxFit.cover,
        child: SizedBox(
            width: portrait ? size.height : size.width,
            height: portrait ? size.width : size.height,
            child: CameraPreview(controller)),
      )));
    });
  }

  @override
  Future<String> capture() async => (await _controller!.takePicture()).path;
  @override
  Future<void> setFlash(bool enabled) =>
      _controller!.setFlashMode(enabled ? FlashMode.torch : FlashMode.off);
  @override
  Future<void> dispose() async {
    final controller = _controller;
    _controller = null;
    await controller?.dispose();
  }
}

ScanFailure cameraFailure(Object error) {
  if (error is ScanFailure) return error;
  if (error is CameraException) {
    if (error.code == 'CameraAccessDeniedWithoutPrompt' ||
        error.code == 'CameraAccessRestricted') {
      return const ScanFailure(ScanFailureKind.permissionForever,
          'Autorisez la caméra dans les réglages de Paddock.');
    }
    if (error.code == 'CameraAccessDenied') {
      return const ScanFailure(ScanFailureKind.permission,
          'Autorisez la caméra pour photographier une voiture.');
    }
  }
  return const ScanFailure(ScanFailureKind.camera,
      'La caméra est indisponible. Vérifiez ses autorisations et réessayez.');
}
