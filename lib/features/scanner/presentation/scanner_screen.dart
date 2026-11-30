import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons/lucide_icons.dart';
import '../../../core/router/app_routes.dart';
import '../../../core/theme/app_colors.dart';
import '../data/scanner_camera.dart';
import '../domain/scan_failure.dart';
import '../providers/scanner_provider.dart';

class ScannerScreen extends ConsumerStatefulWidget {
  const ScannerScreen({super.key});
  @override
  ConsumerState<ScannerScreen> createState() => _ScannerScreenState();
}

class _ScannerScreenState extends ConsumerState<ScannerScreen>
    with WidgetsBindingObserver {
  ScannerCamera? _camera;
  Future<void> _cameraWork = Future.value();
  int _cameraGeneration = 0;
  bool _foreground = true, _revealing = false, _loadingCamera = true;
  bool _busy = false, _flash = false, _flashBusy = false;
  double _zoom = 1;
  bool _zoomBusy = false;
  String? _capturedPhotoPath;
  ScanStage? _stage;
  ScanFailure? _failure;
  ScanCancellation? _cancellation;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _queueCamera(open: true);
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    _queueCamera(open: _foreground && !_revealing);
  }

  Future<void> _queueCamera({required bool open}) {
    final generation = ++_cameraGeneration;
    final old = _camera;
    _camera = null;
    if (mounted) {
      setState(() {
        _loadingCamera = open;
        _flash = false;
      });
    }
    _cameraWork = _cameraWork.catchError((Object _) {}).then((_) async {
      try {
        await old?.dispose();
      } catch (_) {/* Already released by the OS. */}
      if (!mounted ||
          !open ||
          !_foreground ||
          _revealing ||
          generation != _cameraGeneration) {
        return;
      }
      if (!ref.read(carAnalyzerProvider).isConfigured) {
        setState(() => _loadingCamera = false);
        return;
      }
      final camera = ref.read(scannerCameraFactoryProvider)();
      try {
        await camera.initialize();
        if (!mounted ||
            !_foreground ||
            _revealing ||
            generation != _cameraGeneration) {
          await camera.dispose();
          return;
        }
        setState(() {
          _camera = camera;
          _zoom = camera is ZoomableCamera
              ? 1.0.clamp((camera as ZoomableCamera).minZoom,
                  (camera as ZoomableCamera).maxZoom)
              : 1;
          _loadingCamera = false;
          _failure = null;
        });
      } catch (error) {
        try {
          await camera.dispose();
        } catch (_) {/* Nothing left to release. */}
        if (mounted && generation == _cameraGeneration) {
          setState(() {
            _loadingCamera = false;
            _failure = cameraFailure(error);
          });
        }
      }
    });
    return _cameraWork;
  }

  void _leave() {
    if (_stage == ScanStage.saving && _busy) return;
    _cancellation?.cancel();
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(AppRoutes.paddock);
    }
  }

  Future<void> _toggleFlash() async {
    if (_camera == null || _flashBusy || _busy) return;
    final camera = _camera!;
    setState(() => _flashBusy = true);
    try {
      await camera.setFlash(!_flash);
      if (mounted && identical(camera, _camera)) {
        setState(() => _flash = !_flash);
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Le flash n’est pas disponible sur cette caméra.')));
      }
    } finally {
      if (mounted) setState(() => _flashBusy = false);
    }
  }

  Future<void> _setZoom(double value) async {
    final camera = _camera;
    if (camera is! ZoomableCamera || _busy || _zoomBusy) return;
    _zoomBusy = true;
    try {
      await (camera as ZoomableCamera).setZoom(value);
      if (mounted && identical(camera, _camera)) {
        setState(() => _zoom = value);
      }
    } catch (_) {
      if (mounted && identical(camera, _camera)) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Le zoom n’a pas pu être ajusté.')));
      }
    } finally {
      _zoomBusy = false;
    }
  }

  Future<void> _scan() async {
    if (_busy || _camera == null) return;
    final cancellation = ScanCancellation();
    _cancellation = cancellation;
    final workflow = ref.read(scannerWorkflowProvider);
    setState(() {
      _busy = true;
      _failure = null;
      _capturedPhotoPath = null;
      _stage = ScanStage.capturing;
    });
    try {
      final outcome = await workflow.scan(
        cancellation: cancellation,
        onStage: (stage) {
          if (mounted) setState(() => _stage = stage);
        },
        capture: () async {
          // Finish any camera initialization before triggering the shutter.
          await _cameraWork;
          cancellation.check();
          if (_camera == null && _foreground) await _queueCamera(open: true);
          cancellation.check();
          final camera = _camera;
          if (camera == null || !_foreground) {
            throw const ScanFailure(ScanFailureKind.camera,
                'Revenez au scanner pour prendre la photo.');
          }
          final path = await camera.capture();
          if (mounted) setState(() => _capturedPhotoPath = path);
          return path;
        },
      );
      if (!mounted) {
        await workflow.settle(outcome);
        return;
      }
      _revealing = true;
      await _queueCamera(open: false);
      if (!mounted) {
        await workflow.settle(outcome);
        return;
      }
      await context.push(AppRoutes.reveal, extra: outcome);
      await workflow.settle(outcome);
      if (mounted) {
        _revealing = false;
        await _queueCamera(open: true);
      }
    } on ScanCancelled {
      /* Closing the scanner discards uncommitted work. */
    } catch (error) {
      if (mounted) {
        setState(() => _failure = error is ScanFailure
            ? error
            : const ScanFailure(ScanFailureKind.storage,
                'La rencontre n’a pas pu être enregistrée. Réessayez.'));
      }
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _stage = null;
          _capturedPhotoPath = null;
        });
      }
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _cancellation?.cancel();
    _cameraGeneration++;
    final camera = _camera;
    _camera = null;
    unawaited(_cameraWork.then((_) async {
      await camera?.dispose();
    }).catchError((Object _) {}));
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(carAnalyzerProvider, (previous, next) {
      if (previous?.isConfigured != true &&
          next.isConfigured &&
          _camera == null &&
          !_busy) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _queueCamera(open: true);
        });
      }
    });
    final configured = ref.watch(carAnalyzerProvider).isConfigured;
    final error = !configured
        ? const ScanFailure(ScanFailureKind.configuration,
            'Configurez votre fournisseur et votre clé IA dans Profil → IA et carte.')
        : _failure;
    final saving = _busy && _stage == ScanStage.saving;
    return PopScope(
      canPop: !_busy,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop && !saving) _leave();
      },
      child: Scaffold(
        backgroundColor: AppColors.background,
        body: Stack(children: [
          if (_capturedPhotoPath != null)
            Positioned.fill(
                child: Image.file(
              File(_capturedPhotoPath!),
              key: const ValueKey('captured-photo'),
              fit: BoxFit.cover,
              gaplessPlayback: true,
              errorBuilder: (_, __, ___) =>
                  const ColoredBox(color: Colors.black),
            ))
          else if (_camera != null)
            Positioned.fill(child: _camera!.preview()),
          if (_camera != null || _capturedPhotoPath != null)
            const Positioned.fill(
                child: DecoratedBox(
                    decoration: BoxDecoration(
              gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Color(0xAA000000),
                    Colors.transparent,
                    Color(0xDD000000)
                  ],
                  stops: [
                    0,
                    .45,
                    1
                  ]),
            ))),
          SafeArea(
              child: Column(children: [
            Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                child: Row(children: [
                  IconButton.filledTonal(
                      tooltip: 'Retour',
                      style: IconButton.styleFrom(
                          backgroundColor: AppColors.surface,
                          side: const BorderSide(color: AppColors.border)),
                      onPressed: saving ? null : _leave,
                      icon: const Icon(LucideIcons.arrowLeft)),
                  Expanded(
                      child: Text('Scanner',
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.titleLarge)),
                  IconButton.filledTonal(
                      tooltip:
                          _flash ? 'Désactiver le flash' : 'Activer le flash',
                      style: IconButton.styleFrom(
                          backgroundColor: AppColors.surface,
                          side: const BorderSide(color: AppColors.border)),
                      onPressed: _camera == null || _busy || _flashBusy
                          ? null
                          : _toggleFlash,
                      icon:
                          Icon(_flash ? LucideIcons.zap : LucideIcons.zapOff)),
                ])),
            Expanded(
                child: error != null && !_busy
                    ? _ScannerError(
                        failure: error,
                        onRetry: () {
                          setState(() => _failure = null);
                          _queueCamera(open: true);
                        })
                    : _loadingCamera && !_busy
                        ? const Center(child: CircularProgressIndicator())
                        : Stack(fit: StackFit.expand, children: [
                            const CustomPaint(painter: _ViewfinderPainter()),
                            if (_busy && _stage == ScanStage.analyzing)
                              const _ScanLaser(),
                          ])),
            if (error == null || _busy)
              ConstrainedBox(
                  constraints: BoxConstraints(
                      maxHeight: MediaQuery.sizeOf(context).height * .5),
                  child: SingleChildScrollView(
                      child: Padding(
                    padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      Text(
                          _busy ? _stage!.label : 'Une voiture. Une rencontre.',
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.titleMedium),
                      const SizedBox(height: 8),
                      Text(
                          _busy
                              ? 'Gardez Paddock ouvert quelques instants.'
                              : 'Cadrez une vraie voiture dans la rue.\nLa photo sera envoyée au service d’identification.',
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.bodySmall),
                      if (_camera is ZoomableCamera &&
                          (_camera as ZoomableCamera).maxZoom >
                              (_camera as ZoomableCamera).minZoom)
                        Row(children: [
                          Text('${_zoom.toStringAsFixed(1)}×'),
                          Expanded(
                              child: Slider(
                            semanticFormatterCallback: (value) =>
                                'Zoom ${value.toStringAsFixed(1)} fois',
                            min: (_camera as ZoomableCamera).minZoom,
                            max: (_camera as ZoomableCamera).maxZoom,
                            value: _zoom,
                            onChanged: _busy ? null : _setZoom,
                          )),
                        ]),
                      const SizedBox(height: 20),
                      Semantics(
                          button: true,
                          label: 'Photographier la voiture',
                          child: SizedBox(
                            width: 80,
                            height: 80,
                            child: OutlinedButton(
                              key: const ValueKey('capture-car'),
                              onPressed:
                                  _busy || _camera == null ? null : _scan,
                              style: OutlinedButton.styleFrom(
                                  padding: const EdgeInsets.all(6),
                                  shape: const CircleBorder(),
                                  side: const BorderSide(
                                      color: Colors.white, width: 3)),
                              child: _busy
                                  ? const Padding(
                                      padding: EdgeInsets.all(16),
                                      child: CircularProgressIndicator(
                                          strokeWidth: 3))
                                  : const DecoratedBox(
                                      decoration: BoxDecoration(
                                          color: Colors.white,
                                          shape: BoxShape.circle),
                                      child: SizedBox.expand()),
                            ),
                          )),
                    ]),
                  ))),
          ])),
        ]),
      ),
    );
  }
}

