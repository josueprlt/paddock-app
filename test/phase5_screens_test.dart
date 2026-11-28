import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:paddock/app.dart';
import 'package:paddock/core/router/app_router.dart';
import 'package:paddock/core/router/app_routes.dart';
import 'package:paddock/features/map/domain/mapped_spot.dart';
import 'package:paddock/features/map/providers/map_provider.dart';
import 'package:paddock/features/paddock/domain/paddock_snapshot.dart';
import 'package:paddock/features/paddock/domain/spot_model.dart';
import 'package:paddock/features/paddock/providers/paddock_provider.dart';
import 'package:paddock/features/profile/domain/user_stats_model.dart';
import 'package:paddock/features/profile/presentation/widgets/profile_parts.dart';
import 'package:paddock/features/profile/presentation/widgets/badge_card.dart';
import 'paddock_screens_test.dart' show MemoryCollection, collection;
import 'spot_mini_map_test.dart' show LocalTiles;

class FailingTiles extends TileProvider {
  @override
  ImageProvider getImage(TileCoordinates coordinates, TileLayer options) =>
      _FailedImage();
}

class _FailedImage extends ImageProvider<_FailedImage> {
  @override
  Future<_FailedImage> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture(this);
  @override
  ImageStreamCompleter loadImage(
          _FailedImage key, ImageDecoderCallback decode) =>
      OneFrameImageStreamCompleter(
          Future<ImageInfo>.error(StateError('offline fixture')));
}

Future<void> pumpPhase5(
    WidgetTester tester, MemoryCollection data, String route,
    {String mapKey = '', TileProvider Function()? tiles}) async {
  final router = createAppRouter(initialLocation: route);
  addTearDown(router.dispose);
  await tester.pumpWidget(ProviderScope(overrides: [
    appRouterProvider.overrideWithValue(router),
    paddockProvider.overrideWith(() => data),
    mapApiKeyProvider.overrideWithValue(mapKey),
    if (tiles != null) mapTileProviderFactory.overrideWithValue(tiles),
  ], child: const PaddockApp()));
  await tester.runAsync(() => GoogleFonts.pendingFonts());
  await tester.pumpAndSettle();
}

