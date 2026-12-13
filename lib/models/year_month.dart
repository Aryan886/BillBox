/// A calendar month, e.g. YearMonth(2026, 4) is April 2026.
class YearMonth {
  const YearMonth(this.year, this.month)
    : assert(month >= 1 && month <= 12, 'month must be 1-12');

  /// The month that [date] falls in.
  YearMonth.of(DateTime date) : this(date.year, date.month);

  final int year;

  /// 1 = January ... 12 = December.
  final int month;

  /// The financial year (April to March) this month belongs to,
  /// named by the year it starts in: April 2026 to March 2027 is FY 2026.
  int get fy => month >= 4 ? year : year - 1;

  // Hardcoded English names keep labels and export file names identical
  // whatever language the phone is set to.
  static const _shortNames = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];

  /// Short month name, e.g. "Apr".
  String get shortName => _shortNames[month - 1];

  /// "Apr 2026": shown on month tiles and in the "Saved to" snackbar.
  String get label => '$shortName $year';

  /// "2026-04": the storage folder name (bills/2026-04/). Sorts correctly as text.
  String get key => '$year-${month.toString().padLeft(2, '0')}';

  /// "2026-04_Apr": the folder for this month inside an exported ZIP.
  String get zipFolderName => '${key}_$shortName';

  // Two YearMonths with the same year and month are equal, so they can be
  // compared with == and used as Map keys / in Sets.
  @override
  bool operator ==(Object other) =>
      other is YearMonth && other.year == year && other.month == month;

  @override
  int get hashCode => Object.hash(year, month);

  @override
  String toString() => 'YearMonth($year, $month)';
}
