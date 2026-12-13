import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// A white card with the app's 16px radius and soft two-layer shadow.
class AppCard extends StatelessWidget {
  const AppCard({
    super.key,
    this.padding = const EdgeInsets.all(AppSpacing.s2xl),
    required this.child,
  });

  /// Space around [child]. Zero for edge-to-edge content such as a photo.
  final EdgeInsetsGeometry padding;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: AppColors.canvas,
        borderRadius: BorderRadius.all(Radius.circular(AppRadius.card)),
        boxShadow: cardShadow,
      ),
      child: Padding(padding: padding, child: child),
    );
  }
}
