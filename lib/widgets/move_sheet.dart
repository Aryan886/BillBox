import 'package:flutter/material.dart';

import '../models/bill_category.dart';
import '../models/year_month.dart';
import '../theme/app_theme.dart';
import 'category_chips.dart';
import 'month_grid.dart';

/// Where the user chose to move bills.
typedef MoveTarget = ({YearMonth month, BillCategory category});

/// Shows the Move sheet for bills filed under [currentMonth] and
/// [currentCategory], both preselected. Returns the month and category
/// picked, or null if the user cancelled.
Future<MoveTarget?> showMoveSheet(
  BuildContext context, {
  required YearMonth currentMonth,
  required BillCategory currentCategory,
}) {
  return showModalBottomSheet<MoveTarget>(
    context: context,
    isScrollControlled: true,
    builder: (_) => _MoveSheet(
      currentMonth: currentMonth,
      currentCategory: currentCategory,
    ),
  );
}

class _MoveSheet extends StatefulWidget {
  const _MoveSheet({required this.currentMonth, required this.currentCategory});

  final YearMonth currentMonth;
  final BillCategory currentCategory;

  @override
  State<_MoveSheet> createState() => _MoveSheetState();
}

class _MoveSheetState extends State<_MoveSheet> {
  late YearMonth _month = widget.currentMonth;
  late BillCategory _category = widget.currentCategory;

  @override
  Widget build(BuildContext context) {
    // The bills' own place starts selected; moving there would do nothing.
    final moved =
        _month != widget.currentMonth || _category != widget.currentCategory;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.s2xl,
          0,
          AppSpacing.s2xl,
          AppSpacing.s2xl,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Move bills', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: AppSpacing.md),
            MonthGrid(
              selected: _month,
              onSelected: (month) => setState(() => _month = month),
            ),
            const SizedBox(height: AppSpacing.lg),
            CategoryChips(
              selected: _category,
              onSelected: (category) => setState(() => _category = category),
            ),
            const SizedBox(height: AppSpacing.s2xl),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Cancel'),
                ),
                const SizedBox(width: AppSpacing.xs),
                // Shrinks on a narrow screen instead of overflowing: the
                // label can be as long as "Move to Dec 2026 · Client Receipt".
                Flexible(
                  child: FilledButton(
                    onPressed: moved
                        ? () => Navigator.pop<MoveTarget>(context, (
                            month: _month,
                            category: _category,
                          ))
                        : null,
                    child: Text(
                      'Move to ${placeLabel(_month, _category)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
