import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/providers.dart';
import '../models/month_summary.dart';
import '../theme/app_theme.dart';
import '../utils/fy_utils.dart';
import '../utils/bill_count.dart';
import '../widgets/add_bill_button.dart';
import '../widgets/app_card.dart';
import '../widgets/bill_thumbnail.dart';
import 'export_screen.dart';
import 'month_screen.dart';

/// Home screen: month folders in one section per financial year, newest
/// first, as a 2-column grid of tiles. Months with no bills don't appear.
class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final months = ref.watch(monthsProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('BillBox'),
        actions: [
          // Nothing to export until a month has bills.
          if (months.value?.isNotEmpty ?? false)
            IconButton(
              onPressed: () => Navigator.push(context, ExportScreen.route()),
              icon: const Icon(Icons.ios_share_outlined),
              tooltip: 'Export',
            ),
        ],
      ),
      body: months.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) =>
            Center(child: Text('Could not load bills: $error')),
        data: (months) => months.isEmpty
            ? const _EmptyState()
            : CustomScrollView(
                slivers: [
                  for (final section in groupByFy(months)) ...[
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(
                        AppSpacing.lg,
                        AppSpacing.lg,
                        AppSpacing.lg,
                        AppSpacing.md,
                      ),
                      sliver: SliverToBoxAdapter(
                        child: Text(
                          fyLabel(section.fy),
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                      ),
                    ),
                    SliverPadding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.lg,
                      ),
                      sliver: SliverGrid.count(
                        crossAxisCount: 2,
                        mainAxisSpacing: AppSpacing.md,
                        crossAxisSpacing: AppSpacing.md,
                        // Taller than wide: thumbnail on top, text below.
                        childAspectRatio: 0.8,
                        children: [
                          for (final summary in section.months)
                            _MonthTile(summary: summary),
                        ],
                      ),
                    ),
                  ],
                  const SliverToBoxAdapter(
                    child: SizedBox(height: AddBillButton.clearance),
                  ),
                ],
              ),
      ),
      floatingActionButton: const AddBillButton(),
    );
  }
}

/// One month folder: thumbnail on top, then "Dec 2026" and "7 bills".
class _MonthTile extends StatelessWidget {
  const _MonthTile({required this.summary});

  final MonthSummary summary;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final count = summary.billCount;
    return AppCard(
      padding: EdgeInsets.zero,
      // The card's shadow sits outside; the clip rounds the photo's corners.
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AppRadius.card),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: () =>
                Navigator.push(context, MonthScreen.route(summary.month)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Takes whatever height the text leaves, so large system font
                // sizes shrink the picture instead of overflowing the tile.
                Expanded(child: BillThumbnail(bill: summary.latestBill)),
                Padding(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(summary.month.label, style: textTheme.titleMedium),
                      Text(
                        billCountLabel(count),
                        style: textTheme.bodySmall?.copyWith(
                          color: AppColors.mute,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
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
              const Icon(
                Icons.receipt_long_outlined,
                size: 40,
                color: AppColors.mute,
              ),
              const SizedBox(height: AppSpacing.lg),
              Text('No bills yet', style: textTheme.titleLarge),
              const SizedBox(height: AppSpacing.xs),
              Text(
                'Tap Add bill to start.',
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
