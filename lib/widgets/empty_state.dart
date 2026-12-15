import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// A soft card in the middle of a screen that has nothing to show: an
/// icon, a [title], a [message] and, optionally, an [action] button.
/// Used for "No bills yet", "Nothing to export" and load errors.
class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.action,
  });

  final IconData icon;
  final String title;
  final String message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.s2xl),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(AppSpacing.s5xl),
          decoration: BoxDecoration(
            color: AppColors.canvasSoft,
            border: Border.all(color: AppColors.hairline),
            borderRadius: BorderRadius.circular(AppRadius.card),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 40, color: AppColors.mute),
              const SizedBox(height: AppSpacing.lg),
              Text(
                title,
                textAlign: TextAlign.center,
                style: textTheme.titleLarge,
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                message,
                textAlign: TextAlign.center,
                style: textTheme.bodyLarge?.copyWith(color: AppColors.body),
              ),
              if (action case final action?) ...[
                const SizedBox(height: AppSpacing.lg),
                action,
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// The [EmptyState] for bills that failed to load from the database, with
/// a Try again button that calls [onRetry].
class LoadErrorState extends StatelessWidget {
  const LoadErrorState({super.key, required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return EmptyState(
      icon: Icons.error_outline,
      title: "Couldn't load your bills",
      message: 'Something went wrong while reading them.',
      action: FilledButton(onPressed: onRetry, child: const Text('Try again')),
    );
  }
}
