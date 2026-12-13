import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// A white card with the app's 16px radius and soft two-layer shadow.
class AppCard extends StatelessWidget {
  const AppCard({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: AppColors.canvas,
        borderRadius: BorderRadius.all(Radius.circular(AppRadius.card)),
        boxShadow: cardShadow,
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.s2xl),
        child: child,
      ),
    );
  }
}
