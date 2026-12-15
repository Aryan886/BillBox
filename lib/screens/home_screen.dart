import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/providers.dart';
import '../theme/app_theme.dart';
import '../utils/fy_utils.dart';
import '../widgets/add_bill_button.dart';
import '../widgets/folder_tile.dart';
import '../widgets/fy_header.dart';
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
                    SliverToBoxAdapter(child: FyHeader(fy: section.fy)),
                    SliverPadding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.lg,
                      ),
                      sliver: SliverGrid(
                        gridDelegate: folderGridDelegate,
                        delegate: SliverChildListDelegate([
                          for (final summary in section.months)
                            FolderTile(
                              title: summary.month.label,
                              billCount: summary.billCount,
                              latestBill: summary.latestBill,
                              onTap: () => Navigator.push(
                                context,
                                MonthScreen.route(summary.month),
                              ),
                            ),
                        ]),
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
