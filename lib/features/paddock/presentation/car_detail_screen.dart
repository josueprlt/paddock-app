import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons/lucide_icons.dart';
import '../../../core/router/app_routes.dart';
import '../../../core/theme/app_colors.dart';
import '../domain/car_card_model.dart';
import '../providers/paddock_provider.dart';
import '../providers/car_actions_provider.dart';
import 'widgets/car_card_widget.dart';
import 'widgets/collection_state.dart';
import 'widgets/spot_mini_map.dart';
import '../../map/providers/map_provider.dart';

class CarDetailScreen extends ConsumerStatefulWidget {
  const CarDetailScreen({required this.carId, super.key});
  final String carId;
  @override
  ConsumerState<CarDetailScreen> createState() => _CarDetailScreenState();
}

class _CarDetailScreenState extends ConsumerState<CarDetailScreen> {
  bool _deleting = false, _allSpots = false;
  String? _selectedSpotId;
  void _back() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(AppRoutes.paddock);
    }
  }

  Future<void> _refresh() async {
    try {
      await ref.read(paddockProvider.notifier).refresh();
    } catch (_) {/* Provider renders errors. */}
  }

  Future<void> _delete(CarCardModel car) async {
    if (_deleting) return;
    final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
                title: const Text('Supprimer cette carte ?'),
                content: Text(
                    '${car.brand} ${car.model} et toutes ses rencontres seront supprimées. Votre XP cumulée sera conservée.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(context, false),
                      child: const Text('Annuler')),
                  FilledButton(
                      onPressed: () => Navigator.pop(context, true),
                      style: FilledButton.styleFrom(
                          backgroundColor: AppColors.error),
                      child: const Text('Supprimer'))
                ]));
    if (confirmed != true || !mounted) return;
    final delete = ref.read(deleteCollectedCarProvider);
    setState(() => _deleting = true);
    try {
      await delete(car.id);
      if (mounted) context.go(AppRoutes.paddock);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text(
                'La suppression a échoué. Votre carte est conservée ; réessayez.')));
      }
    } finally {
      if (mounted) setState(() => _deleting = false);
    }
  }

  void _enlarge(CarCardModel car) => showDialog<void>(
      context: context,
      builder: (context) => Dialog.fullscreen(
          backgroundColor: AppColors.background,
          child: SafeArea(
              child: Stack(fit: StackFit.expand, children: [
            InteractiveViewer(
                minScale: 1,
                maxScale: 5,
                child: CarPhoto(path: car.imagePath, fit: BoxFit.contain)),
            Positioned(
                top: 8,
                right: 8,
                child: IconButton.filledTonal(
                    tooltip: 'Fermer la photo',
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(LucideIcons.x))),
          ]))));
  @override
  Widget build(BuildContext context) {
    final state = ref.watch(carByIdProvider(widget.carId));
    final car = state.valueOrNull;
    final spots = ref.watch(carSpotsProvider(widget.carId)).valueOrNull ?? [];
    final selected = spots.isEmpty
        ? null
        : spots.firstWhere((s) => s.id == _selectedSpotId,
            orElse: () => spots.first);
    final text = Theme.of(context).textTheme;
    return PopScope(
        canPop: !_deleting,
        child: Scaffold(
            appBar: AppBar(
                title: const Text('Détail de la carte'),
                leading: IconButton(
                    tooltip: 'Retour',
                    onPressed: _deleting ? null : _back,
                    icon: const Icon(LucideIcons.arrowLeft)),
                actions: [
                  if (car != null)
                    IconButton(
                        tooltip: 'Agrandir la photo',
                        onPressed: () => _enlarge(car),
                        icon: const Icon(LucideIcons.maximize, size: 20))
                ]),
            body: SafeArea(
                top: false,
                bottom: false,
                child: Center(
                    child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 560),
                        child: SingleChildScrollView(
                            padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
                            child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  if (state.hasError)
                                    CollectionError(onRetry: _refresh),
                                  if (state.isLoading)
                                    const LinearProgressIndicator(),
                                  if (car == null &&
                                      state.hasValue &&
                                      !_deleting)
                                    CollectionMessage(
                                        title: 'Cette carte n’est plus ici.',
                                        message:
                                            'Elle a peut-être été supprimée de votre collection.',
                                        action: FilledButton(
                                            onPressed: () =>
                                                context.go(AppRoutes.paddock),
                                            child: const Text(
                                                'Retour au Paddock'))),
                                  if (car != null) ...[
                                    CarCardWidget(
                                        car: car, onTap: () => _enlarge(car)),
                                    const SizedBox(height: 28),
                                    _section('FICHE TECHNIQUE IA'),
                                    const SizedBox(height: 12),
                                    LayoutBuilder(
                                        builder: (context, constraints) {
                                      final single =
                                          MediaQuery.textScalerOf(context)
                                                      .scale(16) >
                                                  22 ||
                                              constraints.maxWidth < 300;
                                      final width = single
                                          ? constraints.maxWidth
                                          : (constraints.maxWidth - 10) / 2;
                                      return Wrap(
                                          spacing: 10,
                                          runSpacing: 10,
                                          children: [
                                            for (final entry in {
                                              'Puissance estimée':
                                                  car.estimatedHp == null
                                                      ? null
                                                      : '${car.estimatedHp} ch',
                                              'Génération': car.generation,
                                              'Carrosserie': car.bodyType,
                                              'Couleur': car.color,
                                            }.entries)
                                              SizedBox(
                                                  width: width,
                                                  child: Card(
                                                      child: Padding(
                                                          padding:
                                                              const EdgeInsets
                                                                  .all(14),
                                                          child: Column(
                                                              crossAxisAlignment:
                                                                  CrossAxisAlignment
                                                                      .start,
                                                              children: [
                                                                Text(entry.key,
                                                                    style: text
                                                                        .bodySmall),
                                                                const SizedBox(
                                                                    height: 6),
                                                                Text(
                                                                    entry.value?.trim().isNotEmpty ==
                                                                            true
                                                                        ? entry
                                                                            .value!
                                                                        : 'Non renseigné',
                                                                    style: text
                                                                        .titleMedium
                                                                        ?.copyWith(
                                                                            color: entry.key == 'Puissance estimée'
                                                                                ? rarityColor(car.rarity)
                                                                                : null)),
                                                              ]))))
                                          ]);
                                    }),
                                    if (car.tags.isNotEmpty) ...[
                                      const SizedBox(height: 12),
                                      Wrap(
                                          spacing: 8,
                                          runSpacing: 4,
                                          children: [
                                            for (final tag in car.tags)
                                              Chip(label: Text(tag))
                                          ])
                                    ],
                                    const SizedBox(height: 16),
                                    Card(
                                        child: Padding(
                                            padding: const EdgeInsets.all(18),
                                            child: Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                children: [
                                                  Text('✧ ANECDOTE',
                                                      style: text.labelLarge
                                                          ?.copyWith(
                                                              color: AppColors
                                                                  .primary)),
                                                  const SizedBox(height: 10),
                                                  Text(
                                                      car.anecdote
                                                                  ?.trim()
                                                                  .isNotEmpty ==
                                                              true
                                                          ? car.anecdote!
                                                          : 'Aucune anecdote disponible pour ce modèle.',
                                                      style: text.bodyLarge),
                                                ]))),
                                    const SizedBox(height: 28),
                                    _section('HISTORIQUE DES RENCONTRES'),
                                    const SizedBox(height: 8),
                                    Text(
                                        'Vue ${car.timesSeen}× • Première rencontre : ${_date(car.firstSeenAt)}',
                                        style: text.bodySmall),
                                    const SizedBox(height: 14),
                                    if (selected == null)
                                      const Text('Aucune position enregistrée.')
                                    else ...[
                                      SpotMiniMap(
                                          key: ValueKey((
                                            selected.id,
                                            ref.watch(mapApiKeyProvider)
                                          )),
                                          apiKey: ref.watch(mapApiKeyProvider),
                                          spot: selected,
                                          color: rarityColor(car.rarity)),
                                      const SizedBox(height: 12),
                                      for (final spot
                                          in _allSpots ? spots : spots.take(3))
                                        Padding(
                                            padding: const EdgeInsets.only(
                                                bottom: 8),
                                            child: Card(
                                                shape: RoundedRectangleBorder(
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                            14),
                                                    side: BorderSide(
                                                        color: selected.id ==
                                                                spot.id
                                                            ? rarityColor(
                                                                car.rarity)
                                                            : AppColors
                                                                .border)),
                                                child: ListTile(
                                                    key: ValueKey(
                                                        'spot-${spot.id}'),
                                                    selected: selected.id == spot.id,
                                                    onTap: () => setState(() => _selectedSpotId = spot.id),
                                                    leading: Icon(LucideIcons.mapPin, color: rarityColor(car.rarity), size: 20),
                                                    title: Text(_date(spot.spottedAt)),
                                                    subtitle: Text('${spot.latitude.toStringAsFixed(5)}, ${spot.longitude.toStringAsFixed(5)}', style: text.bodySmall)))),
                                      if (spots.length > 3)
                                        TextButton(
                                            onPressed: () => setState(
                                                () => _allSpots = !_allSpots),
                                            child: Text(_allSpots
                                                ? 'Réduire l’historique'
                                                : 'Voir les ${spots.length} rencontres')),
                                    ],
                                    const SizedBox(height: 24),
                                    OutlinedButton.icon(
                                        key: const ValueKey('delete-car'),
                                        onPressed: _deleting
                                            ? null
                                            : () => _delete(car),
                                        style: OutlinedButton.styleFrom(
                                            foregroundColor: AppColors.error,
                                            side: const BorderSide(
                                                color: AppColors.border),
                                            padding: const EdgeInsets.all(16)),
                                        icon: const Icon(LucideIcons.trash2,
                                            size: 18),
                                        label: Text(_deleting
                                            ? 'Suppression…'
                                            : 'Supprimer la carte')),
                                  ],
                                ])))))));
  }

  Widget _section(String value) => Text(value,
      style: Theme.of(context)
          .textTheme
          .labelMedium
          ?.copyWith(color: AppColors.textSecondary, letterSpacing: .7));
}

String _date(DateTime value) {
  final local = value.toLocal();
  const months = [
    'janv.',
    'févr.',
    'mars',
    'avr.',
    'mai',
    'juin',
    'juil.',
    'août',
    'sept.',
    'oct.',
    'nov.',
    'déc.'
  ];
  String two(int n) => n.toString().padLeft(2, '0');
  return '${local.day} ${months[local.month - 1]} ${local.year} • ${two(local.hour)}:${two(local.minute)}';
}
