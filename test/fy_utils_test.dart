import 'package:billbox/models/year_month.dart';
import 'package:billbox/utils/fy_utils.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('fyLabel', () {
    test('shows the start year and the short end year', () {
      expect(fyLabel(2025), 'FY 2025–26');
    });

    test('pads the end year across a century', () {
      expect(fyLabel(2099), 'FY 2099–00');
    });
  });

  test('monthsInFy lists April to March of the next year', () {
    expect(monthsInFy(2026), const [
      YearMonth(2026, 4),
      YearMonth(2026, 5),
      YearMonth(2026, 6),
      YearMonth(2026, 7),
      YearMonth(2026, 8),
      YearMonth(2026, 9),
      YearMonth(2026, 10),
      YearMonth(2026, 11),
      YearMonth(2026, 12),
      YearMonth(2027, 1),
      YearMonth(2027, 2),
      YearMonth(2027, 3),
    ]);
  });
}
