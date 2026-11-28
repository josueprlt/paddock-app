import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons/lucide_icons.dart';
import '../../../core/theme/app_colors.dart';
import '../../paddock/providers/paddock_provider.dart';
import '../../paddock/presentation/widgets/collection_state.dart';
import 'widgets/badge_card.dart';

enum AchievementFilter { all, unlocked, inProgress }

final achievementFilterProvider =
    StateProvider<AchievementFilter>((ref) => AchievementFilter.all);

class AchievementsScreen extends ConsumerWidget {
  const AchievementsScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(badgesProvider);
    final badges = state.valueOrNull;
    final filter = ref.watch(achievementFilterProvider);
    final unlocked = badges?.where((b) => b.isUnlocked).length ?? 0;
    final total = badges?.length ?? 0;
    final shown = badges
            ?.where((b) => switch (filter) {
                  AchievementFilter.all => true,
                  AchievementFilter.unlocked => b.isUnlocked,
                  AchievementFilter.inProgress => !b.isUnlocked,
                })
            .toList() ??
        [];
    Future<void> refresh() async {
      try {
        await ref.read(paddockProvider.notifier).refresh();
      } catch (_) {/* Display provider error. */}
    }

    return Scaffold(
        appBar: AppBar(title: const Text('Succès & collections')),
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
                                  if (state.hasError)
                                    CollectionError(onRetry: refresh),
                                  if (state.isLoading)
                                    const LinearProgressIndicator(),
                                  if (badges != null) ...[
                                    Text('$unlocked / $total badges débloqués',
                                        style: Theme.of(context)
                                            .textTheme
                                            .titleLarge),
                                    const SizedBox(height: 12),
                                    LinearProgressIndicator(
                                        value:
                                            total == 0 ? 0 : unlocked / total,
                                        borderRadius: BorderRadius.circular(8),
                                        semanticsLabel: 'Badges débloqués',
                                        semanticsValue: '$unlocked sur $total'),
                                    const SizedBox(height: 8),
                                    Text(
                                        '${total == 0 ? 0 : (100 * unlocked / total).round()} % de la collection de succès',
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall),
                                    const SizedBox(height: 18),
                                    Wrap(spacing: 8, runSpacing: 8, children: [
                                      for (final entry in {
                                        AchievementFilter.all: 'Tous ($total)',
                                        AchievementFilter.unlocked:
                                            'Débloqués ($unlocked)',
                                        AchievementFilter.inProgress:
                                            'En cours (${total - unlocked})'
                                      }.entries)
                                        ChoiceChip(
                                            key: ValueKey(
                                                'achievements-${entry.key.name}'),
                                            label: Text(entry.value),
                                            selected: filter == entry.key,
                                            onSelected: (_) => ref
                                                .read(achievementFilterProvider
                                                    .notifier)
                                                .state = entry.key),
                                    ]),
                                    if (shown.isEmpty)
                                      CollectionMessage(
                                          icon: LucideIcons.award,
                                          title: filter ==
                                                  AchievementFilter.unlocked
                                              ? 'Le premier succès vous attend.'
                                              : 'Tous les défis sont relevés !',
                                          message: filter ==
                                                  AchievementFilter.unlocked
                                              ? 'Chaque nouvelle rencontre fait avancer votre collection.'
                                              : 'Votre collection a atteint tous les objectifs actuels.'),
                                    for (final terrain in [false, true])
                                      if (shown.any((b) =>
                                          (b.id == 'globe_trotter') ==
                                          terrain)) ...[
                                        const SizedBox(height: 24),
                                        Text(
                                            terrain
                                                ? 'EXPLOITS DE TERRAIN'
                                                : 'COLLECTIONS THÉMATIQUES',
                                            style: Theme.of(context)
                                                .textTheme
                                                .labelMedium
                                                ?.copyWith(
                                                    color: AppColors
                                                        .textSecondary)),
                                        const SizedBox(height: 12),
                                        for (final badge in shown.where((b) =>
                                            (b.id == 'globe_trotter') ==
                                            terrain))
                                          Padding(
                                              padding: const EdgeInsets.only(
                                                  bottom: 12),
                                              child: BadgeCard(
                                                  compact: true,
                                                  key: ValueKey(
                                                      'achievement-${badge.id}'),
                                                  badge: badge)),
                                      ],
                                  ],
                                ])))))));
  }
}
