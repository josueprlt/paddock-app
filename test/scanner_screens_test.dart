import 'support/collection_fakes.dart';
import 'package:paddock/features/paddock/providers/paddock_provider.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:paddock/app.dart';
import 'package:paddock/core/router/app_router.dart';
import 'package:paddock/core/router/app_routes.dart';
import 'package:paddock/core/theme/app_theme.dart';
import 'package:paddock/features/scanner/data/scanner_camera.dart';
import 'package:paddock/features/scanner/data/spot_location_service.dart';
import 'package:paddock/features/scanner/data/scanner_workflow.dart';
import 'package:paddock/features/scanner/domain/car_analysis_result.dart';
import 'package:paddock/features/scanner/domain/scan_failure.dart';
import 'package:paddock/features/scanner/presentation/reveal_card_screen.dart';
import 'package:paddock/features/scanner/providers/scanner_provider.dart';
import 'support/scanner_fakes.dart';

Future<void> loadFonts(WidgetTester tester) async {
  await tester.runAsync(() => GoogleFonts.pendingFonts());
  await tester.pump();
}

Future<void> pumpScanner(WidgetTester tester, MemoryScanHarness harness,
    ScannerCamera Function() cameras,
    {bool settle = true, String route = AppRoutes.scanner}) async {
  final router = createAppRouter(initialLocation: route);
  addTearDown(router.dispose);
  await tester.pumpWidget(ProviderScope(overrides: [
    appRouterProvider.overrideWithValue(router),
    paddockProvider.overrideWith(EmptyPaddockNotifier.new),
    carAnalyzerProvider.overrideWithValue(harness.analyzer),
    scannerCameraFactoryProvider.overrideWithValue(cameras),
    scannerWorkflowProvider.overrideWithValue(harness.workflow),
  ], child: const PaddockApp()));
  await loadFonts(tester);
  if (settle) await tester.pumpAndSettle();
}

