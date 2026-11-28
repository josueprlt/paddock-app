import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons/lucide_icons.dart';
import '../../../core/router/app_routes.dart';
import '../../../core/theme/app_colors.dart';
import '../domain/car_card_model.dart';
import '../providers/paddock_provider.dart';
import 'widgets/car_card_widget.dart';
import 'widgets/collection_state.dart';

class PaddockScreen extends ConsumerStatefulWidget {
  const PaddockScreen({super.key});
  @override
  ConsumerState<PaddockScreen> createState() => _PaddockScreenState();
}

class _PaddockScreenState extends ConsumerState<PaddockScreen> {
  late final _search =
      TextEditingController(text: ref.read(paddockSearchProvider));
  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    try {
      await ref.read(paddockProvider.notifier).refresh();
    } catch (_) {/* Render provider error. */}
  }

  void _clear() {
    _search.clear();
    ref.read(paddockSearchProvider.notifier).state = '';
    ref.read(paddockRarityFilterProvider.notifier).state = null;
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(paddockProvider);
    final snapshot = state.valueOrNull;
    final cars = ref.watch(filteredCarsProvider).valueOrNull ?? [];
    final selected = ref.watch(paddockRarityFilterProvider);
    final query = ref.watch(paddockSearchProvider);
    final text = Theme.of(context).textTheme;
    return Scaffold(
        body: SafeArea(
            bottom: false,
            child: Center(
                child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 900),
                    child: RefreshIndicator(
                        onRefresh: _refresh,
                        child: CustomScrollView(
                            key: const PageStorageKey('paddock-scroll'),
                            physics: const AlwaysScrollableScrollPhysics(),
                            slivers: [
                              SliverPadding(
                                  padding:
                                      const EdgeInsets.fromLTRB(20, 24, 20, 0),
                                  sliver: SliverToBoxAdapter(
                                      child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                        Wrap(
                                            alignment:
                                                WrapAlignment.spaceBetween,
                                            crossAxisAlignment:
                                                WrapCrossAlignment.center,
                                            spacing: 20,
                                            runSpacing: 10,
                                            children: [
                                              Text('Mon Paddock',
                                                  style: text.headlineMedium),
                                              if (snapshot != null)
                                                Chip(
                                                    avatar: const Icon(
                                                        LucideIcons.zap,
                                                        size: 17,
                                                        color:
                                                            AppColors.primary),
                                                    label: Text(
                                                        'NIV. ${snapshot.userStats.level}')),
                                            ]),
                                        if (snapshot != null) ...[
                                          const SizedBox(height: 4),
                                          Text(
                                              '${snapshot.totalCars} véhicule${snapshot.totalCars == 1 ? '' : 's'} • ${snapshot.userStats.totalXp} XP au total',
                                              style: text.bodySmall),
                                          const SizedBox(height: 14),
                                          LinearProgressIndicator(
                                              value: snapshot
                                                  .userStats.levelProgress,
                                              borderRadius:
                                                  BorderRadius.circular(10),
                                              semanticsLabel:
                                                  'Progression vers le niveau suivant',
                                              semanticsValue:
                                                  '${snapshot.userStats.xpIntoLevel} sur 500 XP'),
                                          const SizedBox(height: 7),
                                          Text(
                                              '${snapshot.userStats.xpIntoLevel} / 500 XP vers le niveau ${snapshot.userStats.level + 1}',
                                              style: text.labelSmall?.copyWith(
                                                  color:
                                                      AppColors.textSecondary)),
                                        ],
                                        const SizedBox(height: 20),
                                        TextField(
                                            controller: _search,
                                            key: const ValueKey(
                                                'paddock-search'),
                                            onChanged: (value) => ref
                                                .read(paddockSearchProvider
                                                    .notifier)
                                                .state = value,
                                            textInputAction:
                                                TextInputAction.search,
                                            onSubmitted: (_) =>
                                                FocusScope.of(context)
                                                    .unfocus(),
                                            decoration: InputDecoration(
                                                hintText:
                                                    'Marque, modèle, tag…',
                                                labelText:
                                                    'Rechercher une voiture',
                                                prefixIcon: const Icon(
                                                    LucideIcons.search,
                                                    size: 20),
                                                suffixIcon: query.isEmpty
                                                    ? null
                                                    : IconButton(
                                                        tooltip:
                                                            'Effacer la recherche',
                                                        onPressed: () {
                                                          _search.clear();
                                                          ref
                                                              .read(
                                                                  paddockSearchProvider
                                                                      .notifier)
                                                              .state = '';
                                                        },
                                                        icon: const Icon(
                                                            LucideIcons.x,
                                                            size: 18)))),
                                        const SizedBox(height: 12),
                                        SingleChildScrollView(
                                            scrollDirection: Axis.horizontal,
                                            child: Row(children: [
                                              for (final rarity in [
                                                null,
                                                CarRarity.legendary,
                                                CarRarity.epic,
                                                CarRarity.rare,
                                                CarRarity.common
                                              ])
                                                Padding(
                                                    padding:
                                                        const EdgeInsets.only(
                                                            right: 8),
                                                    child: ChoiceChip(
                                                        key: ValueKey(
                                                            'filter-${rarity?.name ?? 'all'}'),
                                                        label: Text(
                                                            rarity?.label ??
                                                                'Toutes'),
                                                        selected:
                                                            selected == rarity,
                                                        avatar: rarity == null
                                                            ? null
                                                            : Icon(Icons.circle,
                                                                size: 10,
                                                                color:
                                                                    rarityColor(
                                                                        rarity)),
                                                        onSelected: (_) => ref
                                                            .read(paddockRarityFilterProvider.notifier)
                                                            .state = rarity)),
                                            ])),
                                        if (state.hasError)
                                          Padding(
                                              padding: const EdgeInsets.only(
                                                  top: 12),
                                              child: CollectionError(
                                                  onRetry: _refresh)),
                                        if (state.isLoading)
                                          const Padding(
                                              padding: EdgeInsets.only(top: 12),
                                              child: LinearProgressIndicator()),
                                        const SizedBox(height: 20),
                                      ]))),
                              if (snapshot != null && snapshot.cars.isEmpty)
                                SliverToBoxAdapter(
                                    child: CollectionMessage(
                                        title:
                                            'Chaque rencontre a son histoire.',
                                        message:
                                            'Une silhouette, un moteur, un coup de cœur.\nPhotographiez votre première voiture pour commencer la collection.',
                                        action: FilledButton.icon(
                                            onPressed: () =>
                                                context.push(AppRoutes.scanner),
                                            icon:
                                                const Icon(LucideIcons.camera),
                                            label: const Text(
                                                'Ouvrir le scanner'))))
                              else if (snapshot != null && cars.isEmpty)
                                SliverToBoxAdapter(
                                    child: CollectionMessage(
                                        icon: LucideIcons.search,
                                        title: 'Aucune voiture trouvée',
                                        message:
                                            'Essayez une autre marque, un modèle ou un tag.',
                                        action: OutlinedButton(
                                            onPressed: _clear,
                                            child: const Text(
                                                'Réinitialiser les filtres'))))
                              else if (cars.isNotEmpty)
                                SliverPadding(
                                    padding: const EdgeInsets.fromLTRB(
                                        20, 0, 20, 28),
                                    sliver: SliverLayoutBuilder(
                                        builder: (context, constraints) {
                                      final largeText =
                                          MediaQuery.textScalerOf(context)
                                                  .scale(16) >
                                              22;
                                      final columns =
                                          constraints.crossAxisExtent < 330 ||
                                                  largeText
                                              ? 1
                                              : 2;
                                      return SliverGrid.builder(
                                          itemCount: cars.length,
                                          gridDelegate:
                                              SliverGridDelegateWithFixedCrossAxisCount(
                                                  crossAxisCount: columns,
                                                  crossAxisSpacing: 14,
                                                  mainAxisSpacing: 16,
                                                  childAspectRatio: 3 / 4),
                                          itemBuilder: (context, index) =>
                                              CarCardWidget(
                                                  key: ValueKey(
                                                      'car-${cars[index].id}'),
                                                  car: cars[index],
                                                  onTap: () {
                                                    FocusScope.of(context)
                                                        .unfocus();
                                                    context.push(
                                                        AppRoutes.carDetail(
                                                            cars[index].id));
                                                  }));
                                    })),
                            ]))))));
  }
}