class _ScannerError extends StatelessWidget {
  const _ScannerError({required this.failure, required this.onRetry});
  final ScanFailure failure;
  final VoidCallback onRetry;
  @override
  Widget build(BuildContext context) => Center(
          child: SingleChildScrollView(
        padding: const EdgeInsets.all(28),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Icon(LucideIcons.cameraOff,
              size: 44, color: AppColors.textSecondary),
          const SizedBox(height: 24),
          Text(
              failure.kind == ScanFailureKind.configuration
                  ? 'Identification indisponible'
                  : 'Un instant avant le prochain spot',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 12),
          Text(failure.message, textAlign: TextAlign.center),
          const SizedBox(height: 24),
          if (failure.kind == ScanFailureKind.permissionForever)
            FilledButton(
                onPressed: Geolocator.openAppSettings,
                child: const Text('Ouvrir les réglages')),
          if (failure.kind == ScanFailureKind.locationDisabled)
            FilledButton(
                onPressed: Geolocator.openLocationSettings,
                child: const Text('Activer la localisation')),
          if (failure.kind != ScanFailureKind.configuration)
            TextButton(onPressed: onRetry, child: const Text('Réessayer')),
        ]),
      ));
}

Rect _frame(Size size) {
  final width = (size.width - 48).clamp(0.0, 420.0);
  final height = (size.height - 32).clamp(0.0, width * 1.15);
  return Rect.fromCenter(
      center: Offset(size.width / 2, size.height / 2),
      width: width,
      height: height);
}

