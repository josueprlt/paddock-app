import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons/lucide_icons.dart';
import '../../../core/router/app_routes.dart';
import '../../../core/theme/app_colors.dart';
import '../../paddock/providers/paddock_provider.dart';
import '../../paddock/presentation/widgets/collection_state.dart';
import 'widgets/badge_card.dart';
import 'service_settings_screen.dart';
import 'widgets/profile_parts.dart';

class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(paddockProvider);
    final data = state.valueOrNull;
    Future<void> refresh() async {
      try {
        await ref.read(paddockProvider.notifier).refresh();
      } catch (_) {/* Display provider error. */}
    }

    return Scaffold(
        appBar: AppBar(title: const Text('Mon profil'), actions: [
          IconButton(
              tooltip: 'IA et carte',
              icon: const Icon(Icons.settings_outlined),
              onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                      builder: (_) => const ServiceSettingsScreen()))),
        ]),
        body: SafeArea(
            top: false,
            bottom: false,
            child: Center(
                child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 700),
                    child: RefreshIndicator(
                        onRefresh: refresh,
                        child: SingleChildScrollView(
                            physics: const AlwaysScrollableScrollPhysics(),
                            padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
                            child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Row(children: [
                                    const CircleAvatar(
                                        radius: 28,
                                        backgroundColor:
                                            AppColors.surfaceRaised,
                                        child: Icon(LucideIcons.user,
                                            color: AppColors.primary,
                                            size: 28)),
                                    const SizedBox(width: 16),
                                    Expanded(
                                        child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                          Text('Votre carnet automobile',
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .titleLarge),
                                          const SizedBox(height: 4),
                                          Text(
                                              'Une passion, rencontre après rencontre.',
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .bodySmall),
                                        ]))
                                  ]),
                                  const SizedBox(height: 24),
                                  if (state.hasError)
                                    CollectionError(onRetry: refresh),
                                  if (state.isLoading)
                                    const LinearProgressIndicator(),
                                  if (data != null) ...[
                                    LevelPanel(snapshot: data),
                                    const SizedBox(height: 24),
                                    Text('STATISTIQUES GLOBALES',
                                        style: Theme.of(context)
                                            .textTheme
                                            .labelMedium
                                            ?.copyWith(
                                                color:
                                                    AppColors.textSecondary)),
                                    const SizedBox(height: 12),
                                    LayoutBuilder(
                                        builder: (context, constraints) {
                                      final count = constraints.maxWidth <
                                                  330 ||
                                              MediaQuery.textScalerOf(context)
                                                      .scale(16) >
                                                  22
                                          ? 1
                                          : 3;
                                      final width = (constraints.maxWidth -
                                              (count - 1) * 10) /
                                          count;
                                      return Wrap(
                                          spacing: 10,
                                          runSpacing: 10,
                                          children: [
                                            for (final item in {
                                              'Modèles': '${data.totalCars}',
                                              'Spots totaux':
                                                  '${data.totalSpots}',
                                              'Top marque': data.topBrand ?? '—'
                                            }.entries)
                                              SizedBox(
                                                  width: width,
                                                  child: ProfileStatistic(
                                                      label: item.key,
                                                      value: item.value)),
                                          ]);
                                    }),
                                    const SizedBox(height: 14),
                                    RarityPanel(snapshot: data),
                                    const SizedBox(height: 24),
                                    Wrap(
                                        alignment: WrapAlignment.spaceBetween,
                                        crossAxisAlignment:
                                            WrapCrossAlignment.center,
                                        spacing: 8,
                                        children: [
                                          Text('SUCCÈS & COLLECTIONS',
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .labelMedium
                                                  ?.copyWith(
                                                      color: AppColors
                                                          .textSecondary)),
                                          Text(
                                              '${data.badges.where((b) => b.isUnlocked).length} / ${data.badges.length} débloqués',
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .bodySmall),
                                        ]),
                                    const SizedBox(height: 14),
                                    BadgeGrid(badges: data.badges),
                                    const SizedBox(height: 16),
                                    OutlinedButton(
                                        onPressed: () =>
                                            context.go(AppRoutes.achievements),
                                        child: const Text('Tous les succès')),
                                    if (data.cars.isEmpty) ...[
                                      const SizedBox(height: 12),
                                      FilledButton.icon(
                                          onPressed: () =>
                                              context.push(AppRoutes.scanner),
                                          icon: const Icon(LucideIcons.camera),
                                          label: const Text(
                                              'Photographier ma première voiture'))
                                    ],
                                  ],
                                ])))))));
  }
}
