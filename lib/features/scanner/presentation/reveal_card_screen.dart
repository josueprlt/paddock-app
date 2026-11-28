import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons/lucide_icons.dart';
import '../../../core/router/app_routes.dart';
import '../../../core/theme/app_colors.dart';
import '../../paddock/presentation/widgets/car_card_widget.dart';
import '../data/scanner_workflow.dart';
import '../providers/scanner_provider.dart';

class RevealCardScreen extends ConsumerStatefulWidget {
  const RevealCardScreen({this.outcome, super.key});
  final ScanOutcome? outcome;
  @override
  ConsumerState<RevealCardScreen> createState() => _RevealCardScreenState();
}

class _RevealCardScreenState extends ConsumerState<RevealCardScreen> {
  ScannerWorkflow? _workflow;
  bool _choosing = false;
  String? _error;
  @override
  void initState() {
    super.initState();
    if (widget.outcome?.saved?.isDuplicate == true) {
      _workflow = ref.read(scannerWorkflowProvider);
    }
  }

  Future<bool> _choose(bool useNewPhoto) async {
    if (_choosing) return false;
    final outcome = widget.outcome;
    if (outcome == null || !outcome.needsPhotoChoice) return true;
    setState(() {
      _choosing = true;
      _error = null;
    });
    try {
      await _workflow!.settle(outcome, useNewPhoto: useNewPhoto);
      if (mounted) setState(() {});
      return true;
    } catch (_) {
      if (mounted) {
        setState(() => _error =
            'La photo n’a pas pu être remplacée. L’ancienne est conservée ; vous pouvez réessayer.');
      }
      return false;
    } finally {
      if (mounted) setState(() => _choosing = false);
    }
  }

  Future<void> _back({bool paddock = false}) async {
    if (!await _choose(false) || !mounted) return;
    if (paddock) {
      context.go(AppRoutes.paddock);
    } else if (context.canPop()) {
      context.pop();
    } else {
      context.go(AppRoutes.scanner);
    }
  }

