import 'package:flutter/material.dart';

import '../models/bill_category.dart';
import '../theme/app_theme.dart';

/// The three bill categories as single-select chips, under a "Category"
/// heading. [selected] may be null: then no chip is on.
class CategoryChips extends StatelessWidget {
  const CategoryChips({
    super.key,
    required this.selected,
    required this.onSelected,
  });

  final BillCategory? selected;
  final ValueChanged<BillCategory> onSelected;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Category', style: Theme.of(context).textTheme.titleSmall),
        const SizedBox(height: AppSpacing.xs),
        Wrap(
          spacing: AppSpacing.xs,
          children: [
            for (final category in BillCategory.values)
              ChoiceChip(
                label: Text(category.label),
                selected: category == selected,
                onSelected: (_) => onSelected(category),
              ),
          ],
        ),
      ],
    );
  }
}