Future<void> pumpReveal(WidgetTester tester, MemoryScanHarness harness,
    ScanOutcome? outcome) async {
  await tester.pumpWidget(ProviderScope(
      overrides: [scannerWorkflowProvider.overrideWithValue(harness.workflow)],
      child: MaterialApp(
          theme: AppTheme.dark, home: RevealCardScreen(outcome: outcome))));
  await loadFonts(tester);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('photo freezes before GPS and stays frozen during analysis',
      (tester) async {
    final harness = MemoryScanHarness();
    final position = Completer<SpotLocation>();
    final analysis = Completer<CarAnalysisResult>();
    harness.location.response = position;
    harness.analyzer.respond = () => analysis.future;
    final camera = FakeCamera();
    await pumpScanner(tester, harness, () => camera);
    await tester.tap(find.byKey(const ValueKey('capture-car')));
    await tester.pump();
    expect(camera.captures, 1);
    expect(harness.location.calls, 1);
    expect(harness.analyzer.calls, 0);
    expect(find.byKey(const ValueKey('captured-photo')), findsOneWidget);
    expect(find.byKey(const ValueKey('fake-camera-preview')), findsNothing);
    expect(find.text('Recherche de votre position…'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('capture-car')));
    expect(camera.captures, 1);
    position.complete(const SpotLocation(43.7384, 7.4246));
    await tester.pump();
    expect(find.text('Identification du véhicule…'), findsOneWidget);
    expect(find.byKey(const ValueKey('captured-photo')), findsOneWidget);
    analysis
        .completeError(const ScanFailure(ScanFailureKind.network, 'offline'));
    await tester.pumpAndSettle();
    expect(find.text('offline'), findsOneWidget);
    expect(find.byKey(const ValueKey('captured-photo')), findsNothing);
    expect(find.byKey(const ValueKey('fake-camera-preview')), findsOneWidget);
    expect(harness.saves, 0);
    expect(harness.photos.discarded, ['/cache/live.jpg']);
    expect(tester.takeException(), isNull);
  });

  testWidgets('live shutter, flash and saved reveal form one working route',
      (tester) async {
    final harness = MemoryScanHarness();
    final camera = FakeCamera();
    await pumpScanner(tester, harness, () => camera);
    expect(find.byKey(const ValueKey('fake-camera-preview')), findsOneWidget);
    await tester.tap(find.byTooltip('Activer le flash'));
    await tester.pumpAndSettle();
    expect(camera.flash, isTrue);
    await tester.tap(find.byKey(const ValueKey('capture-car')));
    await tester.pumpAndSettle();
    expect(find.text('Carte révélée'), findsOneWidget);
    expect(find.text('+1000 XP'), findsOneWidget);
    expect(find.text('Chasseur de Légendes'), findsOneWidget);
    expect(harness.saves, 1);
    expect(camera.captures, 1);
    expect(camera.disposed, isTrue);
    await tester.ensureVisible(find.text('Retour au Paddock'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Retour au Paddock'));
    await tester.pumpAndSettle();
    expect(find.text('Mon Paddock'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('closing during analysis cancels persistence and cleans capture',
      (tester) async {
    final harness = MemoryScanHarness();
    final response = Completer<CarAnalysisResult>();
    harness.analyzer.respond = () => response.future;
    await pumpScanner(tester, harness, FakeCamera.new);
    await tester.tap(find.byKey(const ValueKey('capture-car')));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Identification du véhicule…'), findsOneWidget);
    await tester.tap(find.byTooltip('Retour'));
    await tester.pumpAndSettle();
    response.complete(acceptedAnalysis());
    await tester.pumpAndSettle();
    expect(harness.saves, 0);
    expect(harness.photos.deleted, ['/app/photos/new-1.jpg']);
    expect(find.text('Mon Paddock'), findsOneWidget);
  });

  testWidgets(
      'camera initialization interrupted by background is released before reopening',
      (tester) async {
    final harness = MemoryScanHarness();
    final first = FakeCamera()..initialization = Completer<void>();
    final second = FakeCamera();
    var created = 0;
    await pumpScanner(tester, harness, () => ++created == 1 ? first : second,
        settle: false);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    first.initialization!.complete();
    await tester.pumpAndSettle();
    expect(first.disposed, isTrue);
    expect(second.initialized, isTrue);
    expect(created, 2);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
    expect(second.disposed, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('denied camera shows settings and can retry initialization',
      (tester) async {
    final first = FakeCamera()
      ..error = const ScanFailure(
          ScanFailureKind.permissionForever, 'Caméra refusée');
    var created = 0;
    await pumpScanner(tester, MemoryScanHarness(),
        () => ++created == 1 ? first : FakeCamera());
    expect(find.text('Ouvrir les réglages'), findsOneWidget);
    await tester.tap(find.text('Réessayer'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('fake-camera-preview')), findsOneWidget);
  });

  testWidgets(
      'duplicate choice displays both photos and replaces without another save',
      (tester) async {
    final harness = MemoryScanHarness();
    final outcome = fixtureOutcome(duplicate: true);
    harness.snapshot = outcome.saved!.snapshot;
    await pumpReveal(tester, harness, outcome);
    expect(find.text('Photo actuelle'), findsOneWidget);
    expect(find.text('Nouvelle photo'), findsOneWidget);
    expect(find.text('Déjà repérée ici récemment (0 XP)'), findsOneWidget);
    await tester.ensureVisible(find.byKey(const ValueKey('use-new-photo')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('use-new-photo')));
    await tester.pumpAndSettle();
    expect(find.text('Nouvelle photo enregistrée.'), findsOneWidget);
    expect(find.byKey(const ValueKey('use-new-photo')), findsNothing);
    expect(harness.replacements, 1);
    expect(harness.saves, 0);
  });

  testWidgets('failed photo choice keeps retry controls and old photo',
      (tester) async {
    final harness = MemoryScanHarness()..replacementError = StateError('disk');
    final outcome = fixtureOutcome(duplicate: true);
    harness.snapshot = outcome.saved!.snapshot;
    await pumpReveal(tester, harness, outcome);
    await tester.ensureVisible(find.byKey(const ValueKey('use-new-photo')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('use-new-photo')));
    await tester.pumpAndSettle();
    expect(find.textContaining('L’ancienne est conservée'), findsOneWidget);
    expect(outcome.needsPhotoChoice, isTrue);
    expect(harness.photos.deleted, isEmpty);
    await tester.ensureVisible(find.byKey(const ValueKey('keep-old-photo')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('keep-old-photo')));
    await tester.pumpAndSettle();
    expect(find.text('Photo actuelle conservée.'), findsOneWidget);
  });

  testWidgets('anti-cheat rejection displays reason with no reward',
      (tester) async {
    final harness = MemoryScanHarness()..analyzer.result = rejectedAnalysis();
    await pumpScanner(tester, harness, FakeCamera.new);
    await tester.tap(find.byKey(const ValueKey('capture-car')));
    await tester.pumpAndSettle();
    expect(find.text('Ce spot ne compte pas.'), findsOneWidget);
    expect(find.text(rejectedAnalysis().rejectionReason!), findsOneWidget);
    expect(harness.saves, 0);
    expect(find.text('+1000 XP'), findsNothing);
  });

  testWidgets(
      'reveal deep link without capture offers scanner instead of a fake card',
      (tester) async {
    await pumpScanner(tester, MemoryScanHarness(), FakeCamera.new,
        route: AppRoutes.reveal);
    expect(find.text('Une découverte vous attend.'), findsOneWidget);
    await tester.tap(find.text('Ouvrir le scanner'));
    await tester.pumpAndSettle();
    expect(find.text('Scanner'), findsOneWidget);
  });

  for (final size in [const Size(320, 568), const Size(740, 360)]) {
    testWidgets('scanner and reveal fit $size with large text', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final harness = MemoryScanHarness();
      await pumpScanner(tester, harness, FakeCamera.new);
      expect(tester.takeException(), isNull);
      await tester.ensureVisible(find.byKey(const ValueKey('capture-car')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('capture-car')));
      await tester.pumpAndSettle();
      expect(find.text('Carte révélée'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
