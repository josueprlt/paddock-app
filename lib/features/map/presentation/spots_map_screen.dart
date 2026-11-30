import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons/lucide_icons.dart';
import '../../../core/router/app_routes.dart';
import '../../../core/theme/app_colors.dart';
import '../../paddock/providers/paddock_provider.dart';
import '../../paddock/domain/car_card_model.dart';
import '../../paddock/presentation/widgets/collection_state.dart';
import '../../paddock/presentation/widgets/car_card_widget.dart';
import '../domain/mapped_spot.dart';
import '../providers/map_provider.dart';
import 'widgets/spots_map_canvas.dart';
import 'widgets/spot_preview_sheet.dart';

class SpotsMapScreen extends ConsumerWidget {
  const SpotsMapScreen({super.key});
  Future<void> _preview(BuildContext context, Set<String>? ids) async {
    final carId = await showModalBottomSheet<String>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        builder: (_) => SpotPreviewSheet(spotIds: ids));
    if (carId != null && context.mounted) {
      await context.push(AppRoutes.carDetail(carId));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(paddockProvider);
    final data = state.valueOrNull;
    final entries = data == null ? <MappedSpot>[] : mappedSpots(data);
    final groups = groupMapSpots(entries);
    final apiKey = ref.watch(mapApiKeyProvider);
    final tiles = ref.watch(mapTileProviderFactory);
    Future<void> refresh() async {
      try {
        await ref.read(paddockProvider.notifier).refresh();
      } catch (_) {/* Display provider error. */}
    }

    return Scaffold(
        appBar: AppBar(title: const Text('Carte des spots'), actions: [
          IconButton(
              tooltip: 'Actualiser les spots',
              onPressed: state.isLoading ? null : refresh,
              icon: const Icon(LucideIcons.refreshCw, size: 20))
        ]),
        body: SafeArea(
            top: false,
            bottom: false,
            child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (state.hasError) CollectionError(onRetry: refresh),
                      if (state.isLoading) const LinearProgressIndicator(),
                      if (data != null && entries.isEmpty)
                        CollectionMessage(
                            icon: LucideIcons.mapPin,
                            title: 'Votre prochaine découverte est dehors.',
                            message:
                                'Les lieux de vos rencontres apparaîtront ici après votre premier spot.',
                            action: FilledButton.icon(
                                onPressed: () =>
                                    context.push(AppRoutes.scanner),
                                icon: const Icon(LucideIcons.camera),
                                label: const Text('Ouvrir le scanner'))),
                      if (entries.isNotEmpty) ...[
                        Padding(
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            child: Text(
                                '${entries.length} rencontre${entries.length == 1 ? '' : 's'} enregistrée${entries.length == 1 ? '' : 's'}',
                                style:
                                    Theme.of(context).textTheme.titleMedium)),
                        if (apiKey.trim().isEmpty)
                          const CollectionMessage(
                              icon: LucideIcons.map,
                              title: 'Fond de carte indisponible',
                              message:
                                  'Vos rencontres restent accessibles dans la liste, avec leurs dates et coordonnées.')
                        else ...[
                          ClipRRect(
                              borderRadius: BorderRadius.circular(16),
                              child: SizedBox(
                                  height:
                                      (MediaQuery.sizeOf(context).height * .52)
                                          .clamp(220, 600),
                                  child: SpotsMapCanvas(
                                      key: ValueKey((
                                        apiKey,
                                        entries.map((e) => e.spot.id).join('|')
                                      )),
                                      groups: groups,
                                      apiKey: apiKey,
                                      tiles: tiles,
                                      onSelect: (group) => _preview(
                                          context,
                                          group
                                              .map((e) => e.spot.id)
                                              .toSet())))),
                          const Padding(
                              padding: EdgeInsets.only(top: 6),
                              child: Text(
                                  '© OpenStreetMap contributors · © CARTO',
                                  style: TextStyle(
                                      fontSize: 10,
                                      color: AppColors.textSecondary))),
                        ],
                        const SizedBox(height: 14),
                        Wrap(spacing: 14, runSpacing: 8, children: [
                          for (final rarity in CarRarity.values)
                            Row(mainAxisSize: MainAxisSize.min, children: [
                              Container(
                                  width: 8,
                                  height: 8,
                                  decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: rarityColor(rarity))),
                              const SizedBox(width: 6),
                              Text(rarity.label,
                                  style: Theme.of(context).textTheme.bodySmall),
                            ]),
                        ]),
                        const SizedBox(height: 18),
                        FilledButton.icon(
                            key: const ValueKey('show-spots'),
                            onPressed: () => _preview(context, null),
                            icon: const Icon(LucideIcons.list),
                            label: const Text('Voir toutes les rencontres')),
                      ],
                    ]))));
  }
}
