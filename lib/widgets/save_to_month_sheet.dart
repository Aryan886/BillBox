import 'package:flutter/material.dart';

import '../models/year_month.dart';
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
    return SafeArea(
      child: SingleChildScrollView(
        // Keeps the note field and Save button above the keyboard.
        padding: EdgeInsets.fromLTRB(
          16,
          16,
          16,
          16 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                IconButton(
                  tooltip: 'Previous financial year',
                  icon: const Icon(Icons.chevron_left),
                  onPressed: () => setState(() => _fy--),
                ),
                Text(
                  fyLabel(_fy),
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                IconButton(
                  tooltip: 'Next financial year',
                  icon: const Icon(Icons.chevron_right),
                  onPressed: () => setState(() => _fy++),
                ),
              ],
            ),
            const SizedBox(height: 8),
            // 3 columns, so each row is one quarter of the financial year.
            GridView.count(
              crossAxisCount: 3,
              shrinkWrap: true,
              // The sheet itself scrolls; the grid must not grab the drag.
              physics: const NeverScrollableScrollPhysics(),
              childAspectRatio: 2.5,
              children: [
                for (final month in monthsInFy(_fy))
                  Center(
                    child: ChoiceChip(
                      label: Text(month.shortName),
                      showCheckmark: false,
                      selected: month == _selected,
                      onSelected: (_) => setState(() => _selected = month),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _note,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Note (optional)',
                hintText: 'e.g. Electricity',
              ),
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Cancel'),
                ),
                const SizedBox(width: 8),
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
