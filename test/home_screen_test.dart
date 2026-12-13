import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:billbox/data/bill_repository.dart';
import 'package:billbox/data/database.dart';
import 'package:billbox/data/providers.dart';
import 'package:billbox/main.dart';
import 'package:billbox/models/bill.dart';
import 'package:billbox/models/year_month.dart';
import 'package:billbox/services/bill_importer.dart';
import 'package:billbox/services/pickers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  late Database db;
  late BillRepository repo;
  late Directory tempDir;
  late String galleryPath;
  late String pdfPath;

  setUpAll(sqfliteFfiInit);

  /// Widget tests run on a fake clock, but the database and file writes are
  /// real I/O. This lets real time pass in small steps until [finder] shows up.
  Future<void> pumpUntilFound(WidgetTester tester, Finder finder) async {
    for (var i = 0; i < 150 && finder.evaluate().isEmpty; i++) {
      await tester.runAsync(
        () => Future.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump();
    }
    expect(finder, findsOneWidget);
  }

  Future<void> pumpApp(
    WidgetTester tester, {
    ImageCompressor? compressImage,
    FilesPicker? camera,
    FilesPicker? files,
  }) async {
    await tester.runAsync(() async {
      db = await openBillDatabase(databaseFactoryFfi, inMemoryDatabasePath);
      tempDir = await Directory.systemTemp.createTemp('billbox_home_test_');
      galleryPath = p.join(tempDir.path, 'IMG_0001.jpg');
      await File(galleryPath).writeAsBytes([1, 2, 3]);
      pdfPath = p.join(tempDir.path, 'Invoice.pdf');
      await File(pdfPath).writeAsBytes([37, 80, 68, 70]);
    });
    repo = BillRepository(db);
    final importer = BillImporter(
      repository: repo,
      docsDir: tempDir,
      compressImage:
          compressImage ?? (path) async => Uint8List.fromList([4, 5, 6]),
      now: () => DateTime(2026, 12, 13),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          billRepositoryProvider.overrideWithValue(repo),
          billImporterProvider.overrideWithValue(importer),
          clockProvider.overrideWithValue(() => DateTime(2026, 12, 13)),
          pickFromGalleryProvider.overrideWithValue(() async => [galleryPath]),
          pickFromCameraProvider.overrideWithValue(
            camera ?? () async => [galleryPath],
          ),
          pickFromFilesProvider.overrideWithValue(
            files ?? () async => [galleryPath],
          ),
        ],
        child: const BillBoxApp(),
      ),
    );
  }

  tearDown(() async {
    await db.close();
    await tempDir.delete(recursive: true);
  });

  /// Taps "+" then [option] ('Camera', 'Gallery' or 'Files').
  Future<void> openAddOption(WidgetTester tester, String option) async {
    await tester.tap(find.byIcon(Icons.add));
    await tester.pumpAndSettle();
    await tester.tap(find.text(option));
  }

  /// Waits for the Save to month sheet and lets it finish sliding in.
  Future<void> waitForSheet(WidgetTester tester) async {
    await pumpUntilFound(tester, find.text('Save to Dec 2026'));
    await tester.pumpAndSettle();
  }

  /// Picks from the gallery and saves to the month the sheet opens on.
  Future<void> addFromGallery(WidgetTester tester) async {
    await openAddOption(tester, 'Gallery');
    await waitForSheet(tester);
    await tester.tap(find.text('Save to Dec 2026'));
  }

  testWidgets('with no bills, home says so', (tester) async {
    await pumpApp(tester);

    await pumpUntilFound(tester, find.text('No bills yet'));
  });

  testWidgets('adding from the gallery lists the current month with its '
      'bill count, and the count updates after each save', (tester) async {
    await pumpApp(tester);
    await pumpUntilFound(tester, find.text('No bills yet'));

    await addFromGallery(tester);
    await pumpUntilFound(tester, find.text('1 bill'));
    expect(find.text('Saved to Dec 2026'), findsOneWidget);

    await addFromGallery(tester);
    await pumpUntilFound(tester, find.text('2 bills'));
  });

  testWidgets('a bill that fails to save shows a message and adds nothing', (
    tester,
  ) async {
    await pumpApp(
      tester,
      compressImage: (path) async => throw Exception('unreadable image'),
    );
    await pumpUntilFound(tester, find.text('No bills yet'));

    await addFromGallery(tester);

    await pumpUntilFound(tester, find.text("Couldn't add the bill"));
    expect(find.text('No bills yet'), findsOneWidget);
  });

  testWidgets('a camera photo is saved to the month and with the note chosen '
      'in the sheet', (tester) async {
    await pumpApp(tester);
    await pumpUntilFound(tester, find.text('No bills yet'));

    await openAddOption(tester, 'Camera');
    await waitForSheet(tester);
    await tester.tap(find.text('Nov'));
    await tester.enterText(find.byType(TextField), 'Electricity');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save to Nov 2026'));

    await pumpUntilFound(tester, find.text('Saved to Nov 2026'));
    final bills = await tester.runAsync(
      () => repo.billsIn(const YearMonth(2026, 11)),
    );
    expect(bills!.single.source, BillSource.camera);
    expect(bills.single.note, 'Electricity');
  });

  testWidgets('backing out of the camera does nothing', (tester) async {
    await pumpApp(tester, camera: () async => []);
    await pumpUntilFound(tester, find.text('No bills yet'));

    await openAddOption(tester, 'Camera');
    await tester.pumpAndSettle();

    expect(find.text('Save to Dec 2026'), findsNothing);
    expect(find.text('No bills yet'), findsOneWidget);
  });

  testWidgets('if camera access is denied, the user is told how to fix it', (
    tester,
  ) async {
    await pumpApp(
      tester,
      camera: () async => throw CameraAccessDeniedException(),
    );
    await pumpUntilFound(tester, find.text('No bills yet'));

    await openAddOption(tester, 'Camera');

    await pumpUntilFound(
      tester,
      find.text('Camera access is off. Allow it in Settings to take photos.'),
    );
    expect(find.text('Save to Dec 2026'), findsNothing);
  });

  testWidgets('images and PDFs picked from files are all saved', (
    tester,
  ) async {
    await pumpApp(tester, files: () async => [galleryPath, pdfPath]);
    await pumpUntilFound(tester, find.text('No bills yet'));

    await openAddOption(tester, 'Files');
    await waitForSheet(tester);
    await tester.tap(find.text('Save to Dec 2026'));

    await pumpUntilFound(tester, find.text('2 bills'));
    expect(find.text('Saved to Dec 2026'), findsOneWidget);
    final bills = await tester.runAsync(
      () => repo.billsIn(const YearMonth(2026, 12)),
    );
    expect(
      bills!.map((b) => b.fileType),
      unorderedEquals([BillFileType.image, BillFileType.pdf]),
    );
    expect(bills.map((b) => b.source).toSet(), {BillSource.file});
  });

  testWidgets('unsupported files are rejected with a message, without '
      'asking for a month', (tester) async {
    await pumpApp(tester, files: () async => ['/downloads/notes.docx']);
    await pumpUntilFound(tester, find.text('No bills yet'));

    await openAddOption(tester, 'Files');

    await pumpUntilFound(
      tester,
      find.text('Only images and PDFs can be added'),
    );
    expect(find.text('Save to Dec 2026'), findsNothing);
  });

  testWidgets('when some files fail, the rest are saved and the counts '
      'are reported', (tester) async {
    await pumpApp(
      tester,
      files: () async => [pdfPath, '/downloads/notes.docx'],
    );
    await pumpUntilFound(tester, find.text('No bills yet'));

    await openAddOption(tester, 'Files');
    await waitForSheet(tester);
    await tester.tap(find.text('Save to Dec 2026'));

    await pumpUntilFound(tester, find.text('1 saved to Dec 2026, 1 failed'));
    await pumpUntilFound(tester, find.text('1 bill'));
  });

  testWidgets('a batch is saved one file at a time behind a '
      '"Saving n of N…" dialog', (tester) async {
    // Each compression waits until the test lets it finish.
    final gates = <Completer<Uint8List>>[];
    await pumpApp(
      tester,
      files: () async => [galleryPath, galleryPath, galleryPath],
      compressImage: (path) {
        gates.add(Completer<Uint8List>());
        return gates.last.future;
      },
    );
    await pumpUntilFound(tester, find.text('No bills yet'));

    await openAddOption(tester, 'Files');
    await waitForSheet(tester);
    await tester.tap(find.text('Save to Dec 2026'));

    await pumpUntilFound(tester, find.text('Saving 1 of 3…'));
    expect(gates, hasLength(1)); // the next file waits for this one
    gates.last.complete(Uint8List.fromList([1]));
    await pumpUntilFound(tester, find.text('Saving 2 of 3…'));
    gates.last.complete(Uint8List.fromList([2]));
    await pumpUntilFound(tester, find.text('Saving 3 of 3…'));
    gates.last.complete(Uint8List.fromList([3]));

    await pumpUntilFound(tester, find.text('Saved to Dec 2026'));
    expect(find.textContaining('Saving'), findsNothing);
    await pumpUntilFound(tester, find.text('3 bills'));
  });

  testWidgets('the back button does not close the saving dialog', (
    tester,
  ) async {
    final gate = Completer<Uint8List>();
    await pumpApp(tester, compressImage: (path) => gate.future);
    await pumpUntilFound(tester, find.text('No bills yet'));

    await addFromGallery(tester);
    await pumpUntilFound(tester, find.text('Saving 1 of 1…'));
    await tester.binding.handlePopRoute(); // Android back
    await tester.pump();

    expect(find.text('Saving 1 of 1…'), findsOneWidget);
    gate.complete(Uint8List.fromList([1]));
    await pumpUntilFound(tester, find.text('Saved to Dec 2026'));
  });

  testWidgets('cancelling the Save to month sheet saves nothing', (
    tester,
  ) async {
    await pumpApp(tester);
    await pumpUntilFound(tester, find.text('No bills yet'));

    await openAddOption(tester, 'Gallery');
    await waitForSheet(tester);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    expect(find.text('Save to Dec 2026'), findsNothing);
    final bills = await tester.runAsync(
      () => repo.billsIn(const YearMonth(2026, 12)),
    );
    expect(bills, isEmpty);
  });
}
