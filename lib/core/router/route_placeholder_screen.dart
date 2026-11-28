import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../theme/app_colors.dart';
import 'app_routes.dart';

/// Temporary route content, replaced by the feature screens in phases 3–5.
class RoutePlaceholderScreen extends StatelessWidget {
  const RoutePlaceholderScreen({
    required this.title,
    required this.headline,
    required this.description,
    required this.icon,
    this.canGoBack = false,
    this.showScannerAction = false,
    super.key,
  });

  final String title;
  final String headline;
  final String description;
  final IconData icon;
  final bool canGoBack;
  final bool showScannerAction;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        leading: canGoBack
            ? IconButton(
                tooltip: 'Retour',
                onPressed: () {
                  if (context.canPop()) {
                    context.pop();
                  } else {
                    context.go(AppRoutes.paddock);
                  }
                },
                icon: const Icon(LucideIcons.arrowLeft),
              )
            : null,
        title: Text(title),
        titleSpacing: canGoBack ? 0 : 24,
      ),
      body: SafeArea(
        top: false,
        child: LayoutBuilder(
          builder: (context, constraints) => SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 24, 24, 32),
            child: Center(
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: 520,
                  minHeight:
                      (constraints.maxHeight - 56).clamp(0, double.infinity),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Container(
                      width: 104,
                      height: 104,
                      decoration: BoxDecoration(
                        color: AppColors.surface,
                        borderRadius: BorderRadius.circular(30),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: Icon(icon, size: 42, color: AppColors.primary),
                    ),
                    const SizedBox(height: 32),
                    Text(headline,
                        textAlign: TextAlign.center,
                        style: text.headlineMedium),
                    const SizedBox(height: 12),
                    Text(
                      description,
                      textAlign: TextAlign.center,
                      style: text.bodyMedium
                          ?.copyWith(color: AppColors.textSecondary),
                    ),
                    if (showScannerAction) ...[
                      const SizedBox(height: 32),
                      FilledButton.icon(
                        onPressed: () => context.push(AppRoutes.scanner),
                        icon: const Icon(LucideIcons.camera, size: 20),
                        label: const Text('Ouvrir le scanner'),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
