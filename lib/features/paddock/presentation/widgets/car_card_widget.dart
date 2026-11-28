import 'dart:io';
import 'package:flutter/material.dart';
import 'package:lucide_icons/lucide_icons.dart';
import '../../../../core/theme/app_colors.dart';
import '../../domain/car_card_model.dart';

Color rarityColor(CarRarity rarity) => switch (rarity) {
      CarRarity.common => AppColors.common,
      CarRarity.rare => AppColors.rare,
      CarRarity.epic => AppColors.epic,
      CarRarity.legendary => AppColors.legendary,
    };

class CarPhoto extends StatelessWidget {
  const CarPhoto({required this.path, this.fit = BoxFit.cover, super.key});
  final String path;
  final BoxFit fit;
  @override
  Widget build(BuildContext context) => Image.file(File(path),
      fit: fit,
      errorBuilder: (context, error, stack) => const ColoredBox(
          color: AppColors.surface,
          child: Center(
              child: Icon(LucideIcons.imageOff,
                  size: 32, color: AppColors.textSecondary))));
}

/// The same 3:4 collectible is used in the gallery, detail and reveal.
class CarCardWidget extends StatelessWidget {
  const CarCardWidget({required this.car, this.onTap, super.key});
  final CarCardModel car;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    final accent = rarityColor(car.rarity);
    return Semantics(
      button: onTap != null,
      onTap: onTap,
      label:
          '${car.brand} ${car.model}, ${car.rarity.label}, vue ${car.timesSeen} fois',
      child: AspectRatio(
          aspectRatio: 3 / 4,
          child: LayoutBuilder(builder: (context, constraints) {
            final compact = constraints.maxWidth < 240;
            final inset = compact ? 10.0 : 20.0;
            final text = Theme.of(context).textTheme;
            return Container(
              decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: accent, width: 1.5),
                  boxShadow: [
                    BoxShadow(
                        color: accent.withValues(alpha: .12), blurRadius: 16)
                  ]),
              child: ClipRRect(
                  borderRadius: BorderRadius.circular(14.5),
                  child: Stack(fit: StackFit.expand, children: [
                    CarPhoto(path: car.imagePath),
                    const DecoratedBox(
                        decoration: BoxDecoration(
                            gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [
                          Color(0x22000000),
                          Color(0x00000000),
                          Color(0xF5000000)
                        ],
                                stops: [
                          0,
                          .35,
                          1
                        ]))),
                    Positioned(
                      top: inset,
                      right: inset,
                      left: inset,
                      child: Align(
                          alignment: Alignment.topRight,
                          child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 9, vertical: 5),
                                  decoration: BoxDecoration(
                                      color: AppColors.background,
                                      borderRadius: BorderRadius.circular(20),
                                      border: Border.all(color: accent)),
                                  child: Text(
                                      '★ ${car.rarity.label.toUpperCase()}',
                                      style: text.labelSmall?.copyWith(
                                          color: accent,
                                          fontSize: compact ? 9 : 12))))),
                    ),
                    Positioned(
                        left: inset,
                        right: inset,
                        bottom: inset,
                        child: ExcludeSemantics(
                            child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                              Text(car.brand.toUpperCase(),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: text.labelSmall?.copyWith(
                                      color: AppColors.textSecondary)),
                              const SizedBox(height: 3),
                              Text(car.model,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: compact
                                      ? text.titleMedium
                                      : text.headlineMedium),
                              const SizedBox(height: 6),
                              Text(
                                  [
                                    if (car.generation?.isNotEmpty == true)
                                      car.generation!,
                                    if (car.estimatedHp != null)
                                      '${car.estimatedHp} ch'
                                  ].join(' • '),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: text.bodySmall
                                      ?.copyWith(fontSize: compact ? 10 : 12)),
                              const SizedBox(height: 5),
                              Text('${car.timesSeen}×',
                                  style:
                                      text.labelSmall?.copyWith(color: accent)),
                            ]))),
                    if (onTap != null)
                      Material(
                          color: Colors.transparent,
                          child: InkWell(
                              onTap: onTap, excludeFromSemantics: true)),
                  ])),
            );
          })),
    );
  }
}
