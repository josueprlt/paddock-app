import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:paddock/app.dart';
import 'package:paddock/core/router/app_router.dart';
import 'package:paddock/core/router/app_routes.dart';
import 'package:paddock/features/paddock/domain/car_card_model.dart';
import 'package:paddock/features/paddock/domain/paddock_snapshot.dart';
import 'package:paddock/features/paddock/domain/spot_model.dart';
import 'package:paddock/features/paddock/providers/paddock_provider.dart';
import 'package:paddock/features/paddock/providers/car_actions_provider.dart';
import 'package:paddock/features/paddock/presentation/widgets/car_card_widget.dart';
import 'package:paddock/features/profile/domain/user_stats_model.dart';
import 'support/scanner_fakes.dart';

PaddockSnapshot collection() {
  final first = fixtureOutcome().saved!.car;
  final second = CarCardModel(
      id: 'skyline',
      brand: 'Nissan',
      model: 'Skyline GT-R',
      rarity: CarRarity.epic,
      tags: ['JDM'],
      imagePath: '/missing.jpg',
      firstSeenAt: scanTime,
      lastSeenAt: scanTime);
  return PaddockSnapshot(
      cars: [first, second],
      userStats: UserStatsModel(totalXp: 1400),
      spots: [
        for (var i = 0; i < 5; i++)
          SpotModel(
              id: 'spot-$i',
              carId: first.id,
              latitude: 43.73 + i / 1000,
              longitude: 7.42,
              spottedAt: scanTime.add(Duration(days: i)))
      ]);
}

class MemoryCollection extends PaddockNotifier {
  MemoryCollection(this.snapshot, {this.failLoad = false});
  PaddockSnapshot snapshot;
  bool failLoad, failRefresh = false;
  @override
  Future<PaddockSnapshot> build() async {
    if (failLoad) throw StateError('disk');
    return snapshot;
  }

  @override
  Future<void> refresh() async {
    if (failRefresh) {
      state =
          AsyncError<PaddockSnapshot>(StateError('disk'), StackTrace.current)
              .copyWithPrevious(state);
    } else {
      failLoad = false;
      state = AsyncData(snapshot);
    }
  }

  void remove(String id) {
    snapshot = PaddockSnapshot(
        cars: snapshot.cars.where((c) => c.id != id).toList(),
        spots: snapshot.spots.where((s) => s.carId != id).toList(),
        userStats: snapshot.userStats);
    state = AsyncData(snapshot);
  }
}

Future<void> pumpCollection(WidgetTester tester, MemoryCollection data,
    {String route = AppRoutes.paddock,
    Future<void> Function(String)? delete}) async {
  final router = createAppRouter(initialLocation: route);
  addTearDown(router.dispose);
  await tester.pumpWidget(ProviderScope(overrides: [
    appRouterProvider.overrideWithValue(router),
    paddockProvider.overrideWith(() => data),
    if (delete != null) deleteCollectedCarProvider.overrideWithValue(delete),
  ], child: const PaddockApp()));
  await tester.runAsync(() => GoogleFonts.pendingFonts());
  await tester.pumpAndSettle();
}

