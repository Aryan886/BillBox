import 'package:flutter/material.dart';

import '../models/year_month.dart';
import '../theme/app_theme.dart';
import 'month_grid.dart';

/// Where the user chose to save a batch of bills.
typedef SaveTarget = ({YearMonth month, String? note});

/// Shows the Save to month sheet with [initialMonth] selected.
/// Returns the chosen month and note, or null if the user cancelled.
Future<SaveTarget?> showSaveToMonthSheet(
  BuildContext context, {
  required YearMonth initialMonth,
}) {
  return showModalBottomSheet<SaveTarget>(
    context: context,
    // Lets the sheet grow past half the screen and move up with the keyboard.
    isScrollControlled: true,
    builder: (_) => _SaveToMonthSheet(initialMonth: initialMonth),
  );
}

class _SaveToMonthSheet extends StatefulWidget {
  const _SaveToMonthSheet({required this.initialMonth});

  final YearMonth initialMonth;

  @override
  State<_SaveToMonthSheet> createState() => _SaveToMonthSheetState();
}

class _SaveToMonthSheetState extends State<_SaveToMonthSheet> {
  late YearMonth _selected = widget.initialMonth;
  final _note = TextEditingController();

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  void _save() {
    final note = _note.text.trim();
    Navigator.pop<SaveTarget>(context, (
      month: _selected,
      note: note.isEmpty ? null : note,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return SafeArea(
      child: SingleChildScrollView(
        // Keeps the note field and Save button above the keyboard. No top
        // padding: the sheet's drag handle already sits there.
        padding: EdgeInsets.fromLTRB(
          AppSpacing.s2xl,
          0,
          AppSpacing.s2xl,
          AppSpacing.s2xl + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Save to month', style: textTheme.titleLarge),
            const SizedBox(height: AppSpacing.md),
            MonthGrid(
              selected: _selected,
              onSelected: (month) => setState(() => _selected = month),
            ),
            const SizedBox(height: AppSpacing.lg),
            TextField(
              controller: _note,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Note (optional)',
                hintText: 'e.g. Electricity',
              ),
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
                  onPressed: _save,
                  child: Text('Save to ${_selected.label}'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
