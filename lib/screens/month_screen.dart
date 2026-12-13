import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/providers.dart';
import '../models/bill.dart';
import '../models/year_month.dart';
import '../theme/app_theme.dart';
import '../widgets/add_bill_button.dart';
import '../widgets/batch_progress.dart';
import '../widgets/bill_dialogs.dart';
import '../widgets/bill_thumbnail.dart';
import '../widgets/move_to_month_sheet.dart';
import 'bill_viewer_screen.dart';

/// One month folder: its bills as a 3-column grid of thumbnails,
/// oldest first. Tapping one opens it in the viewer.
///
/// Long-pressing a bill starts selection mode: taps then select and
/// unselect bills, and the app bar offers Select all, Move and Delete for
/// the selected ones. Back (or the close button) leaves selection mode.
class MonthScreen extends ConsumerStatefulWidget {
  const MonthScreen({super.key, required this.month});

  final YearMonth month;

  /// The route that opens the screen for [month].
  static Route<void> route(YearMonth month) =>
      MaterialPageRoute(builder: (_) => MonthScreen(month: month));

  @override
  ConsumerState<MonthScreen> createState() => _MonthScreenState();
}

class _MonthScreenState extends ConsumerState<MonthScreen> {
  /// Ids of the selected bills. Selection mode is on while any are selected.
  final _selected = <String>{};

  bool get _selecting => _selected.isNotEmpty;

  void _toggle(Bill bill) {
    setState(() {
      if (!_selected.remove(bill.id)) _selected.add(bill.id);
    });
  }

  Future<void> _move(List<Bill> selected) async {
    final month = await showMoveToMonthSheet(
      context,
      currentMonth: widget.month,
    );
    if (month == null || !mounted) return;
    final label = month.label;
    await _runBatch(
      selected,
      verb: 'Moving',
      action: (bill) => ref.read(billStorageProvider).move(bill, month),
      otherMonth: month,
      message: (done, failed) {
        if (failed == 0) return 'Moved ${_bills(done)} to $label';
        if (done == 0) return "Couldn't move ${_bills(failed)}";
        return '$done moved to $label, $failed failed';
      },
    );
  }

  Future<void> _delete(List<Bill> selected) async {
    if (!await confirmDeleteBills(context, count: selected.length)) return;
    if (!mounted) return;
    await _runBatch(
      selected,
      verb: 'Deleting',
      action: (bill) => ref.read(billStorageProvider).delete(bill),
      message: (done, failed) {
        if (failed == 0) return 'Deleted ${_bills(done)}';
        if (done == 0) return "Couldn't delete ${_bills(failed)}";
        return '$done deleted, $failed failed';
      },
    );
  }

  /// Runs [action] on each [selected] bill behind a "Moving 2 of 5…" dialog,
  /// skipping failures. Then leaves selection mode, reloads the bill lists
  /// and shows [message] for how many were done and how many failed.
  /// [otherMonth] is a second month the action changed (where bills were
  /// moved to).
  ///
  /// If no bills are left in this month, the screen closes and the
  /// snackbar shows on Home.
  Future<void> _runBatch(
    List<Bill> selected, {
    required String verb,
    required Future<void> Function(Bill bill) action,
    required String Function(int done, int failed) message,
    YearMonth? otherMonth,
  }) async {
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final failed = await runBatch(
      navigator,
      verb: verb,
      items: selected,
      action: action,
    );

    if (mounted) setState(_selected.clear);
    ref.invalidate(monthsProvider);
    if (otherMonth != null) ref.invalidate(billsInMonthProvider(otherMonth));
    try {
      final remaining = await ref.refresh(
        billsInMonthProvider(widget.month).future,
      );
      if (remaining.isEmpty) navigator.popUntil((route) => route.isFirst);
    } catch (_) {
      // The grid shows its own load error.
    }
    messenger.showSnackBar(
      SnackBar(content: Text(message(selected.length - failed, failed))),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bills = ref.watch(billsInMonthProvider(widget.month));
    final loaded = bills.value ?? const <Bill>[];

    return PopScope(
      // Back leaves selection mode first, then closes the screen.
      canPop: !_selecting,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) setState(_selected.clear);
      },
      child: Scaffold(
        appBar: _selecting
            ? _selectionAppBar(loaded)
            : AppBar(title: Text(widget.month.label)),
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
            itemBuilder: (context, i) {
              final bill = bills[i];
              return _BillCell(
                bill: bill,
                selecting: _selecting,
                selected: _selected.contains(bill.id),
                onTap: _selecting
                    ? () => _toggle(bill)
                    : () => Navigator.push(
                        context,
                        BillViewerScreen.route(widget.month, i),
                      ),
                onLongPress: _selecting ? null : () => _toggle(bill),
              );
            },
          ),
        ),
        // Adding bills isn't part of selecting; it comes back afterwards.
        floatingActionButton: _selecting
            ? null
            : AddBillButton(month: widget.month),
      ),
    );
  }

  AppBar _selectionAppBar(List<Bill> bills) {
    // In grid order, so a batch runs top to bottom.
    final selected = bills.where((b) => _selected.contains(b.id)).toList();
    final allSelected = selected.length == bills.length;
    return AppBar(
      leading: IconButton(
        icon: const Icon(Icons.close),
        tooltip: 'Cancel selection',
        onPressed: () => setState(_selected.clear),
      ),
      title: Text('${selected.length} selected'),
      actions: [
        IconButton(
          icon: const Icon(Icons.select_all),
          tooltip: 'Select all',
          onPressed: allSelected
              ? null
              : () => setState(() => _selected.addAll(bills.map((b) => b.id))),
        ),
        IconButton(
          icon: const Icon(Icons.drive_file_move_outlined),
          tooltip: 'Move',
          onPressed: () => _move(selected),
        ),
        IconButton(
          icon: const Icon(Icons.delete_outline),
          tooltip: 'Delete',
          onPressed: () => _delete(selected),
        ),
      ],
    );
  }
}

/// "1 bill" or "3 bills".
String _bills(int count) => count == 1 ? '1 bill' : '$count bills';

/// A bill in the grid: its thumbnail, then its label (note or added date)
/// on one line. In selection mode the thumbnail carries a check circle,
/// filled when the bill is selected.
class _BillCell extends StatelessWidget {
  const _BillCell({
    required this.bill,
    required this.selecting,
    required this.selected,
    required this.onTap,
    required this.onLongPress,
  });

  final Bill bill;
  final bool selecting;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return InkWell(
      onTap: onTap,
      onLongPress: onLongPress,
      borderRadius: BorderRadius.circular(AppRadius.button),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: Stack(
              fit: StackFit.expand,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(AppRadius.button),
                  child: BillThumbnail(bill: bill),
                ),
                if (selected)
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: colors.primary.withValues(alpha: 0.25),
                      border: Border.all(color: colors.primary, width: 3),
                      borderRadius: BorderRadius.circular(AppRadius.button),
                    ),
                  ),
                if (selecting)
                  Positioned(
                    top: AppSpacing.xxs,
                    right: AppSpacing.xxs,
                    child: Icon(
                      selected ? Icons.check_circle : Icons.circle_outlined,
                      color: selected ? colors.primary : colors.onPrimary,
                      shadows: const [Shadow(blurRadius: 4)],
                    ),
                  ),
              ],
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
