import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../features/map/presentation/spots_map_screen.dart';
import '../../features/profile/presentation/profile_screen.dart';
import '../../features/profile/presentation/achievements_screen.dart';
import '../../features/paddock/presentation/paddock_screen.dart';
import '../../features/paddock/presentation/car_detail_screen.dart';
import '../../features/scanner/data/scanner_workflow.dart';
import '../../features/scanner/presentation/scanner_screen.dart';
import '../../features/scanner/presentation/reveal_card_screen.dart';

import 'app_routes.dart';
import 'app_shell.dart';
import 'route_placeholder_screen.dart';

final appRouterProvider = Provider<GoRouter>((ref) {
  final router = createAppRouter();
  ref.onDispose(router.dispose);
  return router;
});

GoRouter createAppRouter({String initialLocation = AppRoutes.paddock}) {
  final rootNavigatorKey = GlobalKey<NavigatorState>();
  return GoRouter(
    navigatorKey: rootNavigatorKey,
    initialLocation: initialLocation,
    errorBuilder: (context, state) => const RoutePlaceholderScreen(
      title: 'Hors-piste',
      headline: 'Cette route est introuvable.',
      description: 'Revenez au Paddock pour poursuivre votre exploration.',
      icon: LucideIcons.navigation,
      canGoBack: true,
    ),
    routes: [
      GoRoute(path: '/', redirect: (context, state) => AppRoutes.paddock),
      ShellRoute(
        builder: (context, state, child) =>
            AppShell(location: state.uri.path, child: child),
        routes: [
          GoRoute(
            path: AppRoutes.paddock,
            builder: (context, state) => const PaddockScreen(),
            routes: [
              GoRoute(
                path: 'car/:carId',
                builder: (context, state) => CarDetailScreen(
                  key: ValueKey(state.pathParameters['carId']),
                  carId: state.pathParameters['carId']!,
                ),
              ),
            ],
          ),
          GoRoute(
            path: AppRoutes.map,
            builder: (context, state) => const SpotsMapScreen(),
          ),
          GoRoute(
            path: AppRoutes.achievements,
            builder: (context, state) => const AchievementsScreen(),
          ),
          GoRoute(
            path: AppRoutes.profile,
            builder: (context, state) => const ProfileScreen(),
          ),
        ],
      ),
      // Capture and reveal cover the shell; pop restores the previous tab.
      GoRoute(
        path: AppRoutes.scanner,
        parentNavigatorKey: rootNavigatorKey,
        builder: (context, state) => const ScannerScreen(),
        routes: [
          GoRoute(
            path: 'reveal',
            builder: (context, state) => RevealCardScreen(
              outcome: state.extra is ScanOutcome
                  ? state.extra as ScanOutcome
                  : null,
            ),
          ),
        ],
      ),
    ],
  );
}
