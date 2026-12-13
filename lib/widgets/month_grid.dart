import 'package:flutter/material.dart';

import '../models/year_month.dart';
import '../theme/app_theme.dart';
import '../utils/fy_utils.dart';

/// Picks a month: `‹ FY 2026–27 ›` arrows above a 4×3 grid of that
/// financial year's months, Apr to Mar. Any month can be picked, future
/// ones included. Used by the Save to month and Move to month sheets.
class MonthGrid extends StatefulWidget {
  const MonthGrid({
    super.key,
    required this.selected,
    required this.onSelected,
  });

  /// The highlighted month. The grid opens on its financial year.
  final YearMonth selected;

  final ValueChanged<YearMonth> onSelected;

  @override
  State<MonthGrid> createState() => _MonthGridState();
}

class _MonthGridState extends State<MonthGrid> {
  /// The financial year shown, changed by the arrows.
  late int _fy = widget.selected.fy;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            IconButton(
              tooltip: 'Previous financial year',
              icon: const Icon(Icons.chevron_left),
              onPressed: () => setState(() => _fy--),
            ),
            Text(fyLabel(_fy), style: Theme.of(context).textTheme.titleMedium),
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
                selected: month == widget.selected,
                onTap: () => widget.onSelected(month),
              ),
          ],
        ),
      ],
    );
  }
}

/// One month in the grid: white with a hairline border; when selected, a soft
/// grey fill with an ink border. Black stays reserved for the sheet's main
/// button. 8px corners like other controls.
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