Future<void> openFirstCar(WidgetTester tester) async {
  final finder = find.byKey(const ValueKey('car-car'));
  await tester.scrollUntilVisible(finder, 150,
      scrollable: find
          .descendant(
              of: find.byType(CustomScrollView),
              matching: find.byType(Scrollable))
          .first);
  await tester.pumpAndSettle();
  await tester.tapAt(tester.getTopLeft(finder) + const Offset(40, 40));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('search and rarity combine; reset restores real cards',
      (tester) async {
    await pumpCollection(tester, MemoryCollection(collection()));
    expect(find.byType(CarCardWidget), findsNWidgets(2));
    expect(find.text('NIV. 3'), findsOneWidget);
    expect(find.text('400 / 500 XP vers le niveau 4'), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('paddock-search')), 'JDM');
    await tester.pumpAndSettle();
    expect(find.byType(CarCardWidget), findsOneWidget);
    expect(find.text('Skyline GT-R'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('filter-legendary')));
    await tester.pumpAndSettle();
    expect(find.text('Aucune voiture trouvée'), findsOneWidget);
    await tester.ensureVisible(find.text('Réinitialiser les filtres'));
    await tester.tap(find.text('Réinitialiser les filtres'));
    await tester.pumpAndSettle();
    expect(find.byType(CarCardWidget), findsNWidgets(2));
  });
  testWidgets('card opens details, photo zoom closes, history is newest first',
      (tester) async {
    await pumpCollection(tester, MemoryCollection(collection()));
    await openFirstCar(tester);
    await tester.pumpAndSettle();
    expect(find.text('Détail de la carte'), findsOneWidget);
    await tester.tap(find.byTooltip('Agrandir la photo'));
    await tester.pumpAndSettle();
    expect(find.byType(InteractiveViewer), findsOneWidget);
    await tester.tap(find.byTooltip('Fermer la photo'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('HISTORIQUE DES RENCONTRES'));
    await tester.pumpAndSettle();
    final keys = tester
        .widgetList<ListTile>(find.byType(ListTile))
        .map((w) => w.key)
        .toList();
    expect(keys, [
      const ValueKey('spot-spot-4'),
      const ValueKey('spot-spot-3'),
      const ValueKey('spot-spot-2')
    ]);
    await tester.ensureVisible(find.text('Voir les 5 rencontres'));
    await tester.tap(find.text('Voir les 5 rencontres'));
    await tester.pumpAndSettle();
    expect(find.byType(ListTile), findsNWidgets(5));
    await tester.tap(find.byTooltip('Retour'));
    await tester.pumpAndSettle();
    expect(find.text('Mon Paddock'), findsOneWidget);
  });
  testWidgets(
      'delete requires confirmation; failure retains card, retry succeeds',
      (tester) async {
    final data = MemoryCollection(collection());
    var calls = 0;
    await pumpCollection(tester, data, route: AppRoutes.carDetail('car'),
        delete: (id) async {
      if (++calls == 1) throw StateError('write');
      data.remove(id);
    });
    Future<void> request() async {
      await tester.ensureVisible(find.byKey(const ValueKey('delete-car')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('delete-car')));
      await tester.pumpAndSettle();
    }

    await request();
    await tester.tap(find.text('Annuler'));
    await tester.pumpAndSettle();
    expect(calls, 0);
    await request();
    await tester.tap(find.text('Supprimer'));
    await tester.pumpAndSettle();
    expect(find.textContaining('La suppression a échoué'), findsOneWidget);
    expect(data.snapshot.cars, hasLength(2));
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    await request();
    await tester.tap(find.text('Supprimer'));
    await tester.pumpAndSettle();
    expect(find.text('Mon Paddock'), findsOneWidget);
    expect(data.snapshot.cars, hasLength(1));
    expect(data.snapshot.spots, isEmpty);
    expect(data.snapshot.userStats.totalXp, 1400);
  });
  testWidgets('initial error retries and refresh failure keeps loaded cards',
      (tester) async {
    final data = MemoryCollection(collection(), failLoad: true);
    await pumpCollection(tester, data);
    expect(find.text('Impossible d’actualiser la collection.'), findsOneWidget);
    await tester.tap(find.text('Réessayer'));
    await tester.pumpAndSettle();
    expect(find.byType(CarCardWidget), findsNWidgets(2));
    data.failRefresh = true;
    await data.refresh();
    await tester.pumpAndSettle();
    expect(find.byType(CarCardWidget), findsNWidgets(2));
    expect(find.text('Impossible d’actualiser la collection.'), findsOneWidget);
  });
  for (final size in [const Size(320, 568), const Size(740, 360)]) {
    testWidgets('gallery and detail at $size with 200 percent text',
        (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await pumpCollection(tester, MemoryCollection(collection()));

      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await openFirstCar(tester);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const ValueKey('delete-car')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }
}
