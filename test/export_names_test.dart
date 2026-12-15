import 'package:billbox/models/bill.dart';
import 'package:billbox/models/bill_category.dart';
import 'package:billbox/models/year_month.dart';
import 'package:billbox/utils/export_names.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  var nextId = 0;

  /// A bill filed under [month], added on [added].
  Bill bill(
    YearMonth month,
    DateTime added, {
    String? note,
    BillFileType type = BillFileType.image,
    BillCategory category = BillCategory.gst,
  }) {
    final id = 'bill${nextId++}';
    final extension = type == BillFileType.pdf ? 'pdf' : 'jpg';
    return Bill(
      id: id,
      month: month,
      category: category,
      filePath: 'bills/${month.key}/$id.$extension',
      fileType: type,
      source: BillSource.gallery,
      note: note,
      addedAt: added.millisecondsSinceEpoch,
      sizeBytes: 1,
    );
  }

  List<String> pathsFor(List<Bill> bills) =>
      zipEntriesFor(bills).map((entry) => entry.zipPath).toList();

  const april = YearMonth(2026, 4);
  const may = YearMonth(2026, 5);

  group('zipEntriesFor', () {
    test('bills with a note go in a folder named after it', () {
      expect(
        pathsFor([
          bill(april, DateTime(2026, 4, 3), note: 'Electricity'),
          bill(april, DateTime(2026, 4, 5), note: 'Food'),
          bill(april, DateTime(2026, 4, 12), note: 'Electricity'),
        ]),
        [
          '2026-04_Apr/GST/Electricity/2026-04-03_01.jpg',
          '2026-04_Apr/GST/Food/2026-04-05_01.jpg',
          '2026-04_Apr/GST/Electricity/2026-04-12_02.jpg',
        ],
      );
    });

    test('bills without a note sit loose in the category folder', () {
      expect(
        pathsFor([
          bill(april, DateTime(2026, 4, 3)),
          bill(april, DateTime(2026, 4, 4), note: 'Rent'),
          bill(april, DateTime(2026, 4, 7)),
        ]),
        [
          '2026-04_Apr/GST/2026-04-03_01.jpg',
          '2026-04_Apr/GST/Rent/2026-04-04_01.jpg',
          '2026-04_Apr/GST/2026-04-07_02.jpg',
        ],
      );
    });

    test('each category with bills gets its own folder and counters', () {
      expect(
        pathsFor([
          bill(april, DateTime(2026, 4, 3), note: 'Rent'),
          bill(
            april,
            DateTime(2026, 4, 4),
            note: 'Rent',
            category: BillCategory.kaccha,
          ),
          bill(april, DateTime(2026, 4, 5)),
        ]),
        // No bills are Client Receipts, so that folder never appears.
        [
          '2026-04_Apr/GST/Rent/2026-04-03_01.jpg',
          '2026-04_Apr/Kaccha bill/Rent/2026-04-04_01.jpg',
          '2026-04_Apr/GST/2026-04-05_01.jpg',
        ],
      );
    });

    test('PDFs keep their .pdf extension', () {
      expect(
        pathsFor([bill(april, DateTime(2026, 4, 3), type: BillFileType.pdf)]),
        ['2026-04_Apr/GST/2026-04-03_01.pdf'],
      );
    });

    test('each month has its own folders and counters', () {
      expect(
        pathsFor([
          bill(april, DateTime(2026, 4, 3), note: 'Rent'),
          bill(may, DateTime(2026, 5, 3), note: 'Rent'),
        ]),
        [
          '2026-04_Apr/GST/Rent/2026-04-03_01.jpg',
          '2026-05_May/GST/Rent/2026-05-03_01.jpg',
        ],
      );
    });

    test('notes differing only in case and spacing share the earliest '
        "bill's folder", () {
      expect(
        pathsFor([
          bill(april, DateTime(2026, 4, 3), note: 'Mobile  bill'),
          bill(april, DateTime(2026, 4, 4), note: ' MOBILE BILL '),
          bill(april, DateTime(2026, 4, 5), note: 'mobile bill'),
        ]),
        [
          '2026-04_Apr/GST/Mobile bill/2026-04-03_01.jpg',
          '2026-04_Apr/GST/Mobile bill/2026-04-04_02.jpg',
          '2026-04_Apr/GST/Mobile bill/2026-04-05_03.jpg',
        ],
      );
    });

    test('the file is named by the day it was added, even in another '
        'month', () {
      // Filed under April, added in December.
      expect(pathsFor([bill(april, DateTime(2026, 12, 14))]), [
        '2026-04_Apr/GST/2026-12-14_01.jpg',
      ]);
    });

    test('characters file systems refuse become _', () {
      expect(
        pathsFor([bill(april, DateTime(2026, 4, 3), note: 'Gas/Water: Q1?')]),
        ['2026-04_Apr/GST/Gas_Water_ Q1_/2026-04-03_01.jpg'],
      );
    });

    test('a note of only dots or spaces makes no folder', () {
      expect(
        pathsFor([
          bill(april, DateTime(2026, 4, 3), note: '..'),
          bill(april, DateTime(2026, 4, 4), note: '   '),
        ]),
        [
          '2026-04_Apr/GST/2026-04-03_01.jpg',
          '2026-04_Apr/GST/2026-04-04_02.jpg',
        ],
      );
    });

    test('long notes are cut to 50 characters', () {
      final note = 'A' * 80;
      expect(pathsFor([bill(april, DateTime(2026, 4, 3), note: note)]), [
        '2026-04_Apr/GST/${'A' * 50}/2026-04-03_01.jpg',
      ]);
    });
  });

  group('zipNameFor', () {
    test('spans the first to the last month', () {
      expect(
        zipNameFor([april, may, const YearMonth(2027, 3)]),
        'BillBox_2026-04_to_2027-03.zip',
      );
    });

    test('names a single month once', () {
      expect(zipNameFor([april]), 'BillBox_2026-04.zip');
    });
  });
}
