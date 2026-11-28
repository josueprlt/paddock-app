import 'support/collection_fakes.dart';
import 'package:paddock/features/paddock/providers/paddock_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:paddock/app.dart';
import 'package:paddock/core/router/app_router.dart';
import 'package:paddock/core/router/app_routes.dart';
import 'package:paddock/core/router/app_shell.dart';

Future<void> pumpApp(WidgetTester tester,
    {String initialLocation = AppRoutes.paddock}) async {
  final router = createAppRouter(initialLocation: initialLocation);
  addTearDown(router.dispose);
  await tester.pumpWidget(ProviderScope(
    overrides: [
      appRouterProvider.overrideWithValue(router),
      paddockProvider.overrideWith(EmptyPaddockNotifier.new)
    ],
    child: const PaddockApp(),
  ));
  await tester.runAsync(() => GoogleFonts.pendingFonts());
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('tabs navigate and scanner returns to the previous tab',
      (tester) async {
    await pumpApp(tester);
    expect(find.text('Mon Paddock'), findsOneWidget);
    expect(find.text('Ouvrir le scanner'), findsOneWidget);
    for (final destination in {
      'Carte': 'Carte des spots',
      'Succès': 'Succès & collections',
      'Profil': 'Mon profil',
    }.entries) {
      await tester.tap(find.byKey(ValueKey('nav-${destination.key}')));
      await tester.pumpAndSettle();
      expect(find.text(destination.value), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('open-scanner')));
      await tester.pumpAndSettle();
      expect(find.text('Scanner'), findsOneWidget);
      expect(find.byKey(const ValueKey('open-scanner')), findsNothing);
      await tester.tap(find.byTooltip('Retour'));
      await tester.pumpAndSettle();
      expect(find.text(destination.value), findsOneWidget);
    }
    await tester.tap(find.byKey(const ValueKey('nav-Paddock')));
    await tester.pumpAndSettle();
    expect(find.text('Mon Paddock'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('car deep link keeps shell and returns to paddock',
      (tester) async {
    await pumpApp(tester, initialLocation: AppRoutes.carDetail('test-id'));
    expect(find.text('Détail de la carte'), findsOneWidget);
    expect(find.byType(AppShell), findsOneWidget);
    await tester.tap(find.byTooltip('Retour'));
    await tester.pumpAndSettle();
    expect(find.text('Mon Paddock'), findsOneWidget);
  });

  testWidgets('unknown route provides a working return action', (tester) async {
    await pumpApp(tester, initialLocation: '/unknown');
    expect(find.text('Hors-piste'), findsOneWidget);
    await tester.tap(find.byTooltip('Retour'));
    await tester.pumpAndSettle();
    expect(find.text('Mon Paddock'), findsOneWidget);
  });

  testWidgets('small screens with large text remain scrollable',
      (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await pumpApp(tester);
    expect(tester.takeException(), isNull);
    await tester.scrollUntilVisible(find.text('Ouvrir le scanner'), 150,
        scrollable: find
            .descendant(
                of: find.byType(CustomScrollView),
                matching: find.byType(Scrollable))
            .first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ouvrir le scanner'));
    await tester.pumpAndSettle();
    expect(find.text('Scanner'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
