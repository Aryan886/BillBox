import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/providers.dart';
import '../models/year_month.dart';
import '../theme/app_theme.dart';
import '../widgets/add_bill_button.dart';
import '../widgets/bill_thumbnail.dart';

/// One month folder: its bills as a 3-column grid of thumbnails,
/// oldest first.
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
            mainAxisSpacing: AppSpacing.xs,
            crossAxisSpacing: AppSpacing.xs,
          ),
          itemCount: bills.length,
          itemBuilder: (_, i) => ClipRRect(
            borderRadius: BorderRadius.circular(AppRadius.button),
            child: BillThumbnail(bill: bills[i]),
          ),
        ),
      ),
      floatingActionButton: AddBillButton(month: month),
    );
  }
}
