import 'package:flutter/material.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../paddock/domain/paddock_snapshot.dart';
import '../../../paddock/domain/car_card_model.dart';
import '../../../paddock/presentation/widgets/car_card_widget.dart';

class LevelPanel extends StatelessWidget {
  const LevelPanel({required this.snapshot, super.key});
  final PaddockSnapshot snapshot;
  @override
  Widget build(BuildContext context) {
    final stats = snapshot.userStats;
    final text = Theme.of(context).textTheme;
    return Card(
        child: Padding(
            padding: const EdgeInsets.all(18),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Niveau ${stats.level}', style: text.titleLarge),
              const SizedBox(height: 6),
              Text('${stats.totalXp} XP accumulés', style: text.bodySmall),
              const SizedBox(height: 16),
              LinearProgressIndicator(
                  value: stats.levelProgress,
                  borderRadius: BorderRadius.circular(8),
                  semanticsLabel: 'Progression du niveau',
                  semanticsValue: '${stats.xpIntoLevel} sur 500 XP'),
              const SizedBox(height: 9),
              Text(
                  '${stats.xpIntoLevel} / 500 XP vers le niveau ${stats.level + 1}',
                  style: text.bodySmall),
            ])));
  }
}

class RarityPanel extends StatelessWidget {
  const RarityPanel({required this.snapshot, super.key});
  final PaddockSnapshot snapshot;
  @override
  Widget build(BuildContext context) {
    final counts = snapshot.rarityCounts;
    const order = [
      CarRarity.legendary,
      CarRarity.epic,
      CarRarity.rare,
      CarRarity.common
    ];
    return Card(
        child: Padding(
            padding: const EdgeInsets.all(18),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Répartition par rareté',
                  style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 16),
              Semantics(
                  label: '${snapshot.totalCars} modèles dans la collection',
                  child: ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: SizedBox(
                          height: 10,
                          child: snapshot.cars.isEmpty
                              ? const ColoredBox(color: AppColors.border)
                              : Row(children: [
                                  for (final rarity in order)
                                    if (counts[rarity]! > 0)
                                      Expanded(
                                          flex: counts[rarity]!,
                                          child: ColoredBox(
                                              color: rarityColor(rarity),
                                              child: const SizedBox.expand())),
                                ])))),
              const SizedBox(height: 14),
              for (final rarity in order)
                Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Row(children: [
                      Container(
                          width: 10,
                          height: 10,
                          decoration: BoxDecoration(
                              color: rarityColor(rarity),
                              shape: BoxShape.circle)),
                      const SizedBox(width: 10),
                      Expanded(child: Text(rarity.label)),
                      const SizedBox(width: 12),
                      Text('${counts[rarity]}',
                          key: ValueKey('count-${rarity.name}'),
                          style: Theme.of(context).textTheme.titleSmall),
                    ])),
            ])));
  }
}

class ProfileStatistic extends StatelessWidget {
  const ProfileStatistic({required this.label, required this.value, super.key});
  final String label, value;
  @override
  Widget build(BuildContext context) => Card(
      child: Padding(
          padding: const EdgeInsets.all(14),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: 8),
            Text(value, style: Theme.of(context).textTheme.titleLarge),
          ])));
}
