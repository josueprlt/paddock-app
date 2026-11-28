import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons/lucide_icons.dart';
import '../../../paddock/providers/paddock_provider.dart';
import '../../../paddock/presentation/widgets/car_card_widget.dart';
import '../../domain/mapped_spot.dart';

class SpotPreviewSheet extends ConsumerWidget {
  const SpotPreviewSheet({this.spotIds, super.key});
  final Set<String>? spotIds;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final snapshot = ref.watch(paddockProvider).valueOrNull;
    final entries = snapshot == null
        ? <MappedSpot>[]
        : mappedSpots(snapshot)
            .where(
                (entry) => spotIds == null || spotIds!.contains(entry.spot.id))
            .toList();
    return SafeArea(
        top: false,
        child: SizedBox(
            height: MediaQuery.sizeOf(context).height * .72,
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                      padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                      child: Row(children: [
                        Expanded(
                            child: Text('Rencontres (${entries.length})',
                                style: Theme.of(context).textTheme.titleLarge)),
                        IconButton(
                            tooltip: 'Fermer les rencontres',
                            onPressed: () => Navigator.pop(context),
                            icon: const Icon(LucideIcons.x)),
                      ])),
                  Expanded(
                      child: entries.isEmpty
                          ? const Center(
                              child: Padding(
                                  padding: EdgeInsets.all(24),
                                  child: Text(
                                      'Ces rencontres ne font plus partie de votre collection.',
                                      textAlign: TextAlign.center)))
                          : ListView.separated(
                              padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                              itemCount: entries.length,
                              separatorBuilder: (_, __) =>
                                  const SizedBox(height: 12),
                              itemBuilder: (context, index) {
                                final entry = entries[index];
                                final date = entry.spot.spottedAt.toLocal();
                                String two(int n) =>
                                    n.toString().padLeft(2, '0');
                                final details = Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                          '${entry.car.brand} ${entry.car.model}',
                                          style: Theme.of(context)
                                              .textTheme
                                              .titleMedium),
                                      const SizedBox(height: 5),
                                      Text(entry.car.rarity.label,
                                          style: TextStyle(
                                              color: rarityColor(
                                                  entry.car.rarity))),
                                      const SizedBox(height: 8),
                                      Text(
                                          '${two(date.day)}/${two(date.month)}/${date.year} • ${two(date.hour)}:${two(date.minute)}',
                                          style: Theme.of(context)
                                              .textTheme
                                              .bodySmall),
                                      Text(
                                          '${entry.spot.latitude.toStringAsFixed(5)}, ${entry.spot.longitude.toStringAsFixed(5)}',
                                          style: Theme.of(context)
                                              .textTheme
                                              .bodySmall),
                                    ]);
                                return Card(
                                    child: Padding(
                                        padding: const EdgeInsets.all(14),
                                        child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.stretch,
                                            children: [
                                              LayoutBuilder(builder:
                                                  (context, constraints) {
                                                final photo = ClipRRect(
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                            10),
                                                    child: SizedBox(
                                                        width: 88,
                                                        height: 112,
                                                        child: CarPhoto(
                                                            path: entry.car
                                                                .imagePath)));
                                                if (constraints.maxWidth <
                                                        280 ||
                                                    MediaQuery.textScalerOf(
                                                                context)
                                                            .scale(16) >
                                                        22) {
                                                  return Column(
                                                      crossAxisAlignment:
                                                          CrossAxisAlignment
                                                              .start,
                                                      children: [
                                                        photo,
                                                        const SizedBox(
                                                            height: 12),
                                                        details
                                                      ]);
                                                }
                                                return Row(
                                                    crossAxisAlignment:
                                                        CrossAxisAlignment
                                                            .start,
                                                    children: [
                                                      photo,
                                                      const SizedBox(width: 14),
                                                      Expanded(child: details)
                                                    ]);
                                              }),
                                              const SizedBox(height: 12),
                                              OutlinedButton(
                                                  key: ValueKey(
                                                      'open-spot-${entry.spot.id}'),
                                                  onPressed: () =>
                                                      Navigator.pop(context,
                                                          entry.car.id),
                                                  child: const Text(
                                                      'Voir la fiche')),
                                            ])));
                              })),
                ])));
  }
}
