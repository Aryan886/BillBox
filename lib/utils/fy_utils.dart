/// Helpers for Indian financial years (April to March).
///
/// A financial year is identified by the year it starts in:
/// FY 2025 runs from April 2025 to March 2026.
library;

import '../models/year_month.dart';

/// The 12 months of financial year [fy], April first, March last.
List<YearMonth> monthsInFy(int fy) {
  return [
    for (var m = 4; m <= 12; m++) YearMonth(fy, m),
    for (var m = 1; m <= 3; m++) YearMonth(fy + 1, m),
  ];
}

/// "FY 2025–26" for [fy] 2025.
String fyLabel(int fy) {
  final endShort = ((fy + 1) % 100).toString().padLeft(2, '0');
  return 'FY $fy–$endShort';
}
