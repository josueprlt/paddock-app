import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../theme/app_colors.dart';
import 'app_routes.dart';

class AppShell extends StatelessWidget {
  const AppShell({required this.location, required this.child, super.key});

  final String location;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: child,
      bottomNavigationBar: DecoratedBox(
        decoration: const BoxDecoration(
          color: AppColors.background,
          border: Border(top: BorderSide(color: AppColors.border)),
        ),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
            child: Row(
              children: [
                _destination(
                    context, 'Paddock', LucideIcons.car, AppRoutes.paddock),
                _destination(context, 'Carte', LucideIcons.map, AppRoutes.map),
                Expanded(
                  child: Center(
                    heightFactor: 1,
                    child: IconButton.filled(
                      key: const ValueKey('open-scanner'),
                      tooltip: 'Scanner une voiture',
                      onPressed: () => context.push(AppRoutes.scanner),
                      style: IconButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        foregroundColor: AppColors.background,
                        fixedSize: const Size(58, 58),
                        shape: const CircleBorder(),
                      ),
                      icon: const Icon(LucideIcons.camera, size: 26),
                    ),
                  ),
                ),
                _destination(context, 'Succès', LucideIcons.trophy,
                    AppRoutes.achievements),
                _destination(
                    context, 'Profil', LucideIcons.user, AppRoutes.profile),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _destination(
      BuildContext context, String label, IconData icon, String path) {
    final selected = location == path || location.startsWith('$path/');
    final color = selected ? AppColors.primary : AppColors.textSecondary;
    return Expanded(
      child: Semantics(
        selected: selected,
        button: true,
        label: label,
        child: Tooltip(
          message: label,
          child: InkWell(
            key: ValueKey('nav-$label'),
            borderRadius: BorderRadius.circular(12),
            onTap: () => context.go(path),
            child: ExcludeSemantics(
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 58),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(icon, size: 22, color: color),
                      const SizedBox(height: 6),
                      Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                              color: color,
                              fontWeight: FontWeight.w600,
                            ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
