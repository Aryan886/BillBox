import 'year_month.dart';

/// The kind of bill, which the CA handles differently. Every bill has one.
/// Listed in display order; stored in the database by enum name.
enum BillCategory {
  gst('GST'),
  kaccha('Kaccha bill'),
  clientReceipt('Client Receipt');

  const BillCategory(this.label);

  /// The name shown on screen, which is also the category's folder name in
  /// an exported ZIP.
  final String label;
}

/// "Apr 2026 · GST": where a bill is filed, for titles and snackbars.
String placeLabel(YearMonth month, BillCategory category) =>
    '${month.label} · ${category.label}';