class _ViewfinderPainter extends CustomPainter {
  const _ViewfinderPainter();
  @override
  void paint(Canvas canvas, Size size) {
    final r = _frame(size);
    final paint = Paint()
      ..color = Colors.white
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    const length = 26.0;
    for (final (point, dx, dy) in [
      (r.topLeft, 1.0, 1.0),
      (r.topRight, -1.0, 1.0),
      (r.bottomLeft, 1.0, -1.0),
      (r.bottomRight, -1.0, -1.0)
    ]) {
      canvas.drawPath(
          Path()
            ..moveTo(point.dx + length * dx, point.dy)
            ..lineTo(point.dx, point.dy)
            ..lineTo(point.dx, point.dy + length * dy),
          paint);
    }
  }

  @override
  bool shouldRepaint(_ViewfinderPainter oldDelegate) => false;
}

class _ScanLaser extends StatefulWidget {
  const _ScanLaser();
  @override
  State<_ScanLaser> createState() => _ScanLaserState();
}

class _ScanLaserState extends State<_ScanLaser>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 1600));
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.stop();
      _controller.value = .5;
    } else {
      _controller.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      LayoutBuilder(builder: (context, constraints) {
        final r = _frame(constraints.biggest);
        return AnimatedBuilder(
            animation: _controller,
            builder: (context, child) => Stack(children: [
                  Positioned(
                      left: r.left,
                      width: r.width,
                      top: r.top + r.height * _controller.value,
                      child: Container(
                          height: 2,
                          decoration: const BoxDecoration(
                              color: AppColors.primary,
                              boxShadow: [
                                BoxShadow(
                                    color: AppColors.primary,
                                    blurRadius: 16,
                                    spreadRadius: 2)
                              ]))),
                ]));
      });
}
