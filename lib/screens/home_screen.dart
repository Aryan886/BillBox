import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/providers.dart';
import '../models/bill.dart';
import '../models/month_summary.dart';
import '../theme/app_theme.dart';
import '../widgets/app_card.dart';

/// Home screen: a simple list of months with their bill counts.
/// The FY-grouped grid of month folders replaces this list in #9.
class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final months = ref.watch(monthsProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('BillBox')),
      body: months.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) =>
            Center(child: Text('Could not load bills: $error')),
        data: (months) => months.isEmpty
            ? const _EmptyState()
            : ListView.separated(
                // Bottom padding keeps the last card clear of the button.
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.lg,
                  AppSpacing.xs,
                  AppSpacing.lg,
                  96,
                ),
                itemCount: months.length,
                separatorBuilder: (_, _) =>
                    const SizedBox(height: AppSpacing.md),
                itemBuilder: (_, i) => _MonthCard(summary: months[i]),
              ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showAddSheet(context, ref),
        icon: const Icon(Icons.add),
        label: const Text('Add bill'),
      ),
    );
  }

  /// The "+" sheet. Camera and Files join Gallery in #6 and #7.
  void _showAddSheet(BuildContext context, WidgetRef ref) {
    showModalBottomSheet<void>(
      context: context,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.xxl,
            0,
            AppSpacing.xxl,
            AppSpacing.xxl,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Add bill', style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: AppSpacing.lg),
              _SheetOption(
                icon: Icons.photo_library_outlined,
                label: 'Gallery',
                onTap: () {
                  Navigator.pop(sheetContext);
                  _addFromGallery(context, ref);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _addFromGallery(BuildContext context, WidgetRef ref) async {
    // Grabbed before any await, so we never use context after the gap.
    final messenger = ScaffoldMessenger.of(context);
    final path = await ref.read(pickGalleryImageProvider)();
    if (path == null) return; // user backed out of the picker

    try {
      await ref
          .read(billImporterProvider)
          .importImage(path, source: BillSource.gallery);
    } catch (_) {
      messenger.showSnackBar(
        const SnackBar(content: Text("Couldn't add the bill")),
      );
      return;
    }
    ref.invalidate(monthsProvider);
  }
}

/// One month: "Dec 2026" in the display face, the bill count as a badge.
class _MonthCard extends StatelessWidget {
  const _MonthCard({required this.summary});

  final MonthSummary summary;

  @override
  Widget build(BuildContext context) {
    final count = summary.billCount;
    return AppCard(
      child: Row(
        children: [
          Expanded(
            child: Text(
              summary.month.label,
              style: Theme.of(context).textTheme.titleLarge,
            ),
          ),
          _Badge(count == 1 ? '1 bill' : '$count bills'),
        ],
      ),
    );
  }
}

/// Small grey pill for metadata such as a bill count.
class _Badge extends StatelessWidget {
  const _Badge(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: AppColors.canvasSoft,
        borderRadius: BorderRadius.all(Radius.circular(999)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.xs,
          vertical: AppSpacing.xxs,
        ),
        child: Text(text, style: Theme.of(context).textTheme.bodySmall),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState();

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.xxl),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.xxxl,
            vertical: AppSpacing.xxxxxl,
          ),
          decoration: BoxDecoration(
            color: AppColors.canvasSoft,
            border: Border.all(color: AppColors.hairline),
            borderRadius: BorderRadius.circular(AppRadius.card),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.receipt_long_outlined,
                size: 40,
                color: AppColors.mute,
              ),
              const SizedBox(height: AppSpacing.lg),
              Text('No bills yet', style: textTheme.titleLarge),
              const SizedBox(height: AppSpacing.xs),
              Text(
                'Tap Add bill to save your first one.',
                textAlign: TextAlign.center,
                style: textTheme.bodyLarge?.copyWith(color: AppColors.body),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A row in the add sheet: icon in a soft square, then the label.
class _SheetOption extends StatelessWidget {
  const _SheetOption({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppRadius.button),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: AppColors.canvasSoft,
                borderRadius: BorderRadius.circular(AppRadius.button),
              ),
              child: Icon(icon, color: AppColors.ink, size: 22),
            ),
            const SizedBox(width: AppSpacing.md),
            Text(label, style: Theme.of(context).textTheme.titleMedium),
          ],
        ),
      ),
    );
  }
}
