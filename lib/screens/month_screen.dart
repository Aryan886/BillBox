import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/providers.dart';
import '../models/bill.dart';
import '../models/bill_category.dart';
import '../models/year_month.dart';
import '../theme/app_theme.dart';
import '../widgets/add_bill_button.dart';
import '../widgets/empty_state.dart';
import '../widgets/folder_tile.dart';
import 'category_screen.dart';

/// One month folder: its three category folders (GST, Kaccha bill, Client
/// Receipt) in a 2-column grid, always all three, even when empty.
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
        error: (_, _) => LoadErrorState(
          onRetry: () => ref.invalidate(billsInMonthProvider(month)),
        ),
        data: (bills) => GridView(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            AppSpacing.lg,
            AppSpacing.lg,
            AddBillButton.clearance,
          ),
          gridDelegate: folderGridDelegate,
          children: [
            for (final category in BillCategory.values)
              _categoryTile(context, category, bills),
          ],
        ),
      ),
      floatingActionButton: AddBillButton(month: month),
    );
  }

  /// [category]'s folder out of the month's [bills] (oldest first).
  Widget _categoryTile(
    BuildContext context,
    BillCategory category,
    List<Bill> bills,
  ) {
    final inCategory = bills.where((b) => b.category == category).toList();
    return FolderTile(
      title: category.label,
      billCount: inCategory.length,
      latestBill: inCategory.lastOrNull,
      onTap: () =>
          Navigator.push(context, CategoryScreen.route(month, category)),
    );
  }
}
