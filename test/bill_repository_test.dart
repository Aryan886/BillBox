import 'package:billbox/data/bill_repository.dart';
import 'package:billbox/data/database.dart';
import 'package:billbox/models/bill.dart';
import 'package:billbox/models/bill_category.dart';
import 'package:billbox/models/year_month.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

const apr2026 = YearMonth(2026, 4);

/// A bill with sensible defaults; tests override only what they care about.
Bill makeBill({
  String id = 'bill-1',
  YearMonth month = apr2026,
  BillCategory category = BillCategory.gst,
  String? filePath,
  BillFileType fileType = BillFileType.image,
  BillSource source = BillSource.gallery,
  String? note,
  int addedAt = 1775000000000,
  int sizeBytes = 120000,
}) {
  return Bill(
    id: id,
    month: month,
    category: category,
    filePath: filePath ?? 'bills/${month.key}/$id.jpg',
    fileType: fileType,
    source: source,
    note: note,
    addedAt: addedAt,
    sizeBytes: sizeBytes,
  );
}

void main() {
  late Database db;
  late BillRepository repo;

  setUpAll(sqfliteFfiInit);

  setUp(() async {
    // A fresh in-memory database for every test, running real SQLite on this PC.
    db = await openBillDatabase(databaseFactoryFfi, inMemoryDatabasePath);
    repo = BillRepository(db);
  });

  tearDown(() => db.close());

  test(
    'an added bill can be read back from its month with every field',
    () async {
      final bill = makeBill(
        id: 'abc',
        category: BillCategory.clientReceipt,
        filePath: 'bills/2026-04/abc.pdf',
        fileType: BillFileType.pdf,
        source: BillSource.share,
        note: 'Electricity',
        addedAt: 1775001234567,
        sizeBytes: 98765,
      );

      await repo.add(bill);

      final bills = await repo.billsIn(apr2026);
      expect(bills, hasLength(1));
      final saved = bills.single;
      expect(saved.id, 'abc');
      expect(saved.month, apr2026);
      expect(saved.category, BillCategory.clientReceipt);
      expect(saved.filePath, 'bills/2026-04/abc.pdf');
      expect(saved.fileType, BillFileType.pdf);
      expect(saved.source, BillSource.share);
      expect(saved.note, 'Electricity');
      expect(saved.addedAt, 1775001234567);
      expect(saved.sizeBytes, 98765);
    },
  );

  test('billsIn returns only that month, oldest first', () async {
    await repo.add(makeBill(id: 'apr-late', addedAt: 3000));
    await repo.add(
      makeBill(id: 'may', month: const YearMonth(2026, 5), addedAt: 2000),
    );
    await repo.add(makeBill(id: 'apr-early', addedAt: 1000));

    final bills = await repo.billsIn(apr2026);

    expect(bills.map((b) => b.id), ['apr-early', 'apr-late']);
  });

  group('months', () {
    test(
      'lists only months that have bills, newest first, with counts',
      () async {
        await repo.add(makeBill(id: 'a1', month: apr2026));
        await repo.add(makeBill(id: 'a2', month: apr2026));
        await repo.add(makeBill(id: 'm1', month: const YearMonth(2026, 3)));
        await repo.add(makeBill(id: 'j1', month: const YearMonth(2027, 1)));

        final months = await repo.months();

        expect(months.map((m) => (m.month.label, m.billCount)), [
          ('Jan 2027', 1),
          ('Apr 2026', 2),
          ('Mar 2026', 1),
        ]);
      },
    );

    test(
      'each month carries its most recently added bill for the thumbnail',
      () async {
        await repo.add(makeBill(id: 'old', addedAt: 1000));
        await repo.add(makeBill(id: 'newest', addedAt: 3000));
        await repo.add(makeBill(id: 'middle', addedAt: 2000));

        final months = await repo.months();

        expect(months.single.latestBill.id, 'newest');
      },
    );
  });

  test('a moved bill is listed under its new month and category with its new '
      'file path', () async {
    const may2026 = YearMonth(2026, 5);
    await repo.add(makeBill(id: 'x', filePath: 'bills/2026-04/x.jpg'));

    await repo.moveTo(
      'x',
      may2026,
      BillCategory.kaccha,
      filePath: 'bills/2026-05/x.jpg',
    );

    expect(await repo.billsIn(apr2026), isEmpty);
    final moved = (await repo.billsIn(may2026)).single;
    expect(
      (moved.id, moved.category, moved.filePath),
      ('x', BillCategory.kaccha, 'bills/2026-05/x.jpg'),
    );
  });

  test('moving a bill that does not exist throws, so the caller can undo the file move', () async {
    expect(
      repo.moveTo(
        'missing',
        apr2026,
        BillCategory.gst,
        filePath: 'bills/2026-04/missing.jpg',
      ),
      throwsA(isA<BillNotFoundException>()),
    );
  });

  group('updateNote', () {
    test('changes the note', () async {
      await repo.add(makeBill(id: 'n', note: 'Amazon'));

      await repo.updateNote('n', 'Electricity');

      expect((await repo.billsIn(apr2026)).single.note, 'Electricity');
    });

    test('null clears the note', () async {
      await repo.add(makeBill(id: 'n', note: 'Amazon'));

      await repo.updateNote('n', null);

      expect((await repo.billsIn(apr2026)).single.note, isNull);
    });

    test('throws for a bill that does not exist', () async {
      expect(
        repo.updateNote('missing', 'Electricity'),
        throwsA(isA<BillNotFoundException>()),
      );
    });
  });

  group('delete', () {
    test('removes only that bill', () async {
      await repo.add(makeBill(id: 'keep'));
      await repo.add(makeBill(id: 'gone'));

      await repo.delete('gone');

      expect((await repo.billsIn(apr2026)).map((b) => b.id), ['keep']);
    });

    test('deleting the last bill of a month hides that month', () async {
      await repo.add(makeBill(id: 'only'));

      await repo.delete('only');

      expect(await repo.months(), isEmpty);
    });

    test('throws for a bill that does not exist', () async {
      expect(repo.delete('missing'), throwsA(isA<BillNotFoundException>()));
    });
  });
}
