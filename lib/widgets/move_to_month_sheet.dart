import 'package:flutter/material.dart';

import '../models/year_month.dart';
import '../theme/app_theme.dart';
import 'month_grid.dart';

/// Shows the Move to month sheet for a bill filed under [currentMonth].
/// Returns the month picked, or null if the user cancelled.
Future<YearMonth?> showMoveToMonthSheet(
  BuildContext context, {
  required YearMonth currentMonth,
}) {
  return showModalBottomSheet<YearMonth>(
    context: context,
    isScrollControlled: true,
    builder: (_) => _MoveToMonthSheet(currentMonth: currentMonth),
  );
}

class _MoveToMonthSheet extends StatefulWidget {
  const _MoveToMonthSheet({required this.currentMonth});

  final YearMonth currentMonth;

  @override
  State<_MoveToMonthSheet> createState() => _MoveToMonthSheetState();
}

class _MoveToMonthSheetState extends State<_MoveToMonthSheet> {
  late YearMonth _selected = widget.currentMonth;

  @override
  Widget build(BuildContext context) {
    // The bill's own month starts selected; moving there would do nothing.
    final moved = _selected != widget.currentMonth;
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
            Text(
              'Move to month',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: AppSpacing.md),
            MonthGrid(
              selected: _selected,
              onSelected: (month) => setState(() => _selected = month),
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
                FilledButton(
                  onPressed: moved
                      ? () => Navigator.pop<YearMonth>(context, _selected)
                      : null,
                  child: Text('Move to ${_selected.label}'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