Future<void> tapVisible(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

void main() {
  test('coincident spots remain grouped without losing cars or encounters', () {
    final original = collection();
    final extra = SpotModel(
        id: 'coincident',
        carId: 'skyline',
        latitude: original.spots.first.latitude,
        longitude: original.spots.first.longitude,
        spottedAt: original.spots.last.spottedAt.add(const Duration(days: 1)));
    final snapshot = PaddockSnapshot(
        cars: original.cars,
        spots: [...original.spots, extra],
        userStats: original.userStats);
    final mapped = mappedSpots(snapshot);
    expect(mapped.first.spot.id, 'coincident');
    final grouped = groupMapSpots(mapped);
    expect(grouped, hasLength(5));
    expect(grouped.first.map((s) => s.car.id).toSet(), {'car', 'skyline'});
    expect(grouped.expand((g) => g).length, 6);
  });
  testWidgets('profile shows real stats, XP and badges, updates after deletion',
      (tester) async {
    final data = MemoryCollection(collection());
    await pumpPhase5(tester, data, AppRoutes.profile);
    expect(find.text('Niveau 3'), findsOneWidget);
    expect(find.text('1400 XP accumulés'), findsOneWidget);
    expect(
        tester
            .widgetList<ProfileStatistic>(find.byType(ProfileStatistic))
            .map((w) => w.value),
        ['2', '5', 'Ferrari']);
    expect(find.byType(BadgeCard), findsNWidgets(6));
    expect(
        tester.widget<Text>(find.byKey(const ValueKey('count-legendary'))).data,
        '1');
    data.remove('car');
    await tester.pumpAndSettle();
    expect(
        tester
            .widgetList<ProfileStatistic>(find.byType(ProfileStatistic))
            .map((w) => w.value),
        ['1', '0', 'Nissan']);
    expect(find.text('1400 XP accumulés'), findsOneWidget);
    final badge = tester
        .widget<BadgeCard>(find.byKey(const ValueKey('badge-legend_hunter')))
        .badge;
    expect(badge.isUnlocked, isFalse);
    await tapVisible(tester, find.text('Tous les succès'));
    expect(find.text('Succès & collections'), findsOneWidget);
  });
  testWidgets('achievement filters reflect actual unlocked and ongoing goals',
      (tester) async {
    final data = MemoryCollection(collection());
    await pumpPhase5(tester, data, AppRoutes.achievements);
    expect(find.text('1 / 6 badges débloqués'), findsOneWidget);
    expect(find.byType(BadgeCard), findsNWidgets(6));
    await tapVisible(
        tester, find.byKey(const ValueKey('achievements-unlocked')));
    expect(find.byType(BadgeCard), findsOneWidget);
    expect(find.text('Chasseur de Légendes'), findsOneWidget);
    data.remove('car');
    await tester.pumpAndSettle();
    expect(find.text('Le premier succès vous attend.'), findsOneWidget);
    await tapVisible(
        tester, find.byKey(const ValueKey('achievements-inProgress')));
    expect(find.byType(BadgeCard), findsNWidgets(6));
  });
  testWidgets(
      'missing map key still exposes spots and navigates to detail then back',
      (tester) async {
    await pumpPhase5(tester, MemoryCollection(collection()), AppRoutes.map);
    expect(find.byType(FlutterMap), findsNothing);
    expect(find.text('Fond de carte indisponible'), findsOneWidget);
    await tapVisible(tester, find.byKey(const ValueKey('show-spots')));
    expect(find.text('Rencontres (5)'), findsOneWidget);
    await tapVisible(tester, find.byKey(const ValueKey('open-spot-spot-4')));
    expect(find.text('Détail de la carte'), findsOneWidget);
    await tester.tap(find.byTooltip('Retour'));
    await tester.pumpAndSettle();
    expect(find.text('Carte des spots'), findsOneWidget);
    expect(find.text('Rencontres (5)'), findsNothing);
  });
  testWidgets(
      'map renders markers and grouped preview with offline tile fixture',
      (tester) async {
    final original = collection();
    final data = MemoryCollection(PaddockSnapshot(
        cars: original.cars,
        userStats: original.userStats,
        spots: [
          original.spots.first,
          SpotModel(
              id: 'shared',
              carId: 'skyline',
              latitude: original.spots.first.latitude,
              longitude: original.spots.first.longitude,
              spottedAt:
                  original.spots.first.spottedAt.add(const Duration(days: 1)))
        ]));
    final tiles = LocalTiles();
    await pumpPhase5(tester, data, AppRoutes.map,
        mapKey: 'fixture', tiles: () => tiles);
    expect(find.byType(FlutterMap), findsOneWidget);
    final markers =
        tester.widget<MarkerLayer>(find.byType(MarkerLayer)).markers;
    expect(markers, hasLength(1));
    expect(tiles.urls, isNotEmpty);
    expect(find.text('© OpenStreetMap contributors · © CARTO'), findsOneWidget);
    await tapVisible(tester, find.byKey(const ValueKey('marker-shared')));
    expect(find.text('Rencontres (2)'), findsOneWidget);
    expect(find.text('Nissan Skyline GT-R'), findsOneWidget);
    data.remove('skyline');
    await tester.pumpAndSettle();
    expect(find.text('Rencontres (1)'), findsOneWidget);
    expect(find.text('Nissan Skyline GT-R'), findsNothing);
    await tester.tap(find.byTooltip('Fermer les rencontres'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Voir tous les spots'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
  testWidgets(
      'tile failure retries with a fresh provider and keeps encounter list usable',
      (tester) async {
    var created = 0;
    await pumpPhase5(tester, MemoryCollection(collection()), AppRoutes.map,
        mapKey: 'fixture',
        tiles: () => ++created == 1 ? FailingTiles() : LocalTiles());
    expect(
        find.text('Le fond de carte n’a pas pu être chargé.'), findsOneWidget);
    await tapVisible(tester, find.text('Réessayer la carte'));
    expect(find.byType(FlutterMap), findsOneWidget);
    expect(created, 2);
    await tapVisible(tester, find.byKey(const ValueKey('show-spots')));
    expect(find.text('Rencontres (5)'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final route in [
    AppRoutes.profile,
    AppRoutes.achievements,
    AppRoutes.map
  ]) {
    testWidgets('$route handles initial error, retries and empty collection',
        (tester) async {
      final data = MemoryCollection(
          PaddockSnapshot(cars: [], spots: [], userStats: UserStatsModel()),
          failLoad: true);
      await pumpPhase5(tester, data, route);
      expect(
          find.text('Impossible d’actualiser la collection.'), findsOneWidget);
      await tapVisible(tester, find.text('Réessayer'));
      expect(find.text('Impossible d’actualiser la collection.'), findsNothing);
      if (route == AppRoutes.map) {
        expect(find.text('Votre prochaine découverte est dehors.'),
            findsOneWidget);
      }
      if (route == AppRoutes.profile) {
        expect(find.text('Niveau 1'), findsOneWidget);
      }
      if (route == AppRoutes.achievements) {
        expect(find.text('0 / 6 badges débloqués'), findsOneWidget);
      }
      expect(tester.takeException(), isNull);
    });
    for (final size in [const Size(320, 568), const Size(740, 360)]) {
      testWidgets('$route fits $size with large text and populated data',
          (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        tester.platformDispatcher.textScaleFactorTestValue = 2;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await pumpPhase5(tester, MemoryCollection(collection()), route);
        expect(tester.takeException(), isNull);
        final end = route == AppRoutes.profile
            ? find.text('Tous les succès')
            : route == AppRoutes.achievements
                ? find.byKey(const ValueKey('achievement-globe_trotter'))
                : find.byKey(const ValueKey('show-spots'));
        await tester.ensureVisible(end);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        if (route == AppRoutes.map) {
          await tester.tap(end);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        }
      });
    }
  }
}
