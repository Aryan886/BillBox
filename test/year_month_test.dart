import 'package:billbox/models/year_month.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('financial year', () {
    test('April starts a new financial year', () {
      expect(const YearMonth(2026, 4).fy, 2026);
    });

    test(
      'March and April of the same year fall in different financial years',
      () {
        expect(const YearMonth(2026, 3).fy, 2025);
        expect(const YearMonth(2026, 4).fy, 2026);
      },
    );

    test('January to March belong to the previous financial year', () {
      expect(const YearMonth(2027, 1).fy, 2026);
      expect(const YearMonth(2027, 3).fy, 2026);
    });

    test('December belongs to the financial year that started that April', () {
      expect(const YearMonth(2026, 12).fy, 2026);
    });
  });

  test('label is the short month name and year', () {
    expect(const YearMonth(2026, 4).label, 'Apr 2026');
    expect(const YearMonth(2027, 1).label, 'Jan 2027');
  });

  test('key is YYYY-MM with a zero-padded month', () {
    expect(const YearMonth(2026, 4).key, '2026-04');
    expect(const YearMonth(2026, 11).key, '2026-11');
  });

  test('ZIP folder name is the key plus the short month name', () {
    expect(const YearMonth(2026, 4).zipFolderName, '2026-04_Apr');
  });

  test('a month outside 1 to 12 is rejected', () {
    expect(() => YearMonth(2026, 13), throwsA(isA<AssertionError>()));
    expect(() => YearMonth(2026, 0), throwsA(isA<AssertionError>()));
  });
}
