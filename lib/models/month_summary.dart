import 'bill.dart';
import 'year_month.dart';

/// One month folder on the home screen. Derived from the bills table,
/// never stored: a month with no bills simply has no summary.
class MonthSummary {
  const MonthSummary({
    required this.month,
    required this.billCount,
    required this.latestBill,
  });

  final YearMonth month;
  final int billCount;

  /// The month's most recently added bill, used as the tile thumbnail.
  final Bill latestBill;
}
