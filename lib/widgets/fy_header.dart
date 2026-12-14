import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../utils/fy_utils.dart';

/// "FY 2026–27" above a financial year's months, on Home and Export.
class FyHeader extends StatelessWidget {
  const FyHeader({super.key, required this.fy});

  final int fy;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.lg,
        AppSpacing.lg,
        AppSpacing.md,
      ),
      child: Text(fyLabel(fy), style: Theme.of(context).textTheme.titleLarge),
    );
  }
}
