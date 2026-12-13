import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/providers.dart';
import '../models/bill.dart';
import '../models/year_month.dart';
import '../theme/app_theme.dart';
import '../widgets/add_bill_button.dart';
import '../widgets/bill_thumbnail.dart';
import 'bill_viewer_screen.dart';

/// One month folder: its bills as a 3-column grid of thumbnails,
/// oldest first. Tapping one opens it in the viewer.
class MonthScreen extends ConsumerWidget {
  const MonthScreen({super.key, required this.month});

  final YearMonth month;

  /// The route that opens the screen for [month].
  static Route<void> route(YearMonth month) =>
      MaterialPageRoute(builder: (_) => MonthScreen(month: month));

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bills = ref.watch(billsInMonthProvider(month));

    return Scaffold(
      appBar: AppBar(title: Text(month.label)),
      body: bills.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) =>
            Center(child: Text('Could not load bills: $error')),
        data: (bills) => GridView.builder(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            AppSpacing.lg,
            AppSpacing.lg,
            AddBillButton.clearance,
          ),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 3,
            mainAxisSpacing: AppSpacing.md,
            crossAxisSpacing: AppSpacing.xs,
            // A square thumbnail plus one line of label underneath.
            childAspectRatio: 0.8,
          ),
          itemCount: bills.length,
          itemBuilder: (context, i) => _BillCell(
            bill: bills[i],
            onTap: () =>
                Navigator.push(context, BillViewerScreen.route(month, i)),
          ),
        ),
      ),
      floatingActionButton: AddBillButton(month: month),
    );
  }
}

/// A bill in the grid: its thumbnail, then its label (note or added date)
/// on one line.
class _BillCell extends StatelessWidget {
  const _BillCell({required this.bill, required this.onTap});

  final Bill bill;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppRadius.button),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(AppRadius.button),
              child: BillThumbnail(bill: bill),
            ),
          ),
          const SizedBox(height: AppSpacing.xxs),
          Text(
            bill.label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}
