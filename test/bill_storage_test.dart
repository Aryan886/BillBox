import 'dart:io';

import 'package:billbox/data/bill_repository.dart';
import 'package:billbox/data/database.dart';
import 'package:billbox/models/bill.dart';
import 'package:billbox/models/bill_category.dart';
import 'package:billbox/models/year_month.dart';
import 'package:billbox/services/bill_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

const dec2026 = YearMonth(2026, 12);
const nov2026 = YearMonth(2026, 11);

void main() {
  late Database db;
  late BillRepository repo;
  late Directory docsDir;
  late BillStorage storage;

  setUpAll(sqfliteFfiInit);

  setUp(() async {
    db = await openBillDatabase(databaseFactoryFfi, inMemoryDatabasePath);
    repo = BillRepository(db);
    docsDir = await Directory.systemTemp.createTemp('billbox_storage_test_');
    storage = BillStorage(repository: repo, docsDir: docsDir);
  });

  tearDown(() async {
    await db.close();
    await docsDir.delete(recursive: true);
  });

  File fileOf(String relativePath) => File(p.join(docsDir.path, relativePath));

  /// A bill in Dec 2026 with its file written to disk. Added to the
  /// database unless [inDb] is false.
  Future<Bill> storedBill({bool inDb = true}) async {
    const bill = Bill(
      id: 'abc',
      month: dec2026,
      category: BillCategory.gst,
      filePath: 'bills/2026-12/abc.jpg',
      fileType: BillFileType.image,
      source: BillSource.camera,
      addedAt: 0,
      sizeBytes: 3,
    );
    final file = fileOf(bill.filePath);
    await file.parent.create(recursive: true);
    await file.writeAsBytes([1, 2, 3]);
    if (inDb) await repo.add(bill);
    return bill;
  }

  group('move', () {
    test(
      "moves the file into the new month's folder and refiles the bill",
      () async {
        final bill = await storedBill();

        await storage.move(bill, nov2026, BillCategory.gst);

        expect(fileOf('bills/2026-12/abc.jpg').existsSync(), isFalse);
        expect(fileOf('bills/2026-11/abc.jpg').readAsBytesSync(), [1, 2, 3]);
        expect(await repo.billsIn(dec2026), isEmpty);
        final moved = (await repo.billsIn(nov2026)).single;
        expect(moved.filePath, 'bills/2026-11/abc.jpg');
        expect(moved.category, BillCategory.gst);
      },
    );

    test('can change the month and the category at once', () async {
      final bill = await storedBill();

      await storage.move(bill, nov2026, BillCategory.clientReceipt);

      final moved = (await repo.billsIn(nov2026)).single;
      expect(moved.category, BillCategory.clientReceipt);
      expect(fileOf('bills/2026-11/abc.jpg').existsSync(), isTrue);
    });

    test('changing only the category leaves the file where it was', () async {
      final bill = await storedBill();

      await storage.move(bill, dec2026, BillCategory.kaccha);

      final moved = (await repo.billsIn(dec2026)).single;
      expect(moved.category, BillCategory.kaccha);
      expect(moved.filePath, 'bills/2026-12/abc.jpg');
      expect(fileOf('bills/2026-12/abc.jpg').readAsBytesSync(), [1, 2, 3]);
    });

    test('changing only the category of a missing bill throws', () async {
      final bill = await storedBill(inDb: false);

      await expectLater(
        storage.move(bill, dec2026, BillCategory.kaccha),
        throwsA(isA<BillNotFoundException>()),
      );
      expect(fileOf('bills/2026-12/abc.jpg').existsSync(), isTrue);
    });

    test('if the database update fails, the file is moved back', () async {
      // Not in the database, so the update throws BillNotFoundException.
      final bill = await storedBill(inDb: false);

      await expectLater(
        storage.move(bill, nov2026, BillCategory.gst),
        throwsA(isA<BillNotFoundException>()),
      );

      expect(fileOf('bills/2026-12/abc.jpg').existsSync(), isTrue);
      expect(fileOf('bills/2026-11/abc.jpg').existsSync(), isFalse);
    });
  });

  group('delete', () {
    test('removes the database row and the file', () async {
      final bill = await storedBill();

      await storage.delete(bill);

      expect(await repo.billsIn(dec2026), isEmpty);
      expect(fileOf(bill.filePath).existsSync(), isFalse);
    });

    test('succeeds when the file is already gone', () async {
      final bill = await storedBill();
      await fileOf(bill.filePath).delete();

      await storage.delete(bill);

      expect(await repo.billsIn(dec2026), isEmpty);
    });

    test('keeps the file if the database row cannot be removed', () async {
      final bill = await storedBill(inDb: false);

      await expectLater(
        storage.delete(bill),
        throwsA(isA<BillNotFoundException>()),
      );

      expect(fileOf(bill.filePath).existsSync(), isTrue);
    });
  });
}
