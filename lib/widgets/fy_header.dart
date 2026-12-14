import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../utils/fy_utils.dart';

/// "FY 2026–27" above a financial year's months, on Home and Export.
/// An optional [trailing] widget sits at the right end of the row.
class FyHeader extends StatelessWidget {
  const FyHeader({super.key, required this.fy, this.trailing});

  final int fy;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.lg,
        AppSpacing.lg,
        AppSpacing.md,
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              fyLabel(fy),
              style: Theme.of(context).textTheme.titleLarge,
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}
