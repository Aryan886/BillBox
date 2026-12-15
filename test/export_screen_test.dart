import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:billbox/data/bill_repository.dart';
import 'package:billbox/data/database.dart';
import 'package:billbox/data/providers.dart';
import 'package:billbox/models/bill.dart';
import 'package:billbox/models/bill_category.dart';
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
    category: BillCategory.gst,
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
      '2026-04_Apr/GST/Electricity/2026-04-03_01.jpg',
      '2026-04_Apr/GST/2026-04-09_01.jpg',
      '2026-05_May/GST/Food/2026-05-02_01.jpg',
    ]);
  });

  testWidgets('quick selects tick a whole FY, everything, or nothing', (
    tester,
  ) async {
    const march = YearMonth(2026, 3); // FY 2025–26
    await pumpExportScreen(
      tester,
      bills: [
        storedBill(march, DateTime(2026, 3, 5)),
        storedBill(april, DateTime(2026, 4, 3)),
        storedBill(may, DateTime(2026, 5, 2)),
      ],
    );
    await pumpUntilFound(tester, find.text('Apr 2026'));

    /// The months that are ticked, by label.
    List<String> ticked() => [
      for (final tile in tester.widgetList<CheckboxListTile>(
        find.byType(CheckboxListTile),
      ))
        if (tile.value!) (tile.title! as Text).data!,
    ];

    /// Whether the button around [finder] (its label or tooltip) can be
    /// tapped.
    bool enabled(Finder finder) {
      final button = find.ancestor(
        of: finder,
        matching: find.byWidgetPredicate(
          (widget) => widget is ButtonStyleButton || widget is IconButton,
        ),
      );
      return switch (tester.widget(button.first)) {
        IconButton(:final onPressed) => onPressed != null,
        ButtonStyleButton(:final onPressed) => onPressed != null,
        final other => throw StateError('$other is not a button'),
      };
    }

    // Nothing ticked: Clear and Export have nothing to act on.
    expect(enabled(find.byTooltip('Clear')), isFalse);
    expect(enabled(find.text('Export ZIP')), isFalse);

    // One FY's button ticks only that FY, then greys out.
    await tester.tap(find.text('Select FY 2026–27'));
    await tester.pump();
    expect(ticked(), ['May 2026', 'Apr 2026']);
    expect(enabled(find.text('Select FY 2026–27')), isFalse);
    expect(enabled(find.text('Select FY 2025–26')), isTrue);
    expect(enabled(find.text('Export ZIP')), isTrue);

    await tester.tap(find.byTooltip('Select all'));
    await tester.pump();
    expect(ticked(), ['May 2026', 'Apr 2026', 'Mar 2026']);
    expect(enabled(find.byTooltip('Select all')), isFalse);
    expect(enabled(find.text('Select FY 2025–26')), isFalse);

    await tester.tap(find.byTooltip('Clear'));
    await tester.pump();
    expect(ticked(), isEmpty);
    expect(enabled(find.byTooltip('Clear')), isFalse);
    expect(enabled(find.text('Export ZIP')), isFalse);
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
      '2026-04_Apr/GST/2026-04-09_01.jpg',
    ]);
  });

  testWidgets('with no bills, says there is nothing to export', (tester) async {
    await pumpExportScreen(tester, bills: []);
    await pumpUntilFound(tester, find.text('Nothing to export'));
    expect(find.byType(CheckboxListTile), findsNothing);
  });
}
