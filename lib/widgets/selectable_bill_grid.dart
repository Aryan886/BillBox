import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/providers.dart';
import '../models/bill.dart';
import '../models/bill_category.dart';
import '../models/year_month.dart';
import '../screens/bill_viewer_screen.dart';
import '../screens/category_screen.dart';
import '../theme/app_theme.dart';
import '../utils/bill_count.dart';
import '../utils/label_folders.dart';
import 'add_bill_button.dart';
import 'batch_progress.dart';
import 'bill_dialogs.dart';
import 'bill_thumbnail.dart';
import 'empty_state.dart';
import 'move_sheet.dart';

/// A screen listing the bills of one [folder] as a 3-column grid of
/// thumbnails, oldest first, under optional [header] slivers. Tapping a
/// bill opens it in the viewer. Used by the category screen (its loose
/// bills, under the label folders) and the label screen.
///
/// Long-pressing a bill starts selection mode: taps then select and
/// unselect bills, and the app bar offers Select all, Move and Delete for
/// the selected ones. Back (or the close button) leaves selection mode.
/// A selection never leaves [folder], so it is always one category.
class SelectableBillGrid extends ConsumerStatefulWidget {
  const SelectableBillGrid({
    super.key,
    required this.folder,
    required this.title,
    this.header,
  });

  final BillFolder folder;

  /// The app bar title when not selecting, built from the label groups of
  /// the folder's category.
  final Widget Function(LabelGroups groups) title;

  /// Slivers shown above the bills, built from the label groups of the
  /// folder's category.
  final List<Widget> Function(LabelGroups groups)? header;

  @override
  ConsumerState<SelectableBillGrid> createState() => _SelectableBillGridState();
}

class _SelectableBillGridState extends ConsumerState<SelectableBillGrid> {
  /// Ids of the selected bills. Selection mode is on while any of them
  /// are in the folder's bills; ids that dropped out of it don't count.
  final _selected = <String>{};

  void _toggle(Bill bill) {
    setState(() {
      if (!_selected.remove(bill.id)) _selected.add(bill.id);
    });
  }

  Future<void> _move(List<Bill> selected) async {
    final target = await showMoveSheet(
      context,
      currentMonth: widget.folder.month,
      currentCategory: widget.folder.category,
    );
    if (target == null || !mounted) return;
    final place = placeLabel(target.month, target.category);
    await _runOnSelected(
      selected,
      verb: 'Moving',
      action: (bill) => ref
          .read(billStorageProvider)
          .move(bill, target.month, target.category),
      otherMonth: target.month,
      message: (done, failed) => batchMessage(
        done: done,
        failed: failed,
        allDone: 'Moved ${billCountLabel(done)} to $place',
        noneDone: "Couldn't move ${billCountLabel(failed)}",
        someDone: 'moved to $place',
      ),
    );
  }

  Future<void> _delete(List<Bill> selected) async {
    if (!await confirmDeleteBills(context, count: selected.length)) return;
    if (!mounted) return;
    await _runOnSelected(
      selected,
      verb: 'Deleting',
      action: (bill) => ref.read(billStorageProvider).delete(bill),
      message: (done, failed) => batchMessage(
        done: done,
        failed: failed,
        allDone: 'Deleted ${billCountLabel(done)}',
        noneDone: "Couldn't delete ${billCountLabel(failed)}",
        someDone: 'deleted',
      ),
    );
  }

  /// Runs [action] on each [selected] bill behind a "Moving 2 of 5…" dialog,
  /// skipping failures. Then leaves selection mode, reloads the bill lists
  /// and shows [message] for how many were done and how many failed.
  /// [otherMonth] is a second month the action changed (where bills were
  /// moved to).
  ///
  /// If the folder is left empty, the app goes back to the category screen
  /// (or Home, if the whole month is empty); see
  /// [CategoryScreen.leaveIfEmptied].
  Future<void> _runOnSelected(
    List<Bill> selected, {
    required String verb,
    required Future<void> Function(Bill bill) action,
    required String Function(int done, int failed) message,
    YearMonth? otherMonth,
  }) async {
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    // Queued, so a share that arrives meanwhile waits for this batch.
    final errors = await ref
        .read(batchQueueProvider)
        .run(
          () =>
              runBatch(navigator, verb: verb, items: selected, action: action),
        );

    if (mounted) setState(_selected.clear);
    ref.invalidate(monthsProvider);
    if (otherMonth != null) ref.invalidate(billsInMonthProvider(otherMonth));
    try {
      final monthBills = await ref.refresh(
        billsInMonthProvider(widget.folder.month).future,
      );
      CategoryScreen.leaveIfEmptied(
        navigator,
        monthEmpty: monthBills.isEmpty,
        folderEmpty: widget.folder.billsIn(monthBills).isEmpty,
      );
    } catch (_) {
      // The grid shows its own load error.
    }
    messenger.showSnackBar(
      SnackBar(
        content: Text(message(selected.length - errors.length, errors.length)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final monthBills = ref.watch(billsInMonthProvider(widget.folder.month));
    final groups = labelGroupsOf(
      monthBills.value ?? const [],
      widget.folder.category,
    );
    final bills = widget.folder.billsFrom(groups);
    // In grid order, so a batch runs top to bottom.
    final selected = bills.where((b) => _selected.contains(b.id)).toList();
    final selecting = selected.isNotEmpty;

    return PopScope(
      // Back leaves selection mode first, then closes the screen.
      canPop: !selecting,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) setState(_selected.clear);
      },
      child: Scaffold(
        appBar: selecting
            ? _selectionAppBar(bills, selected)
            : AppBar(title: widget.title(groups)),
        body: monthBills.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (_, _) => LoadErrorState(
            onRetry: () =>
                ref.invalidate(billsInMonthProvider(widget.folder.month)),
          ),
          data: (_) => CustomScrollView(
            slivers: [
              ...?widget.header?.call(groups),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.lg,
                  AppSpacing.lg,
                  AppSpacing.lg,
                  AddBillButton.clearance,
                ),
                sliver: SliverGrid.builder(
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
                      selecting: selecting,
                      selected: _selected.contains(bill.id),
                      onTap: selecting
                          ? () => _toggle(bill)
                          : () => Navigator.push(
                              context,
                              BillViewerScreen.route(widget.folder, i),
                            ),
                      onLongPress: selecting ? null : () => _toggle(bill),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
        // Adding bills isn't part of selecting; it comes back afterwards.
        floatingActionButton: selecting
            ? null
            : AddBillButton(
                month: widget.folder.month,
                category: widget.folder.category,
              ),
      ),
    );
  }

  /// The app bar while selecting: [selected] out of [bills].
  AppBar _selectionAppBar(List<Bill> bills, List<Bill> selected) {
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
