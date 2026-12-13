import 'dart:io';
import 'dart:typed_data';

import 'package:billbox/data/bill_repository.dart';
import 'package:billbox/data/database.dart';
import 'package:billbox/data/providers.dart';
import 'package:billbox/main.dart';
import 'package:billbox/services/bill_importer.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  late Database db;
  late Directory tempDir;
  late String galleryPath;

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
  }) async {
    await tester.runAsync(() async {
      db = await openBillDatabase(databaseFactoryFfi, inMemoryDatabasePath);
      tempDir = await Directory.systemTemp.createTemp('billbox_home_test_');
      galleryPath = p.join(tempDir.path, 'IMG_0001.jpg');
      await File(galleryPath).writeAsBytes([1, 2, 3]);
    });
    final repo = BillRepository(db);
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
          pickGalleryImageProvider.overrideWithValue(() async => galleryPath),
        ],
        child: const BillBoxApp(),
      ),
    );
  }

  tearDown(() async {
    await db.close();
    await tempDir.delete(recursive: true);
  });

  Future<void> addFromGallery(WidgetTester tester) async {
    await tester.tap(find.byIcon(Icons.add));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Gallery'));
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
    expect(find.text('Dec 2026'), findsOneWidget);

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
}
