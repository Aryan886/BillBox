/// Helpers for Indian financial years (April to March).
///
/// A financial year is identified by the year it starts in:
/// FY 2025 runs from April 2025 to March 2026.
library;

import '../models/month_summary.dart';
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

/// One financial year's month folders, newest first.
typedef FySection = ({int fy, List<MonthSummary> months});

/// Splits [months] (newest first) into one section per financial year.
/// Months of one FY are next to each other in that order, so each new FY
/// starts a new section and the sections come out newest first too.
List<FySection> groupByFy(List<MonthSummary> months) {
  final sections = <FySection>[];
  for (final summary in months) {
    final fy = summary.month.fy;
    if (sections.isEmpty || sections.last.fy != fy) {
      sections.add((fy: fy, months: []));
    }
    sections.last.months.add(summary);
  }
  return sections;
}
