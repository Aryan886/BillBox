import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:billbox/data/bill_repository.dart';
import 'package:billbox/data/database.dart';
import 'package:billbox/data/providers.dart';
import 'package:billbox/models/bill.dart';
import 'package:billbox/models/year_month.dart';
import 'package:billbox/screens/export_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'helpers.dart';

void main() {
  late Database db;
  late BillRepository repo;
  late Directory tempDir;

  setUpAll(sqfliteFfiInit);

  tearDown(() async {
    await db.close();
    await tempDir.delete(recursive: true);
  });

  /// A bill in [month] added on [added].
  Bill storedBill(YearMonth month, DateTime added, {String? note}) => Bill(
    id: '${month.key}-${added.day}',
    month: month,
    filePath: 'bills/${month.key}/${month.key}-${added.day}.jpg',
    fileType: BillFileType.image,
    source: BillSource.gallery,
    note: note,
    addedAt: added.millisecondsSinceEpoch,
    sizeBytes: 3,
  );

  /// Opens the export screen over [bills]. Bills in [missingFiles] are in
  /// the database but their files aren't on disk.
  Future<void> pumpExportScreen(
    WidgetTester tester, {
    required List<Bill> bills,
    List<Bill> missingFiles = const [],
  }) async {
    await tester.runAsync(() async {
      db = await openBillDatabase(databaseFactoryFfi, inMemoryDatabasePath);
      repo = BillRepository(db);
      tempDir = await Directory.systemTemp.createTemp('billbox_export_test_');
      for (final bill in bills) {
        await repo.add(bill);
        if (missingFiles.contains(bill)) continue;
        final file = File(p.join(tempDir.path, bill.filePath));
        await file.parent.create(recursive: true);
        await file.writeAsBytes([1, 2, 3]);
      }
    });
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          billRepositoryProvider.overrideWithValue(repo),
          docsDirProvider.overrideWithValue(tempDir),
          exportDirProvider.overrideWithValue(
            Directory(p.join(tempDir.path, 'exports')),
          ),
        ],
        child: const MaterialApp(home: ExportScreen()),
      ),
    );
  }

  /// The names of the files in the exported ZIP [name].
  Future<List<String>> zipContents(WidgetTester tester, String name) async {
    final names = await tester.runAsync(() async {
      final input = InputFileStream(p.join(tempDir.path, 'exports', name));
      try {
        return ZipDecoder()
            .decodeStream(input)
            .files
            .map((file) => file.name)
            .toList();
      } finally {
        await input.close();
      }
    });
    return names!;
  }

  const april = YearMonth(2026, 4);
  const may = YearMonth(2026, 5);
  const june = YearMonth(2026, 6);

  testWidgets('exports the ticked months into folders by note', (tester) async {
    await pumpExportScreen(
      tester,
      bills: [
        storedBill(april, DateTime(2026, 4, 3), note: 'Electricity'),
        storedBill(april, DateTime(2026, 4, 9)),
        storedBill(may, DateTime(2026, 5, 2), note: 'Food'),
        storedBill(june, DateTime(2026, 6, 1)),
      ],
    );
    await pumpUntilFound(tester, find.text('Apr 2026'));

    // Nothing is ticked to start, so there's nothing to export.
    final exportButton = find.widgetWithText(FilledButton, 'Export ZIP');
    expect(tester.widget<FilledButton>(exportButton).onPressed, isNull);

    await tester.tap(find.text('Apr 2026'));
    await tester.tap(find.text('May 2026'));
    await tester.pump();
    await tester.tap(exportButton);
    await pumpUntilFound(tester, find.text('Export ready'));

    expect(find.text('BillBox_2026-04_to_2026-05.zip'), findsOneWidget);
    expect(find.textContaining('left out'), findsNothing);
    expect(await zipContents(tester, 'BillBox_2026-04_to_2026-05.zip'), [
      '2026-04_Apr/Electricity/2026-04-03_01.jpg',
      '2026-04_Apr/2026-04-09_01.jpg',
      '2026-05_May/Food/2026-05-02_01.jpg',
    ]);
  });

  testWidgets('leaves out bills whose files are gone, without a gap in the '
      'numbering, and warns about them', (tester) async {
    final gone = storedBill(april, DateTime(2026, 4, 3));
    await pumpExportScreen(
      tester,
      bills: [gone, storedBill(april, DateTime(2026, 4, 9))],
      missingFiles: [gone],
    );
    await pumpUntilFound(tester, find.text('Apr 2026'));

    await tester.tap(find.text('Apr 2026'));
    await tester.pump();
    await tester.tap(find.text('Export ZIP'));
    await pumpUntilFound(tester, find.text('Export ready'));

    expect(
      find.text("1 bill left out: deleted from the phone's storage."),
      findsOneWidget,
    );
    expect(await zipContents(tester, 'BillBox_2026-04.zip'), [
      '2026-04_Apr/2026-04-09_01.jpg',
    ]);
  });
}
