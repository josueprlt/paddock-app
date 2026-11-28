import 'package:flutter/material.dart';
import 'package:lucide_icons/lucide_icons.dart';
import '../../../../core/theme/app_colors.dart';
import '../../domain/badge_model.dart';

IconData badgeIcon(String id) => switch (id) {
      'jdm_lover' => LucideIcons.flame,
      'italian_stable' => LucideIcons.flag,
      'electric' => LucideIcons.zap,
      'legend_hunter' => LucideIcons.star,
      'collector' => LucideIcons.layers,
      _ => LucideIcons.compass,
    };

class BadgeCard extends StatelessWidget {
  const BadgeCard({required this.badge, this.compact = false, super.key});
  final BadgeModel badge;
  final bool compact;
  @override
  Widget build(BuildContext context) {
    final color = badge.isUnlocked
        ? AppColors.success
        : badge.id == 'legend_hunter'
            ? AppColors.legendary
            : AppColors.primary;
    final text = Theme.of(context).textTheme;
    final icon = Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
            color: AppColors.surfaceRaised,
            shape: BoxShape.circle,
            border: Border.all(color: color.withValues(alpha: .5))),
        child: Icon(badgeIcon(badge.id), color: color, size: 22));
    final status = Text(
        badge.isUnlocked ? 'OBTENU' : '${(badge.progress * 100).round()} %',
        style: text.labelSmall?.copyWith(
            color: badge.isUnlocked
                ? AppColors.success
                : AppColors.textSecondary));
    final progress = LinearProgressIndicator(
        value: badge.progress,
        color: color,
        borderRadius: BorderRadius.circular(6),
        semanticsLabel: badge.name,
        semanticsValue: '${(badge.progress * 100).round()} %');
    final count = Text(
        '${badge.current.clamp(0, badge.target)} / ${badge.target}',
        style: text.labelMedium?.copyWith(color: color));
    return Semantics(
        label:
            '${badge.name}, ${badge.isUnlocked ? 'obtenu' : 'en cours'}, ${badge.current} sur ${badge.target}',
        child: Card(
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: BorderSide(
                    color: badge.isUnlocked
                        ? AppColors.success
                        : AppColors.border)),
            child: Padding(
                padding: const EdgeInsets.all(16),
                child: LayoutBuilder(builder: (context, constraints) {
                  if (compact &&
                      constraints.maxWidth >= 290 &&
                      MediaQuery.textScalerOf(context).scale(16) <= 22) {
                    return Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          icon,
                          const SizedBox(width: 16),
                          Expanded(
                              child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                Wrap(
                                    spacing: 10,
                                    runSpacing: 6,
                                    crossAxisAlignment:
                                        WrapCrossAlignment.center,
                                    children: [
                                      Text(badge.name, style: text.titleMedium),
                                      status
                                    ]),
                                const SizedBox(height: 8),
                                Text(badge.description, style: text.bodySmall),
                                const SizedBox(height: 12),
                                Row(children: [
                                  Expanded(child: progress),
                                  const SizedBox(width: 10),
                                  count
                                ]),
                              ]))
                        ]);
                  }
                  return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                            spacing: 14,
                            runSpacing: 8,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [icon, status]),
                        const SizedBox(height: 16),
                        Text(badge.name, style: text.titleMedium),
                        const SizedBox(height: 6),
                        Text(badge.description, style: text.bodySmall),
                        const SizedBox(height: 16),
                        count,
                        const SizedBox(height: 7),
                        progress,
                      ]);
                }))));
  }
}

class BadgeGrid extends StatelessWidget {
  const BadgeGrid({required this.badges, super.key});
  final List<BadgeModel> badges;
  @override
  Widget build(BuildContext context) =>
      LayoutBuilder(builder: (context, constraints) {
        final single = constraints.maxWidth < 330 ||
            MediaQuery.textScalerOf(context).scale(16) > 22;
        final width =
            single ? constraints.maxWidth : (constraints.maxWidth - 12) / 2;
        return Wrap(spacing: 12, runSpacing: 12, children: [
          for (final badge in badges)
            SizedBox(
                width: width,
                child:
                    BadgeCard(key: ValueKey('badge-${badge.id}'), badge: badge))
        ]);
      });
}