  @override
  void dispose() {
    final outcome = widget.outcome;
    if (outcome != null && _workflow != null) {
      unawaited(_workflow!.settle(outcome).catchError((Object _) {}));
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final outcome = widget.outcome;
    final result = outcome?.saved;
    final text = Theme.of(context).textTheme;
    return PopScope(
      canPop: !_choosing,
      child: Scaffold(
        appBar: AppBar(
          leading: IconButton(
              tooltip: 'Retour',
              onPressed: _choosing ? null : () => _back(),
              icon: const Icon(LucideIcons.arrowLeft)),
          title: Text(result == null ? 'Nouvelle rencontre' : 'Carte révélée'),
        ),
        body: SafeArea(
            top: false,
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
              child: Center(
                  child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: outcome == null
                    ? _message(
                        LucideIcons.scanLine,
                        'Une découverte vous attend.',
                        'Prenez une photo depuis le scanner pour révéler votre prochaine carte.',
                      )
                    : result == null
                        ? _message(
                            LucideIcons.shieldAlert,
                            'Ce spot ne compte pas.',
                            outcome.analysis.rejectionReason
                                        ?.trim()
                                        .isNotEmpty ==
                                    true
                                ? outcome.analysis.rejectionReason!
                                : 'Les écrans et les miniatures restent au garage ! Photographiez une vraie voiture dans la rue.',
                            rejected: true,
                          )
                        : Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                                Text(
                                    result.isDuplicate
                                        ? 'Une nouvelle rencontre.'
                                        : 'Bienvenue au Paddock.',
                                    style: text.headlineMedium),
                                const SizedBox(height: 8),
                                Text(
                                    result.isDuplicate
                                        ? 'Ce modèle fait déjà partie de votre collection.'
                                        : 'Votre découverte est enregistrée.',
                                    style: text.bodyMedium?.copyWith(
                                        color: AppColors.textSecondary)),
                                const SizedBox(height: 24),
                                if (!result.isDuplicate)
                                  TweenAnimationBuilder<double>(
                                    tween: Tween(begin: .88, end: 1),
                                    duration:
                                        MediaQuery.disableAnimationsOf(context)
                                            ? Duration.zero
                                            : const Duration(milliseconds: 650),
                                    curve: Curves.easeOutCubic,
                                    builder: (context, value, child) =>
                                        Transform.scale(
                                            scale: value,
                                            child: Opacity(
                                                opacity: ((value - .88) / .12)
                                                    .clamp(0, 1),
                                                child: child)),
                                    child: CarCardWidget(car: result.car),
                                  )
                                else ...[
                                  Text(
                                      '${result.car.brand} ${result.car.model}',
                                      style: text.titleLarge),
                                  if (!outcome.needsPhotoChoice)
                                    CarCardWidget(
                                      car: result.car.copyWith(
                                          imagePath: outcome.usesNewPhoto
                                              ? outcome.candidatePhotoPath!
                                              : result.car.imagePath),
                                    ),
                                  const SizedBox(height: 16),
                                  if (outcome.needsPhotoChoice)
                                    Row(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Expanded(
                                              child: _PhotoChoice(
                                                  path: result
                                                      .previousCar!.imagePath,
                                                  label: 'Photo actuelle')),
                                          const SizedBox(width: 12),
                                          Expanded(
                                              child: _PhotoChoice(
                                                  path: outcome
                                                      .candidatePhotoPath!,
                                                  label: 'Nouvelle photo',
                                                  accent: rarityColor(
                                                      result.car.rarity))),
                                        ]),
                                  const SizedBox(height: 16),
                                  if (outcome.needsPhotoChoice) ...[
                                    Text('Quelle photo souhaitez-vous garder ?',
                                        style: text.titleMedium),
                                    const SizedBox(height: 12),
                                    FilledButton.icon(
                                        key: const ValueKey('use-new-photo'),
                                        onPressed: _choosing
                                            ? null
                                            : () => _choose(true),
                                        icon: const Icon(LucideIcons.image,
                                            size: 18),
                                        label: const Text(
                                            'Choisir la nouvelle photo')),
                                    const SizedBox(height: 8),
                                    OutlinedButton(
                                        key: const ValueKey('keep-old-photo'),
                                        onPressed: _choosing
                                            ? null
                                            : () => _choose(false),
                                        child: const Text(
                                            'Garder la photo actuelle')),
                                  ] else
                                    Text(
                                        outcome.usesNewPhoto
                                            ? 'Nouvelle photo enregistrée.'
                                            : 'Photo actuelle conservée.',
                                        style: text.bodyMedium?.copyWith(
                                            color: AppColors.success)),
                                ],
                                const SizedBox(height: 20),
                                if (result.cooldownApplied)
                                  Container(
                                    padding: const EdgeInsets.all(14),
                                    decoration: BoxDecoration(
                                        color: AppColors.surface,
                                        borderRadius:
                                            BorderRadius.circular(12)),
                                    child: Text(
                                        'Déjà repérée ici récemment (0 XP)',
                                        style: text.bodySmall),
                                  )
                                else
                                  Wrap(
                                      spacing: 8,
                                      runSpacing: 8,
                                      crossAxisAlignment:
                                          WrapCrossAlignment.center,
                                      children: [
                                        const Icon(LucideIcons.zap,
                                            color: AppColors.primary, size: 22),
                                        const SizedBox(width: 8),
                                        Text('+${result.xpAwarded} XP',
                                            style: text.titleLarge),
                                        Text(
                                            'NIV. ${result.snapshot.userStats.level}',
                                            style: text.labelLarge?.copyWith(
                                                color:
                                                    AppColors.textSecondary)),
                                      ]),
                                const SizedBox(height: 14),
                                Text(
                                    'Vue ${result.car.timesSeen}× • ${result.car.rarity.label}',
                                    style: text.bodySmall),
                                if (result.newlyUnlockedBadges.isNotEmpty) ...[
                                  const SizedBox(height: 24),
                                  Text('Nouveaux succès',
                                      style: text.titleMedium),
                                  const SizedBox(height: 10),
                                  for (final badge
                                      in result.newlyUnlockedBadges)
                                    Padding(
                                        padding:
                                            const EdgeInsets.only(bottom: 10),
                                        child: Card(
                                            child: ListTile(
                                          leading: const Icon(
                                              LucideIcons.trophy,
                                              color: AppColors.success),
                                          title: Text(badge.name),
                                          subtitle: Text(badge.description),
                                        ))),
                                ],
                                if (_error != null)
                                  Padding(
                                      padding: const EdgeInsets.only(top: 16),
                                      child: Text(_error!,
                                          style: text.bodyMedium?.copyWith(
                                              color: AppColors.error))),
                                const SizedBox(height: 24),
                                FilledButton(
                                    onPressed: _choosing
                                        ? null
                                        : () => _back(paddock: true),
                                    child: const Text('Retour au Paddock')),
                                const SizedBox(height: 8),
                                TextButton(
                                    onPressed: _choosing ? null : () => _back(),
                                    child: const Text(
                                        'Repérer une autre voiture')),
                              ]),
              )),
            )),
      ),
    );
  }

  Widget _message(IconData icon, String title, String description,
          {bool rejected = false}) =>
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 56),
        child: Column(children: [
          Icon(icon,
              size: 56,
              color: rejected ? AppColors.legendary : AppColors.primary),
          const SizedBox(height: 28),
          Text(title,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.headlineMedium),
          const SizedBox(height: 16),
          Text(description,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyLarge),
          if (rejected) ...[
            const SizedBox(height: 16),
            Text('Aucune carte ajoutée. Aucun XP attribué.',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall)
          ],
          const SizedBox(height: 28),
          FilledButton(
              onPressed: () => _back(),
              child:
                  Text(rejected ? 'Reprendre une photo' : 'Ouvrir le scanner')),
        ]),
      );
}

class _PhotoChoice extends StatelessWidget {
  const _PhotoChoice(
      {required this.path,
      required this.label,
      this.accent = AppColors.border});
  final String path, label;
  final Color accent;
  @override
  Widget build(BuildContext context) =>
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Container(
            decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: accent)),
            child: ClipRRect(
                borderRadius: BorderRadius.circular(13),
                child: AspectRatio(
                    aspectRatio: 3 / 4, child: _LocalPhoto(path: path)))),
        const SizedBox(height: 8),
        Text(label,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall),
      ]);
}

class _LocalPhoto extends StatelessWidget {
  const _LocalPhoto({required this.path});
  final String path;
  @override
  Widget build(BuildContext context) => Image.file(File(path),
      fit: BoxFit.cover,
      errorBuilder: (context, error, stack) => const ColoredBox(
          color: AppColors.surface,
          child: Center(
              child: Icon(LucideIcons.imageOff,
                  size: 36, color: AppColors.textSecondary))));
}
