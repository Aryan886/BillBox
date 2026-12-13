import 'package:flutter/material.dart';

import '../models/year_month.dart';
import '../theme/app_theme.dart';
import '../utils/fy_utils.dart';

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
  late int _fy = widget.initialMonth.fy;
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
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                IconButton(
                  tooltip: 'Previous financial year',
                  icon: const Icon(Icons.chevron_left),
                  onPressed: () => setState(() => _fy--),
                ),
                Text(fyLabel(_fy), style: textTheme.titleMedium),
                IconButton(
                  tooltip: 'Next financial year',
                  icon: const Icon(Icons.chevron_right),
                  onPressed: () => setState(() => _fy++),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.xs),
            // 3 columns, so each row is one quarter of the financial year.
            GridView.count(
              crossAxisCount: 3,
              shrinkWrap: true,
              // The sheet itself scrolls; the grid must not grab the drag.
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: AppSpacing.xs,
              crossAxisSpacing: AppSpacing.xs,
              childAspectRatio: 2.4,
              children: [
                for (final month in monthsInFy(_fy))
                  _MonthTile(
                    label: month.shortName,
                    selected: month == _selected,
                    onTap: () => setState(() => _selected = month),
                  ),
              ],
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

/// One month in the grid: white with a hairline border; when selected, a soft
/// grey fill with an ink border. Black stays reserved for the Save button,
/// the sheet's main action. 8px corners like other controls.
class _MonthTile extends StatelessWidget {
  const _MonthTile({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? AppColors.canvasSoft : AppColors.canvas,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.button),
          side: selected
              ? const BorderSide(color: AppColors.ink, width: 1.5)
              : const BorderSide(color: AppColors.hairline),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Center(
            child: Text(label, style: Theme.of(context).textTheme.labelLarge),
          ),
        ),
      ),
    );
  }
}
