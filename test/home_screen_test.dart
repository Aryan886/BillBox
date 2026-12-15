import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:billbox/data/bill_repository.dart';
import 'package:billbox/data/database.dart';
import 'package:billbox/data/providers.dart';
import 'package:billbox/main.dart';
import 'package:billbox/models/bill.dart';
import 'package:billbox/models/bill_category.dart';
import 'package:billbox/models/year_month.dart';
import 'package:billbox/screens/bill_viewer_screen.dart';
import 'package:billbox/services/bill_importer.dart';
import 'package:billbox/services/pdf_thumbnail.dart';
import 'package:billbox/services/pickers.dart';
import 'package:billbox/widgets/bill_thumbnail.dart';
import 'package:billbox/widgets/folder_tile.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_sharing_intent/model/sharing_file.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'helpers.dart';

void main() {
  late Database db;
  late BillRepository repo;
  late Directory tempDir;
  late String galleryPath;
  late String pdfPath;
  // Files "shared from another app": add a list to deliver a share.
  late StreamController<List<SharedFile>> shares;
  var shareCopies = 0;

  setUpAll(sqfliteFfiInit);

  /// [bills] are in the database before the app starts. [launchedWith], if
  /// given, is the share that launched the app (cold start): like the share
  /// plugin, the stream delivers it first to its listener, then the live
  /// [shares].
  Future<void> pumpApp(
    WidgetTester tester, {
    Future<List<SharedFile>> Function()? launchedWith,
    ImageCompressor? compressImage,
    FilesPicker? camera,
    FilesPicker? files,
    PdfThumbnailRenderer? renderPdf,
    List<Bill> bills = const [],
    double screenHeight = 1200,
  }) async {
    // Tall enough for the whole Save to month sheet.
    useTallScreen(tester, height: screenHeight);
    await tester.runAsync(() async {
      db = await openBillDatabase(databaseFactoryFfi, inMemoryDatabasePath);
      repo = BillRepository(db);
      tempDir = await Directory.systemTemp.createTemp('billbox_home_test_');
      for (final bill in bills) {
        await repo.add(bill);
        final file = File(p.join(tempDir.path, bill.filePath));
        await file.parent.create(recursive: true);
        await file.writeAsBytes([1, 2, 3]);
      }
      galleryPath = p.join(tempDir.path, 'IMG_0001.jpg');
      await File(galleryPath).writeAsBytes([1, 2, 3]);
      pdfPath = p.join(tempDir.path, 'Invoice.pdf');
      await File(pdfPath).writeAsBytes([37, 80, 68, 70]);
    });
    shares = StreamController<List<SharedFile>>.broadcast();
    addTearDown(shares.close);
    final launched = await launchedWith?.call();
    Stream<List<SharedFile>> sharedFiles() async* {
      if (launched != null) yield launched;
      yield* shares.stream;
    }

    final importer = BillImporter(
      repository: repo,
      docsDir: tempDir,
      compressImage:
          compressImage ?? (path) async => Uint8List.fromList([4, 5, 6]),
      now: () => DateTime(2026, 12, 13),
    );

    await tester.pumpWidget(
      ProviderScope(
        retry: noAutoRetry, // as in main()
        overrides: [
          billRepositoryProvider.overrideWithValue(repo),
          billImporterProvider.overrideWithValue(importer),
          docsDirProvider.overrideWithValue(tempDir),
          renderPdfThumbnailProvider.overrideWithValue(
            renderPdf ?? (path) async => Uint8List.fromList([7, 7, 7]),
          ),
          clockProvider.overrideWithValue(() => DateTime(2026, 12, 13)),
          sharedFilesProvider.overrideWithValue(sharedFiles()),
          shareCacheDirProvider.overrideWithValue(
            Directory(p.join(tempDir.path, 'fsi')),
          ),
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
    // Thumbnails read their files with real I/O that only moves on when the
    // test pumps. Let any read still open finish, or Windows refuses to
    // delete tempDir in tearDown.
    addTearDown(() async {
      for (var i = 0; i < 5; i++) {
        await tester.runAsync(
          () => Future.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump();
      }
    });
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

  /// Waits for the Save to month sheet on [month], lets it finish sliding
  /// in, and picks [category] (the sheet starts with none).
  Future<void> waitForSheet(
    WidgetTester tester, {
    String month = 'Dec 2026',
    String category = 'GST',
  }) async {
    await pumpUntilFound(tester, find.text('Save to $month'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ChoiceChip, category));
    await tester.pumpAndSettle();
  }

  /// Picks from the gallery and saves to the month the sheet opens on.
  Future<void> addFromGallery(WidgetTester tester) async {
    await openAddOption(tester, 'Gallery');
    await waitForSheet(tester);
    await tester.tap(find.text('Save to Dec 2026'));
  }

  /// A copy of a shared file, as the share plugin leaves it in the app
  /// cache (`fsi/<its own folder>/`): named [name], holding [bytes].
  Future<String> sharedCopy(
    WidgetTester tester,
    String name, [
    List<int> bytes = const [1, 2, 3],
  ]) async {
    final folder = 'copy_${shareCopies++}';
    final path = p.join(tempDir.path, 'fsi', folder, name);
    await tester.runAsync(() async {
      await Directory(p.dirname(path)).create(recursive: true);
      await File(path).writeAsBytes(bytes);
    });
    return path;
  }

  /// A bill already stored in [month]; [addedAt] orders bills within it.
  /// pumpApp writes its file too.
  Bill storedBill(
    YearMonth month, {
    int addedAt = 0,
    BillFileType type = BillFileType.image,
    BillCategory category = BillCategory.gst,
    String? note,
  }) {
    final id = '${month.key}-$addedAt';
    final extension = type == BillFileType.pdf ? 'pdf' : 'jpg';
    return Bill(
      id: id,
      month: month,
      category: category,
      filePath: 'bills/${month.key}/$id.$extension',
      fileType: type,
      source: BillSource.gallery,
      note: note,
      addedAt: addedAt,
      sizeBytes: 1,
    );
  }

  /// The texts sorted the way they read on screen: top to bottom, then
  /// left to right.
  List<String> inReadingOrder(WidgetTester tester, List<String> texts) {
    Offset at(String text) => tester.getTopLeft(find.text(text));
    return [...texts]..sort((a, b) {
      final dy = at(a).dy.compareTo(at(b).dy);
      return dy != 0 ? dy : at(a).dx.compareTo(at(b).dx);
    });
  }

  testWidgets('months are grouped into FY sections, newest first, two '
      'month tiles per row', (tester) async {
    await pumpApp(
      tester,
      // Every home section laid out at once.
      screenHeight: 3000,
      bills: [
        storedBill(const YearMonth(2026, 3)),
        storedBill(const YearMonth(2026, 4)),
        storedBill(const YearMonth(2026, 12)),
        storedBill(const YearMonth(2027, 1)),
      ],
    );
    await pumpUntilFound(tester, find.text('FY 2026–27'));

    expect(
      inReadingOrder(tester, [
        'Mar 2026', 'FY 2025–26', 'Apr 2026', //
        'Dec 2026', 'FY 2026–27', 'Jan 2027',
      ]),
      [
        'FY 2026–27', 'Jan 2027', 'Dec 2026', 'Apr 2026', //
        'FY 2025–26', 'Mar 2026',
      ],
    );
    // Jan and Dec share the first row; Apr starts the second.
    final janTop = tester.getTopLeft(find.text('Jan 2027')).dy;
    expect(tester.getTopLeft(find.text('Dec 2026')).dy, janTop);
    expect(tester.getTopLeft(find.text('Apr 2026')).dy, greaterThan(janTop));
  });

  /// The file an [Image] widget shows (Image.file, possibly resized).
  String shownFile(Image image) {
    var provider = image.image;
    if (provider is ResizeImage) provider = provider.imageProvider;
    return (provider as FileImage).file.path;
  }

  testWidgets("a month tile's thumbnail is its most recently added bill", (
    tester,
  ) async {
    const dec = YearMonth(2026, 12);
    final newest = storedBill(dec, addedAt: 2);
    await pumpApp(
      tester,
      bills: [storedBill(dec, addedAt: 1), newest, storedBill(dec)],
    );
    await pumpUntilFound(tester, find.text('3 bills'));

    final image = tester.widget<Image>(find.byType(Image));
    expect(
      p.equals(shownFile(image), p.join(tempDir.path, newest.filePath)),
      isTrue,
    );
  });

  testWidgets('a month whose newest bill is a PDF shows a PDF badge', (
    tester,
  ) async {
    const dec = YearMonth(2026, 12);
    await pumpApp(
      tester,
      bills: [
        storedBill(dec, addedAt: 1),
        storedBill(dec, addedAt: 2, type: BillFileType.pdf),
      ],
    );
    await pumpUntilFound(tester, find.text('2 bills'));

    expect(find.text('PDF'), findsOneWidget);
  });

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
    await waitForSheet(tester, category: 'Client Receipt');
    await tester.tap(find.text('Nov'));
    await tester.enterText(find.byType(TextField), 'Electricity');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save to Nov 2026'));

    await pumpUntilFound(tester, find.text('Saved to Nov 2026'));
    final bills = await tester.runAsync(
      () => repo.billsIn(const YearMonth(2026, 11)),
    );
    expect(bills!.single.source, BillSource.camera);
    expect(bills.single.category, BillCategory.clientReceipt);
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

  testWidgets('a picker that fails to open says so', (tester) async {
    await pumpApp(tester, files: () async => throw Exception('picker busy'));
    await pumpUntilFound(tester, find.text('No bills yet'));

    await openAddOption(tester, 'Files');

    await pumpUntilFound(tester, find.text("Couldn't open Files. Try again."));
    expect(find.text('Save to Dec 2026'), findsNothing);
  });

  testWidgets('a bill that fails because storage is full says so', (
    tester,
  ) async {
    await pumpApp(
      tester,
      compressImage: (path) async => throw FileSystemException(
        'write failed',
        path,
        const OSError('No space left on device', 28),
      ),
    );
    await pumpUntilFound(tester, find.text('No bills yet'));

    await addFromGallery(tester);

    await pumpUntilFound(
      tester,
      find.text('Not enough storage to add the bill'),
    );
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

  /// Lets the images on screen finish reading their files: Windows won't
  /// move or delete a file that is still open.
  Future<void> letFileReadsFinish(WidgetTester tester) async {
    for (var i = 0; i < 5; i++) {
      await tester.runAsync(
        () => Future.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump();
    }
  }

  /// The bills stored in [month]. Real database I/O, so it runs outside
  /// the test's fake clock.
  Future<List<Bill>> billsIn(WidgetTester tester, YearMonth month) async =>
      (await tester.runAsync(() => repo.billsIn(month)))!;

  /// Waits for [message] in a snackbar. While screens close, it briefly
  /// shows on each of them, so the count is checked once they have gone.
  Future<void> waitForSnackBar(WidgetTester tester, String message) async {
    final snackBar = find.descendant(
      of: find.byType(SnackBar),
      matching: find.text(message),
    );
    await pumpUntil(tester, () => snackBar.evaluate().isNotEmpty);
    await tester.pumpAndSettle();
    expect(snackBar, findsOneWidget);
  }

  Finder appBarText(String text) =>
      find.descendant(of: find.byType(AppBar), matching: find.text(text));

  /// The epoch ms of [day] December 2026, 10:00. A bill without a note
  /// added then is labelled "<day> Dec".
  int decDay(int day) => DateTime(2026, 12, day, 10).millisecondsSinceEpoch;

  /// Waits for the screen titled [title] to open and load its bills.
  Future<void> openedScreen(WidgetTester tester, String title) async {
    await pumpUntilFound(tester, appBarText(title));
    await pumpUntil(
      tester,
      () => find.byType(CircularProgressIndicator).evaluate().isEmpty,
    );
    await tester.pumpAndSettle(); // finish the page transition
    await letFileReadsFinish(tester);
  }

  /// From Home, opens [month] and then its [category].
  Future<void> openCategory(
    WidgetTester tester, {
    String month = 'Dec 2026',
    String category = 'GST',
  }) async {
    await pumpUntilFound(tester, find.text(month));
    await tester.tap(find.text(month));
    await openedScreen(tester, month);
    await tester.tap(find.text(category));
    await openedScreen(tester, '$month · $category');
  }

  /// On a category screen, opens the label folder [label].
  Future<void> openLabel(WidgetTester tester, String label) async {
    await tester.tap(find.widgetWithText(FolderTile, label));
    await openedScreen(tester, label);
  }

  /// The FolderTile titled [title] reads [count] ("2 bills").
  void expectTile(String title, String count) {
    expect(
      find.descendant(
        of: find.widgetWithText(FolderTile, title),
        matching: find.text(count),
      ),
      findsOneWidget,
    );
  }

  group('month and category screens', () {
    const nov = YearMonth(2026, 11);
    const dec = YearMonth(2026, 12);

    testWidgets('a month shows its three categories in a fixed order with '
        'their counts, empty ones included', (tester) async {
      await pumpApp(
        tester,
        bills: [
          storedBill(dec, addedAt: 1, category: BillCategory.clientReceipt),
          storedBill(dec, addedAt: 2),
          storedBill(dec, addedAt: 3),
        ],
      );
      await pumpUntilFound(tester, find.text('3 bills'));

      await tester.tap(find.text('Dec 2026'));
      await openedScreen(tester, 'Dec 2026');

      expect(inReadingOrder(tester, ['Client Receipt', 'Kaccha bill', 'GST']), [
        'GST',
        'Kaccha bill',
        'Client Receipt',
      ]);
      expectTile('GST', '2 bills');
      expectTile('Kaccha bill', '0 bills');
      expectTile('Client Receipt', '1 bill');
      // The empty category has a placeholder instead of a thumbnail.
      expect(find.byType(BillThumbnail), findsNWidgets(2));
      expect(find.byIcon(Icons.folder_outlined), findsOneWidget);
    });

    testWidgets('a category shows a folder per label, merged ignoring case '
        'and spacing, then its unlabelled bills by date', (tester) async {
      await pumpApp(
        tester,
        bills: [
          storedBill(dec, addedAt: decDay(1), note: 'Electricity'),
          storedBill(dec, addedAt: decDay(2), note: ' electricity  '),
          storedBill(dec, addedAt: decDay(3), note: 'Rent'),
          storedBill(dec, addedAt: decDay(12)),
          // Another category's bills stay out.
          storedBill(
            dec,
            addedAt: decDay(4),
            note: 'Petrol',
            category: BillCategory.kaccha,
          ),
        ],
      );
      await openCategory(tester);

      expectTile('Electricity', '2 bills');
      expectTile('Rent', '1 bill');
      expect(find.text('Petrol'), findsNothing);
      // The loose bill sits below the folders, labelled with its date.
      expect(inReadingOrder(tester, ['12 Dec', 'Rent']), ['Rent', '12 Dec']);
    });

    testWidgets('an empty category says so', (tester) async {
      await pumpApp(tester, bills: [storedBill(dec)]);
      await openCategory(tester, category: 'Kaccha bill');

      expect(
        find.text('No bills here yet. Tap Add bill to add some.'),
        findsOneWidget,
      );
    });

    testWidgets('a label folder shows its bills, three per row, titled with '
        'where it is', (tester) async {
      await pumpApp(
        tester,
        bills: [
          for (var i = 1; i <= 4; i++)
            storedBill(dec, addedAt: decDay(i), note: 'Rent'),
        ],
      );
      await openCategory(tester);
      await openLabel(tester, 'Rent');

      expect(appBarText('Dec 2026 · GST'), findsOneWidget);
      final tops = [
        for (final element in find.byType(BillThumbnail).evaluate())
          tester.getTopLeft(find.byWidget(element.widget)).dy,
      ]..sort();
      expect(tops, hasLength(4));
      expect(tops[1], tops[0]);
      expect(tops[2], tops[0]);
      expect(tops[3], greaterThan(tops[0]));
    });

    testWidgets('a PDF shows its rendered first page and a PDF badge', (
      tester,
    ) async {
      final firstPage = Uint8List.fromList([1, 2, 3, 4]);
      await pumpApp(
        tester,
        bills: [storedBill(dec, type: BillFileType.pdf)],
        renderPdf: (path) async => firstPage,
      );
      await openCategory(tester);

      final image = tester.widget<Image>(
        find.descendant(
          of: find.byType(BillThumbnail),
          matching: find.byType(Image),
        ),
      );
      expect((image.image as MemoryImage).bytes, firstPage);
      expect(find.text('PDF'), findsOneWidget);
    });

    testWidgets('"+" on a month screen saves into that month, and its '
        'category count updates', (tester) async {
      await pumpApp(tester, bills: [storedBill(nov)]);
      await pumpUntilFound(tester, find.text('1 bill'));
      await tester.tap(find.text('Nov 2026'));
      await openedScreen(tester, 'Nov 2026');

      await openAddOption(tester, 'Gallery');
      await waitForSheet(tester, month: 'Nov 2026');
      await tester.tap(find.text('Save to Nov 2026'));

      await pumpUntilFound(tester, find.text('2 bills'));
      expectTile('GST', '2 bills');
      // Already on that month: no View.
      await pumpUntilFound(tester, find.text('Saved to Nov 2026'));
      expect(find.text('View'), findsNothing);
    });

    testWidgets('"+" in a label folder starts on its month and category, '
        'with an empty note', (tester) async {
      await pumpApp(
        tester,
        bills: [storedBill(nov, note: 'Rent', category: BillCategory.kaccha)],
      );
      await openCategory(tester, month: 'Nov 2026', category: 'Kaccha bill');
      await openLabel(tester, 'Rent');

      await openAddOption(tester, 'Gallery');
      await pumpUntilFound(tester, find.text('Save to Nov 2026'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        isEmpty,
      );
      await tester.tap(find.text('Save to Nov 2026'));
      await pumpUntilFound(tester, find.text('Saved to Nov 2026'));

      final bills = await billsIn(tester, nov);
      expect(bills, hasLength(2));
      expect(bills.last.category, BillCategory.kaccha);
      expect(bills.last.note, isNull);
    });

    testWidgets("the snackbar's View opens the month the bills were saved to", (
      tester,
    ) async {
      await pumpApp(tester);
      await pumpUntilFound(tester, find.text('No bills yet'));

      await addFromGallery(tester);
      await pumpUntilFound(tester, find.text('Saved to Dec 2026'));
      await tester.pumpAndSettle(); // the saving dialog finishes fading out
      await tester.tap(find.text('View'));
      await openedScreen(tester, 'Dec 2026');

      expectTile('GST', '1 bill');
    });
  });

  group('viewer', () {
    const dec = YearMonth(2026, 12);

    /// On a bill grid, opens the bill labelled [label].
    Future<void> openBill(WidgetTester tester, String label) async {
      await tester.tap(
        find.descendant(
          of: find.byType(CustomScrollView),
          matching: find.text(label),
        ),
      );
      await tester.pumpAndSettle();
      await letFileReadsFinish(tester);
    }

    /// The viewer's title: the open bill's label.
    String viewerTitle(WidgetTester tester) => tester
        .widget<Text>(
          find.descendant(of: find.byType(AppBar), matching: find.byType(Text)),
        )
        .data!;

    /// Taps [label] in the viewer's bottom bar.
    Future<void> tapAction(WidgetTester tester, String label) async {
      await tester.tap(
        find.descendant(
          of: find.byType(TextButton),
          matching: find.text(label),
        ),
      );
      await tester.pumpAndSettle();
    }

    Future<void> confirmDelete(WidgetTester tester) async {
      await tapAction(tester, 'Delete');
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('Delete'),
        ),
      );
    }

    testWidgets('tapping a bill in a label folder opens it full screen, '
        'titled with its note', (tester) async {
      await pumpApp(tester, bills: [storedBill(dec, note: 'Rent')]);
      await openCategory(tester);
      await openLabel(tester, 'Rent');
      await tester.tap(find.byType(BillThumbnail));
      await tester.pumpAndSettle();

      expect(find.byType(BillViewerScreen), findsOneWidget);
      expect(find.byType(InteractiveViewer), findsOneWidget);
      expect(viewerTitle(tester), 'Rent');
    });

    testWidgets('swiping moves only through the bills of the folder it was '
        'opened from', (tester) async {
      await pumpApp(
        tester,
        bills: [
          storedBill(dec, addedAt: decDay(1)),
          storedBill(dec, addedAt: decDay(2), note: 'Rent'),
          storedBill(dec, addedAt: decDay(3)),
          storedBill(dec, addedAt: decDay(4), category: BillCategory.kaccha),
        ],
      );
      await openCategory(tester);
      await openBill(tester, '1 Dec');

      await tester.fling(find.byType(PageView), const Offset(-400, 0), 1000);
      await tester.pumpAndSettle();
      expect(viewerTitle(tester), '3 Dec');

      // The last loose GST bill: Rent and the Kaccha bill aren't in here.
      await tester.fling(find.byType(PageView), const Offset(-400, 0), 1000);
      await tester.pumpAndSettle();
      expect(viewerTitle(tester), '3 Dec');

      await tester.fling(find.byType(PageView), const Offset(400, 0), 1000);
      await tester.pumpAndSettle();
      expect(viewerTitle(tester), '1 Dec');
    });

    testWidgets("Edit note files the bill under the new label, and an "
        'emptied label folder goes back to the category', (tester) async {
      await pumpApp(tester, bills: [storedBill(dec, note: 'Electricity')]);
      await openCategory(tester);
      await openLabel(tester, 'Electricity');
      await tester.tap(find.byType(BillThumbnail));
      await tester.pumpAndSettle();
      await letFileReadsFinish(tester);

      await tapAction(tester, 'Edit note');
      await tester.enterText(find.byType(TextField), '  Water  ');
      await tester.tap(find.text('Save'));
      await waitForSnackBar(tester, 'Note saved');

      expect((await billsIn(tester, dec)).single.note, 'Water');
      expect(find.byType(BillViewerScreen), findsNothing);
      expect(appBarText('Dec 2026 · GST'), findsOneWidget);
      expectTile('Water', '1 bill');
      expect(find.text('Electricity'), findsNothing);
    });

    testWidgets('clearing the note makes the bill an unlabelled one, shown '
        'by its date', (tester) async {
      await pumpApp(
        tester,
        bills: [
          storedBill(dec, addedAt: decDay(12), note: 'Electricity'),
          storedBill(dec, addedAt: decDay(13), note: 'Electricity'),
        ],
      );
      await openCategory(tester);
      await openLabel(tester, 'Electricity');
      await tester.tap(find.byType(BillThumbnail).first);
      await tester.pumpAndSettle();
      await letFileReadsFinish(tester);

      await tapAction(tester, 'Edit note');
      await tester.enterText(find.byType(TextField), '   ');
      await tester.tap(find.text('Save'));
      await waitForSnackBar(tester, 'Note saved');

      // It left this folder; the folder's other bill shows.
      expect(viewerTitle(tester), 'Electricity');
      expect((await billsIn(tester, dec)).first.note, isNull);
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('12 Dec'), findsOneWidget);
      expectTile('Electricity', '1 bill');
    });

    testWidgets('a bill whose file is missing shows a placeholder and can '
        'still be deleted', (tester) async {
      final bill = storedBill(dec, addedAt: decDay(1));
      await pumpApp(tester, bills: [bill]);
      await tester.runAsync(
        () => File(p.join(tempDir.path, bill.filePath)).delete(),
      );
      await openCategory(tester);
      await openBill(tester, '1 Dec');

      await pumpUntilFound(tester, find.text("Can't show this bill"));
      await tapAction(tester, 'Delete');
      await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
      await pumpUntilFound(tester, find.text('No bills yet'));
      expect(await billsIn(tester, dec), isEmpty);
    });

    testWidgets("a PDF that can't be opened shows a broken-file icon", (
      tester,
    ) async {
      await pumpApp(
        tester,
        bills: [storedBill(dec, type: BillFileType.pdf)],
        renderPdf: (path) async => throw Exception('file missing'),
      );
      await openCategory(tester);
      await tester.pump();

      expect(
        find.descendant(
          of: find.byType(BillThumbnail),
          matching: find.byIcon(Icons.broken_image_outlined),
        ),
        findsOneWidget,
      );
      expect(find.text('PDF'), findsOneWidget);
    });

    testWidgets('a PDF that renders no image shows a broken-file icon', (
      tester,
    ) async {
      await pumpApp(
        tester,
        bills: [storedBill(dec, type: BillFileType.pdf)],
        renderPdf: (path) async => null,
      );
      await openCategory(tester);
      await tester.pump();

      expect(
        find.descendant(
          of: find.byType(BillThumbnail),
          matching: find.byIcon(Icons.broken_image_outlined),
        ),
        findsOneWidget,
      );
    });

    testWidgets('cancelling the delete confirmation keeps the bill', (
      tester,
    ) async {
      await pumpApp(tester, bills: [storedBill(dec, addedAt: decDay(1))]);
      await openCategory(tester);
      await openBill(tester, '1 Dec');

      await tapAction(tester, 'Delete');
      expect(find.text('Delete this bill?'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      expect(viewerTitle(tester), '1 Dec');
      expect(await billsIn(tester, dec), hasLength(1));
    });

    testWidgets('deleting a bill removes it and its file and shows the next '
        'one', (tester) async {
      final first = storedBill(dec, addedAt: decDay(1));
      await pumpApp(
        tester,
        bills: [
          first,
          storedBill(dec, addedAt: decDay(2)),
        ],
      );
      await openCategory(tester);
      await openBill(tester, '1 Dec');

      await confirmDelete(tester);
      await waitForSnackBar(tester, 'Bill deleted');

      expect(viewerTitle(tester), '2 Dec');
      expect((await billsIn(tester, dec)).single.label, '2 Dec');
      expect(File(p.join(tempDir.path, first.filePath)).existsSync(), isFalse);
    });

    testWidgets("deleting a month's last bill goes back to Home, where the "
        'month is gone', (tester) async {
      await pumpApp(
        tester,
        bills: [
          storedBill(dec, addedAt: decDay(1)),
          storedBill(dec, addedAt: decDay(2)),
        ],
      );
      await openCategory(tester);
      await openBill(tester, '2 Dec');

      // 2 Dec is the last page, so the pager steps back to 1 Dec.
      for (final expected in ['1 Dec', null]) {
        await letFileReadsFinish(tester);
        await confirmDelete(tester);
        await waitForSnackBar(tester, 'Bill deleted');
        if (expected != null) expect(viewerTitle(tester), expected);
      }

      await pumpUntilFound(tester, find.text('No bills yet'));
      await tester.pumpAndSettle(); // the screens slide away
      expect(find.byType(BillViewerScreen), findsNothing);
      expect(await billsIn(tester, dec), isEmpty);
    });

    testWidgets('Move files the bill under the month picked, and both months '
        'update', (tester) async {
      const nov = YearMonth(2026, 11);
      final first = storedBill(dec, addedAt: decDay(1));
      await pumpApp(
        tester,
        bills: [
          first,
          storedBill(dec, addedAt: decDay(2)),
        ],
      );
      await openCategory(tester);
      await openBill(tester, '1 Dec');

      await tapAction(tester, 'Move');
      // The bill's own place starts selected, and moving there is off.
      final moveButton = find.widgetWithText(
        FilledButton,
        'Move to Dec 2026 · GST',
      );
      expect(tester.widget<FilledButton>(moveButton).onPressed, isNull);
      await tester.tap(find.text('Nov'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Move to Nov 2026 · GST'));
      await waitForSnackBar(tester, 'Moved to Nov 2026 · GST');

      expect(viewerTitle(tester), '2 Dec');
      final moved = (await billsIn(tester, nov)).single;
      expect(moved.id, first.id);
      expect(moved.category, BillCategory.gst);
      expect(
        File(p.join(tempDir.path, 'bills/2026-11/${first.id}.jpg'))
            .existsSync(),
        isTrue,
      );

      for (var i = 0; i < 3; i++) {
        await tester.pageBack();
        await tester.pumpAndSettle();
      }
      await pumpUntilFound(tester, find.text('Nov 2026'));
      expect(find.text('1 bill'), findsNWidgets(2));
    });

    testWidgets('Move can change only the category, leaving the file where '
        'it was', (tester) async {
      final first = storedBill(dec, addedAt: decDay(1));
      await pumpApp(
        tester,
        bills: [
          first,
          storedBill(dec, addedAt: decDay(2)),
        ],
      );
      await openCategory(tester);
      await openBill(tester, '1 Dec');

      await tapAction(tester, 'Move');
      await tester.tap(find.widgetWithText(ChoiceChip, 'Kaccha bill'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Move to Dec 2026 · Kaccha bill'));
      await waitForSnackBar(tester, 'Moved to Dec 2026 · Kaccha bill');

      expect(viewerTitle(tester), '2 Dec');
      final moved = (await billsIn(tester, dec)).first;
      expect(moved.category, BillCategory.kaccha);
      expect(moved.filePath, first.filePath);
      expect(File(p.join(tempDir.path, first.filePath)).existsSync(), isTrue);
    });
  });

  group('multi-select', () {
    const dec = YearMonth(2026, 12);
    const nov = YearMonth(2026, 11);

    /// Unlabelled GST bills, labelled "1 Dec" to "3 Dec".
    List<Bill> threeBills() => [
      for (var day = 1; day <= 3; day++) storedBill(dec, addedAt: decDay(day)),
    ];

    Future<void> tapTooltip(WidgetTester tester, String tooltip) async {
      await tester.tap(find.byTooltip(tooltip));
      await tester.pumpAndSettle();
    }

    /// Picks [month] and/or [category] in the Move sheet, then moves.
    Future<void> moveTo(
      WidgetTester tester, {
      String month = 'Dec',
      String? category,
    }) async {
      await tapTooltip(tester, 'Move');
      await tester.tap(find.text(month));
      if (category != null) {
        await tester.tap(find.widgetWithText(ChoiceChip, category));
      }
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(FilledButton),
          matching: find.textContaining('Move to '),
        ),
      );
    }

    testWidgets('long-press starts selecting, taps toggle bills, and '
        'unselecting the last one ends it', (tester) async {
      await pumpApp(tester, bills: threeBills());
      await openCategory(tester);

      await tester.longPress(find.text('1 Dec'));
      await tester.pumpAndSettle();
      expect(appBarText('1 selected'), findsOneWidget);
      // No adding bills while selecting.
      expect(find.byIcon(Icons.add), findsNothing);

      // A tap now selects instead of opening the viewer.
      await tester.tap(find.text('2 Dec'));
      await tester.pumpAndSettle();
      expect(appBarText('2 selected'), findsOneWidget);
      expect(find.byType(BillViewerScreen), findsNothing);

      await tester.tap(find.text('1 Dec'));
      await tester.tap(find.text('2 Dec'));
      await tester.pumpAndSettle();
      expect(appBarText('Dec 2026 · GST'), findsOneWidget);
      expect(find.byIcon(Icons.add), findsOneWidget);
    });

    testWidgets('back ends selection mode and stays on the category', (
      tester,
    ) async {
      await pumpApp(tester, bills: threeBills());
      await openCategory(tester);
      await tester.longPress(find.text('1 Dec'));
      await tester.pumpAndSettle();

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(appBarText('Dec 2026 · GST'), findsOneWidget);
      expect(find.text('1 Dec'), findsOneWidget);

      // A second back leaves the category as usual.
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('1 Dec'), findsNothing);
    });

    testWidgets('the close button ends selection mode', (tester) async {
      await pumpApp(tester, bills: threeBills());
      await openCategory(tester);
      await tester.longPress(find.text('1 Dec'));
      await tester.pumpAndSettle();

      await tapTooltip(tester, 'Cancel selection');
      expect(appBarText('Dec 2026 · GST'), findsOneWidget);
    });

    testWidgets('Select all selects every bill in the folder', (tester) async {
      await pumpApp(
        tester,
        bills: [
          ...threeBills(),
          storedBill(dec, addedAt: 9, note: 'Rent'),
        ],
      );
      await openCategory(tester);
      await tester.longPress(find.text('1 Dec'));
      await tester.pumpAndSettle();

      await tapTooltip(tester, 'Select all');
      // The Rent folder's bill isn't among the loose bills.
      expect(appBarText('3 selected'), findsOneWidget);
      final selectAll = find.widgetWithIcon(IconButton, Icons.select_all);
      expect(tester.widget<IconButton>(selectAll).onPressed, isNull);
    });

    testWidgets('Move files the selected bills under the month picked', (
      tester,
    ) async {
      await pumpApp(tester, bills: threeBills());
      await openCategory(tester);
      await tester.longPress(find.text('1 Dec'));
      await tester.pump();
      await tester.tap(find.text('3 Dec'));
      await tester.pumpAndSettle();

      await moveTo(tester, month: 'Nov');
      await waitForSnackBar(tester, 'Moved 2 bills to Nov 2026 · GST');

      // Selection mode ended and only 2 Dec is left here.
      expect(appBarText('Dec 2026 · GST'), findsOneWidget);
      expect(find.text('2 Dec'), findsOneWidget);
      expect(find.text('1 Dec'), findsNothing);
      expect((await billsIn(tester, dec)).single.label, '2 Dec');
      final moved = await billsIn(tester, nov);
      expect(moved.map((b) => b.label), ['1 Dec', '3 Dec']);
      for (final bill in moved) {
        expect(File(p.join(tempDir.path, bill.filePath)).existsSync(), isTrue);
        expect(bill.filePath, startsWith('bills/2026-11/'));
      }
    });

    testWidgets('moving all of a label folder to another category goes back '
        'to the category screen', (tester) async {
      await pumpApp(
        tester,
        bills: [
          storedBill(dec, addedAt: decDay(1), note: 'Rent'),
          storedBill(dec, addedAt: decDay(2), note: 'Rent'),
          storedBill(dec, addedAt: decDay(3)),
        ],
      );
      await openCategory(tester);
      await openLabel(tester, 'Rent');
      await tester.longPress(find.byType(BillThumbnail).first);
      await tester.pumpAndSettle();
      await tapTooltip(tester, 'Select all');

      await moveTo(tester, category: 'Kaccha bill');
      await waitForSnackBar(tester, 'Moved 2 bills to Dec 2026 · Kaccha bill');

      expect(appBarText('Dec 2026 · GST'), findsOneWidget);
      expect(find.widgetWithText(FolderTile, 'Rent'), findsNothing);
      expect(find.text('3 Dec'), findsOneWidget);
      final bills = await billsIn(tester, dec);
      expect(bills.map((b) => b.category), [
        BillCategory.kaccha,
        BillCategory.kaccha,
        BillCategory.gst,
      ]);
    });

    testWidgets("moving all of a month's bills goes back to Home", (
      tester,
    ) async {
      await pumpApp(tester, bills: threeBills());
      await openCategory(tester);
      await tester.longPress(find.text('1 Dec'));
      await tester.pumpAndSettle();
      await tapTooltip(tester, 'Select all');

      await moveTo(tester, month: 'Nov');
      // The screens close; the snackbar shows on Home.
      await pumpUntilFound(tester, find.text('Nov 2026'));
      await tester.pumpAndSettle();
      expect(find.text('Moved 3 bills to Nov 2026 · GST'), findsOneWidget);
      expect(find.text('Dec 2026'), findsNothing);
      expect(find.text('3 bills'), findsOneWidget);
    });

    testWidgets('Delete asks first, then deletes the selected bills and '
        'their files', (tester) async {
      final bills = threeBills();
      await pumpApp(tester, bills: bills);
      await openCategory(tester);
      await tester.longPress(find.text('1 Dec'));
      await tester.pump();
      await tester.tap(find.text('2 Dec'));
      await tester.pumpAndSettle();

      await tapTooltip(tester, 'Delete');
      expect(find.text('Delete 2 bills?'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(appBarText('2 selected'), findsOneWidget);
      expect(await billsIn(tester, dec), hasLength(3));

      await tapTooltip(tester, 'Delete');
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('Delete'),
        ),
      );
      await waitForSnackBar(tester, 'Deleted 2 bills');

      expect(appBarText('Dec 2026 · GST'), findsOneWidget);
      expect((await billsIn(tester, dec)).single.label, '3 Dec');
      for (final bill in bills.take(2)) {
        expect(File(p.join(tempDir.path, bill.filePath)).existsSync(), isFalse);
      }
    });

    testWidgets('a bill that fails is skipped and the counts are reported', (
      tester,
    ) async {
      final bills = threeBills();
      await pumpApp(tester, bills: bills);
      await openCategory(tester);
      await tester.longPress(find.text('1 Dec'));
      await tester.pump();
      await tester.tap(find.text('2 Dec'));
      await tester.pumpAndSettle();

      // 1 Dec's row disappears behind the screen's back, so deleting it fails.
      await tester.runAsync(() => repo.delete(bills.first.id));
      await tapTooltip(tester, 'Delete');
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('Delete'),
        ),
      );
      await waitForSnackBar(tester, '1 deleted, 1 failed');
      expect((await billsIn(tester, dec)).single.label, '3 Dec');
    });

    testWidgets('a bill that fails to move keeps its file where it was and '
        'the rest still move', (tester) async {
      final bills = threeBills();
      final first = bills.first;
      await pumpApp(tester, bills: bills);
      await openCategory(tester);
      await tester.longPress(find.text('1 Dec'));
      await tester.pump();
      await tester.tap(find.text('2 Dec'));
      await tester.pumpAndSettle();

      // 1 Dec's row disappears behind the screen's back, so its database
      // update fails after the file has moved, and the file must move back.
      await tester.runAsync(() => repo.delete(first.id));
      await moveTo(tester, month: 'Nov');
      await waitForSnackBar(tester, '1 moved to Nov 2026 · GST, 1 failed');

      expect((await billsIn(tester, nov)).single.label, '2 Dec');
      expect(File(p.join(tempDir.path, first.filePath)).existsSync(), isTrue);
      expect(
        File(p.join(tempDir.path, 'bills/2026-11/${first.id}.jpg'))
            .existsSync(),
        isFalse,
      );
    });
  });

  group('share-in', () {
    testWidgets('a share that launched the app opens the Save to month '
        'sheet', (tester) async {
      late String pdf;
      await pumpApp(
        tester,
        launchedWith: () async {
          pdf = await sharedCopy(tester, 'Invoice.pdf', [37, 80, 68, 70]);
          return [
            SharedFile(
              value: pdf,
              type: SharedMediaType.FILE,
              mimeType: 'application/pdf',
            ),
          ];
        },
      );

      await waitForSheet(tester);
      await tester.tap(find.text('Save to Dec 2026'));
      await pumpUntilFound(tester, find.text('1 bill'));
      expect(find.text('Saved to Dec 2026'), findsOneWidget);
      expect(Directory(p.dirname(pdf)).existsSync(), isFalse);
    });

    testWidgets('a share of many files that launched the app saves them all', (
      tester,
    ) async {
      await pumpApp(
        tester,
        launchedWith: () async => [
          for (var i = 1; i <= 3; i++)
            SharedFile(
              value: await sharedCopy(tester, 'IMG-20261213-WA000$i.jpg'),
              type: SharedMediaType.IMAGE,
              mimeType: 'image/jpeg',
            ),
          SharedFile(
            value: await sharedCopy(tester, 'Invoice.pdf', [37, 80, 68, 70]),
            type: SharedMediaType.FILE,
            mimeType: 'application/pdf',
          ),
        ],
      );

      await waitForSheet(tester);
      await tester.tap(find.text('Save to Dec 2026'));

      await pumpUntilFound(tester, find.text('4 bills'));
      expect(find.text('Saved to Dec 2026'), findsOneWidget);
      final bills = await tester.runAsync(
        () => repo.billsIn(const YearMonth(2026, 12)),
      );
      expect(bills!.map((b) => b.source).toSet(), {BillSource.share});
    });

    testWidgets('shared images and PDFs open the Save to month sheet on the '
        'current month, are saved as shared bills, and their cache copies '
        'are deleted', (tester) async {
      await pumpApp(tester);
      await pumpUntilFound(tester, find.text('No bills yet'));
      final image = await sharedCopy(tester, 'IMG-20261213-WA0001.jpg');
      final pdf = await sharedCopy(tester, 'Invoice.pdf', [37, 80, 68, 70]);

      shares.add([
        SharedFile(
          value: image,
          type: SharedMediaType.IMAGE,
          mimeType: 'image/jpeg',
        ),
        SharedFile(
          value: pdf,
          type: SharedMediaType.FILE,
          mimeType: 'application/pdf',
        ),
      ]);
      await waitForSheet(tester);
      await tester.tap(find.text('Save to Dec 2026'));

      await pumpUntilFound(tester, find.text('2 bills'));
      expect(find.text('Saved to Dec 2026'), findsOneWidget);
      expect(find.text('View'), findsOneWidget);
      final bills = await tester.runAsync(
        () => repo.billsIn(const YearMonth(2026, 12)),
      );
      expect(
        bills!.map((b) => b.fileType),
        unorderedEquals([BillFileType.image, BillFileType.pdf]),
      );
      expect(bills.map((b) => b.source).toSet(), {BillSource.share});
      // Each copy's whole folder is freed.
      expect(Directory(p.dirname(image)).existsSync(), isFalse);
      expect(Directory(p.dirname(pdf)).existsSync(), isFalse);
    });

    testWidgets("a file shared by plain path is the sender's own and is not "
        'deleted', (tester) async {
      await pumpApp(tester);
      await pumpUntilFound(tester, find.text('No bills yet'));

      shares.add([
        SharedFile(
          value: pdfPath,
          type: SharedMediaType.FILE,
          mimeType: 'application/pdf',
        ),
      ]);
      await waitForSheet(tester);
      await tester.tap(find.text('Save to Dec 2026'));

      await pumpUntilFound(tester, find.text('1 bill'));
      expect(File(pdfPath).existsSync(), isTrue);
    });

    testWidgets('text sent along with a file (like an email subject) is not '
        'counted as a bill', (tester) async {
      await pumpApp(tester);
      await pumpUntilFound(tester, find.text('No bills yet'));
      final pdf = await sharedCopy(tester, 'Invoice.pdf', [37, 80, 68, 70]);

      shares.add([
        SharedFile(value: 'Your bill.pdf', type: SharedMediaType.TEXT),
        SharedFile(
          value: pdf,
          type: SharedMediaType.FILE,
          mimeType: 'application/pdf',
        ),
      ]);
      await waitForSheet(tester);
      await tester.tap(find.text('Save to Dec 2026'));

      await pumpUntilFound(tester, find.text('1 bill'));
      expect(find.text('Saved to Dec 2026'), findsOneWidget);
    });

    testWidgets('a shared file with no extension is stored by its MIME type', (
      tester,
    ) async {
      await pumpApp(tester);
      await pumpUntilFound(tester, find.text('No bills yet'));
      final pdf = await sharedCopy(tester, 'invoice', [37, 80, 68, 70]);

      shares.add([
        SharedFile(
          value: pdf,
          type: SharedMediaType.FILE,
          mimeType: 'application/pdf',
        ),
      ]);
      await waitForSheet(tester);
      await tester.tap(find.text('Save to Dec 2026'));

      await pumpUntilFound(tester, find.text('1 bill'));
      final bills = await tester.runAsync(
        () => repo.billsIn(const YearMonth(2026, 12)),
      );
      expect(bills!.single.fileType, BillFileType.pdf);
      expect(bills.single.filePath, endsWith('.pdf'));
    });

    testWidgets('cancelling the sheet saves nothing and deletes the cache '
        'copies', (tester) async {
      await pumpApp(tester);
      await pumpUntilFound(tester, find.text('No bills yet'));
      final image = await sharedCopy(tester, 'photo.jpg');

      shares.add([
        SharedFile(
          value: image,
          type: SharedMediaType.IMAGE,
          mimeType: 'image/jpeg',
        ),
      ]);
      await waitForSheet(tester);
      await tester.tap(find.text('Cancel'));
      await pumpUntil(tester, () => !File(image).existsSync());

      expect(Directory(p.dirname(image)).existsSync(), isFalse);
      expect(find.text('No bills yet'), findsOneWidget);
    });

    testWidgets('a share that arrives while another save is in progress '
        'waits for it, then opens its own sheet', (tester) async {
      await pumpApp(tester);
      await pumpUntilFound(tester, find.text('No bills yet'));
      final image = await sharedCopy(tester, 'photo.jpg');

      await openAddOption(tester, 'Gallery');
      await waitForSheet(tester);
      shares.add([
        SharedFile(
          value: image,
          type: SharedMediaType.IMAGE,
          mimeType: 'image/jpeg',
        ),
      ]);
      await tester.pumpAndSettle();
      expect(find.text('Save to month'), findsOneWidget);

      await tester.tap(find.text('Save to Dec 2026'));
      await pumpUntilFound(tester, find.text('1 bill'));
      // The gallery batch is done: now the share's sheet opens (once the
      // first sheet has finished closing).
      await tester.pumpAndSettle();
      await waitForSheet(tester);
      await tester.tap(find.text('Save to Dec 2026'));

      await pumpUntilFound(tester, find.text('2 bills'));
      final bills = await tester.runAsync(
        () => repo.billsIn(const YearMonth(2026, 12)),
      );
      expect(
        bills!.map((b) => b.source),
        unorderedEquals([BillSource.gallery, BillSource.share]),
      );
    });

    testWidgets('a share that cannot be read is reported', (tester) async {
      await pumpApp(tester);
      await pumpUntilFound(tester, find.text('No bills yet'));

      shares.addError(Exception('copy failed'));

      await pumpUntilFound(tester, find.text("Couldn't open the shared files"));
    });
  });
}
