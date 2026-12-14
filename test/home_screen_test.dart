import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:billbox/data/bill_repository.dart';
import 'package:billbox/data/database.dart';
import 'package:billbox/data/providers.dart';
import 'package:billbox/main.dart';
import 'package:billbox/models/bill.dart';
import 'package:billbox/models/year_month.dart';
import 'package:billbox/screens/bill_viewer_screen.dart';
import 'package:billbox/services/bill_importer.dart';
import 'package:billbox/services/pdf_thumbnail.dart';
import 'package:billbox/services/pickers.dart';
import 'package:billbox/widgets/bill_thumbnail.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_sharing_intent/model/sharing_file.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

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

  /// Widget tests run on a fake clock, but the database and file writes are
  /// real I/O. This lets real time pass in small steps until [done] is true.
  Future<void> pumpUntil(WidgetTester tester, bool Function() done) async {
    for (var i = 0; i < 150 && !done(); i++) {
      await tester.runAsync(
        () => Future.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump();
    }
  }

  /// [pumpUntil] [finder] finds exactly one widget.
  Future<void> pumpUntilFound(WidgetTester tester, Finder finder) async {
    await pumpUntil(tester, () => finder.evaluate().isNotEmpty);
    expect(finder, findsOneWidget);
  }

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
  }) async {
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
    String? note,
  }) {
    final id = '${month.key}-$addedAt';
    final extension = type == BillFileType.pdf ? 'pdf' : 'jpg';
    return Bill(
      id: id,
      month: month,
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

  /// A tall screen, so every home section is laid out at once.
  void useTallScreen(WidgetTester tester) {
    tester.view.physicalSize = const Size(800, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  testWidgets('months are grouped into FY sections, newest first, two '
      'month tiles per row', (tester) async {
    useTallScreen(tester);
    await pumpApp(
      tester,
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

  /// Waits for [message] in a snackbar.
  Future<void> waitForSnackBar(WidgetTester tester, String message) async {
    await pumpUntilFound(
      tester,
      find.descendant(of: find.byType(SnackBar), matching: find.text(message)),
    );
    await tester.pumpAndSettle();
  }

  group('month screen', () {
    /// Waits for the month screen titled [title] to open and load its bills.
    Future<void> openedMonthScreen(WidgetTester tester, String title) async {
      await pumpUntilFound(
        tester,
        find.descendant(of: find.byType(AppBar), matching: find.text(title)),
      );
      await pumpUntil(
        tester,
        () => find.byType(CircularProgressIndicator).evaluate().isEmpty,
      );
      await tester.pumpAndSettle(); // finish the page transition
    }

    const dec = YearMonth(2026, 12);
    const nov = YearMonth(2026, 11);

    testWidgets("tapping a month tile shows that month's bills, three per "
        'row', (tester) async {
      await pumpApp(
        tester,
        bills: [
          for (var i = 0; i < 4; i++) storedBill(dec, addedAt: i),
          storedBill(nov),
        ],
      );
      await pumpUntilFound(tester, find.text('4 bills'));

      await tester.tap(find.text('Dec 2026'));
      await openedMonthScreen(tester, 'Dec 2026');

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
      await pumpUntilFound(tester, find.text('1 bill'));

      await tester.tap(find.text('Dec 2026'));
      await openedMonthScreen(tester, 'Dec 2026');

      final image = tester.widget<Image>(
        find.descendant(
          of: find.byType(BillThumbnail),
          matching: find.byType(Image),
        ),
      );
      expect((image.image as MemoryImage).bytes, firstPage);
      expect(find.text('PDF'), findsOneWidget);
    });

    testWidgets('"+" on a month screen saves into that month, and its grid '
        'shows the new bill', (tester) async {
      await pumpApp(tester, bills: [storedBill(nov)]);
      await pumpUntilFound(tester, find.text('1 bill'));
      await tester.tap(find.text('Nov 2026'));
      await openedMonthScreen(tester, 'Nov 2026');

      await openAddOption(tester, 'Gallery');
      await pumpUntilFound(tester, find.text('Save to Nov 2026'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save to Nov 2026'));

      await pumpUntil(
        tester,
        () => find.byType(BillThumbnail).evaluate().length == 2,
      );
      expect(find.byType(BillThumbnail), findsNWidgets(2));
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
      await openedMonthScreen(tester, 'Dec 2026');

      expect(find.byType(BillThumbnail), findsOneWidget);
    });

    testWidgets('saving to the month already open has no View action', (
      tester,
    ) async {
      await pumpApp(tester, bills: [storedBill(nov)]);
      await pumpUntilFound(tester, find.text('1 bill'));
      await tester.tap(find.text('Nov 2026'));
      await openedMonthScreen(tester, 'Nov 2026');

      await openAddOption(tester, 'Gallery');
      await pumpUntilFound(tester, find.text('Save to Nov 2026'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save to Nov 2026'));

      await pumpUntilFound(tester, find.text('Saved to Nov 2026'));
      expect(find.text('View'), findsNothing);
    });

    testWidgets('each bill is labelled with its note, or the day it was '
        'added if it has none', (tester) async {
      final dec12 = DateTime(2026, 12, 12, 10).millisecondsSinceEpoch;
      await pumpApp(
        tester,
        bills: [
          storedBill(dec, addedAt: dec12, note: 'Electricity'),
          storedBill(dec, addedAt: dec12 + 1),
        ],
      );
      await pumpUntilFound(tester, find.text('2 bills'));

      await tester.tap(find.text('Dec 2026'));
      await openedMonthScreen(tester, 'Dec 2026');

      expect(find.text('Electricity'), findsOneWidget);
      expect(find.text('12 Dec'), findsOneWidget);
    });
  });

  group('viewer', () {
    const dec = YearMonth(2026, 12);

    /// Opens Dec 2026 and taps the bill labelled [label].
    Future<void> openBill(WidgetTester tester, String label) async {
      await pumpUntilFound(tester, find.text('Dec 2026'));
      await tester.tap(find.text('Dec 2026'));
      await pumpUntilFound(tester, find.text(label));
      await tester.pumpAndSettle();
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
      await letFileReadsFinish(tester);
    }

    /// The viewer's title: the open bill's label.
    String viewerTitle(WidgetTester tester) => tester
        .widget<Text>(
          find.descendant(of: find.byType(AppBar), matching: find.byType(Text)),
        )
        .data!;

    testWidgets("tapping a bill opens it full screen, titled with its note", (
      tester,
    ) async {
      await pumpApp(
        tester,
        bills: [
          storedBill(dec, addedAt: 1, note: 'Electricity'),
          storedBill(dec, addedAt: 2, note: 'Rent'),
        ],
      );
      await openBill(tester, 'Rent');

      expect(find.byType(BillViewerScreen), findsOneWidget);
      expect(find.byType(InteractiveViewer), findsOneWidget);
      expect(viewerTitle(tester), 'Rent');
    });

    testWidgets("swiping sideways moves through the month's bills in order", (
      tester,
    ) async {
      await pumpApp(
        tester,
        bills: [
          storedBill(dec, addedAt: 1, note: 'Electricity'),
          storedBill(dec, addedAt: 2, note: 'Rent'),
          storedBill(dec, addedAt: 3, note: 'Petrol'),
        ],
      );
      await openBill(tester, 'Electricity');

      await tester.fling(find.byType(PageView), const Offset(-400, 0), 1000);
      await tester.pumpAndSettle();
      expect(viewerTitle(tester), 'Rent');

      await tester.fling(find.byType(PageView), const Offset(-400, 0), 1000);
      await tester.pumpAndSettle();
      expect(viewerTitle(tester), 'Petrol');

      await tester.fling(find.byType(PageView), const Offset(400, 0), 1000);
      await tester.pumpAndSettle();
      expect(viewerTitle(tester), 'Rent');
    });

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

    testWidgets('Edit note renames the bill in the viewer and the grid', (
      tester,
    ) async {
      await pumpApp(tester, bills: [storedBill(dec, note: 'Electricity')]);
      await openBill(tester, 'Electricity');

      await tapAction(tester, 'Edit note');
      await tester.enterText(find.byType(TextField), '  Water  ');
      await tester.tap(find.text('Save'));
      await waitForSnackBar(tester, 'Note saved');

      expect(viewerTitle(tester), 'Water');
      expect((await billsIn(tester, dec)).single.note, 'Water');
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('Water'), findsOneWidget);
    });

    testWidgets('clearing the note labels the bill with its date again', (
      tester,
    ) async {
      final dec12 = DateTime(2026, 12, 12, 10).millisecondsSinceEpoch;
      await pumpApp(
        tester,
        bills: [storedBill(dec, addedAt: dec12, note: 'Electricity')],
      );
      await openBill(tester, 'Electricity');

      await tapAction(tester, 'Edit note');
      await tester.enterText(find.byType(TextField), '   ');
      await tester.tap(find.text('Save'));
      await waitForSnackBar(tester, 'Note saved');

      expect(viewerTitle(tester), '12 Dec');
      expect((await billsIn(tester, dec)).single.note, isNull);
    });

    testWidgets('cancelling the delete confirmation keeps the bill', (
      tester,
    ) async {
      await pumpApp(tester, bills: [storedBill(dec, note: 'Rent')]);
      await openBill(tester, 'Rent');

      await tapAction(tester, 'Delete');
      expect(find.text('Delete this bill?'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      expect(viewerTitle(tester), 'Rent');
      expect(await billsIn(tester, dec), hasLength(1));
    });

    testWidgets('deleting a bill removes it and its file and shows the next '
        'one', (tester) async {
      final rent = storedBill(dec, addedAt: 1, note: 'Rent');
      await pumpApp(
        tester,
        bills: [
          rent,
          storedBill(dec, addedAt: 2, note: 'Petrol'),
        ],
      );
      await openBill(tester, 'Rent');

      await tapAction(tester, 'Delete');
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('Delete'),
        ),
      );
      await waitForSnackBar(tester, 'Bill deleted');

      expect(viewerTitle(tester), 'Petrol');
      expect((await billsIn(tester, dec)).single.note, 'Petrol');
      expect(File(p.join(tempDir.path, rent.filePath)).existsSync(), isFalse);
    });

    testWidgets("deleting a month's last bill goes back to Home, where the "
        'month is gone', (tester) async {
      await pumpApp(
        tester,
        bills: [
          storedBill(dec, addedAt: 1, note: 'Rent'),
          storedBill(dec, addedAt: 2, note: 'Petrol'),
        ],
      );
      await openBill(tester, 'Petrol');

      // Petrol is the last page, so the pager steps back to Rent.
      for (final expected in ['Rent', null]) {
        await letFileReadsFinish(tester);
        await tapAction(tester, 'Delete');
        await tester.tap(
          find.descendant(
            of: find.byType(AlertDialog),
            matching: find.text('Delete'),
          ),
        );
        await waitForSnackBar(tester, 'Bill deleted');
        if (expected != null) expect(viewerTitle(tester), expected);
      }

      await pumpUntilFound(tester, find.text('No bills yet'));
      await tester.pumpAndSettle(); // the viewer and month screen slide away
      expect(find.byType(BillViewerScreen), findsNothing);
      expect(await billsIn(tester, dec), isEmpty);
    });

    testWidgets('Move files the bill under the month picked, and both months '
        'update', (tester) async {
      const nov = YearMonth(2026, 11);
      final rent = storedBill(dec, addedAt: 1, note: 'Rent');
      await pumpApp(
        tester,
        bills: [
          rent,
          storedBill(dec, addedAt: 2, note: 'Petrol'),
        ],
      );
      await openBill(tester, 'Rent');

      await tapAction(tester, 'Move');
      // The bill's own month starts selected, and moving there is disabled.
      final moveButton = find.widgetWithText(FilledButton, 'Move to Dec 2026');
      expect(tester.widget<FilledButton>(moveButton).onPressed, isNull);
      await tester.tap(find.text('Nov'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Move to Nov 2026'));
      await waitForSnackBar(tester, 'Moved to Nov 2026');

      expect(viewerTitle(tester), 'Petrol');
      final moved = (await billsIn(tester, nov)).single;
      expect(moved.note, 'Rent');
      expect(
        File(p.join(tempDir.path, 'bills/2026-11/${rent.id}.jpg')).existsSync(),
        isTrue,
      );

      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.pageBack();
      await pumpUntilFound(tester, find.text('Nov 2026'));
      expect(find.text('1 bill'), findsNWidgets(2));
    });
  });

  group('multi-select', () {
    const dec = YearMonth(2026, 12);
    const nov = YearMonth(2026, 11);

    /// Opens Dec 2026 and waits for its bills, labelled [labels].
    Future<void> openDec(WidgetTester tester, List<String> labels) async {
      await pumpUntilFound(tester, find.text('Dec 2026'));
      await tester.tap(find.text('Dec 2026'));
      for (final label in labels) {
        await pumpUntilFound(tester, find.text(label));
      }
      await tester.pumpAndSettle();
      await letFileReadsFinish(tester);
    }

    List<Bill> threeBills() => [
      storedBill(dec, addedAt: 1, note: 'Rent'),
      storedBill(dec, addedAt: 2, note: 'Petrol'),
      storedBill(dec, addedAt: 3, note: 'Phone'),
    ];

    Finder appBarText(String text) =>
        find.descendant(of: find.byType(AppBar), matching: find.text(text));

    Future<void> tapTooltip(WidgetTester tester, String tooltip) async {
      await tester.tap(find.byTooltip(tooltip));
      await tester.pumpAndSettle();
    }

    testWidgets('long-press starts selecting, taps toggle bills, and '
        'unselecting the last one ends it', (tester) async {
      await pumpApp(tester, bills: threeBills());
      await openDec(tester, ['Rent', 'Petrol', 'Phone']);

      await tester.longPress(find.text('Rent'));
      await tester.pumpAndSettle();
      expect(appBarText('1 selected'), findsOneWidget);
      // No adding bills while selecting.
      expect(find.byIcon(Icons.add), findsNothing);

      // A tap now selects instead of opening the viewer.
      await tester.tap(find.text('Petrol'));
      await tester.pumpAndSettle();
      expect(appBarText('2 selected'), findsOneWidget);
      expect(find.byType(BillViewerScreen), findsNothing);

      await tester.tap(find.text('Rent'));
      await tester.tap(find.text('Petrol'));
      await tester.pumpAndSettle();
      expect(appBarText('Dec 2026'), findsOneWidget);
      expect(find.byIcon(Icons.add), findsOneWidget);
    });

    testWidgets('back ends selection mode and stays on the month', (
      tester,
    ) async {
      await pumpApp(tester, bills: threeBills());
      await openDec(tester, ['Rent']);
      await tester.longPress(find.text('Rent'));
      await tester.pumpAndSettle();

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(appBarText('Dec 2026'), findsOneWidget);
      expect(find.text('Rent'), findsOneWidget);

      // A second back leaves the month as usual.
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Rent'), findsNothing);
    });

    testWidgets('the close button ends selection mode', (tester) async {
      await pumpApp(tester, bills: threeBills());
      await openDec(tester, ['Rent']);
      await tester.longPress(find.text('Rent'));
      await tester.pumpAndSettle();

      await tapTooltip(tester, 'Cancel selection');
      expect(appBarText('Dec 2026'), findsOneWidget);
    });

    testWidgets('Select all selects every bill in the month', (tester) async {
      await pumpApp(tester, bills: threeBills());
      await openDec(tester, ['Rent']);
      await tester.longPress(find.text('Rent'));
      await tester.pumpAndSettle();

      await tapTooltip(tester, 'Select all');
      expect(appBarText('3 selected'), findsOneWidget);
      final selectAll = find.widgetWithIcon(IconButton, Icons.select_all);
      expect(tester.widget<IconButton>(selectAll).onPressed, isNull);
    });

    testWidgets('Move files the selected bills under the month picked', (
      tester,
    ) async {
      final bills = threeBills();
      await pumpApp(tester, bills: bills);
      await openDec(tester, ['Rent', 'Petrol', 'Phone']);
      await tester.longPress(find.text('Rent'));
      await tester.pump();
      await tester.tap(find.text('Phone'));
      await tester.pumpAndSettle();

      await tapTooltip(tester, 'Move');
      await tester.tap(find.text('Nov'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Move to Nov 2026'));
      await waitForSnackBar(tester, 'Moved 2 bills to Nov 2026');

      // Selection mode ended and only Petrol is left here.
      expect(appBarText('Dec 2026'), findsOneWidget);
      expect(find.text('Petrol'), findsOneWidget);
      expect(find.text('Rent'), findsNothing);
      expect((await billsIn(tester, dec)).single.note, 'Petrol');
      final moved = await billsIn(tester, nov);
      expect(moved.map((b) => b.note), ['Rent', 'Phone']);
      for (final bill in moved) {
        expect(File(p.join(tempDir.path, bill.filePath)).existsSync(), isTrue);
        expect(bill.filePath, startsWith('bills/2026-11/'));
      }
    });

    testWidgets("moving all of a month's bills goes back to Home", (
      tester,
    ) async {
      await pumpApp(tester, bills: threeBills());
      await openDec(tester, ['Rent']);
      await tester.longPress(find.text('Rent'));
      await tester.pumpAndSettle();
      await tapTooltip(tester, 'Select all');

      await tapTooltip(tester, 'Move');
      await tester.tap(find.text('Nov'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Move to Nov 2026'));
      // The month screen closes; the snackbar shows on Home.
      await pumpUntilFound(tester, find.text('Nov 2026'));
      await tester.pumpAndSettle();
      expect(find.text('Moved 3 bills to Nov 2026'), findsOneWidget);
      expect(find.text('Dec 2026'), findsNothing);
      expect(find.text('3 bills'), findsOneWidget);
    });

    testWidgets('Delete asks first, then deletes the selected bills and '
        'their files', (tester) async {
      final bills = threeBills();
      await pumpApp(tester, bills: bills);
      await openDec(tester, ['Rent', 'Petrol', 'Phone']);
      await tester.longPress(find.text('Rent'));
      await tester.pump();
      await tester.tap(find.text('Petrol'));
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

      expect(appBarText('Dec 2026'), findsOneWidget);
      expect((await billsIn(tester, dec)).single.note, 'Phone');
      for (final bill in bills.take(2)) {
        expect(File(p.join(tempDir.path, bill.filePath)).existsSync(), isFalse);
      }
    });

    testWidgets('a bill that fails is skipped and the counts are reported', (
      tester,
    ) async {
      final bills = threeBills();
      await pumpApp(tester, bills: bills);
      await openDec(tester, ['Rent', 'Petrol']);
      await tester.longPress(find.text('Rent'));
      await tester.pump();
      await tester.tap(find.text('Petrol'));
      await tester.pumpAndSettle();

      // Rent's row disappears behind the screen's back, so deleting it fails.
      await tester.runAsync(() => repo.delete(bills.first.id));
      await tapTooltip(tester, 'Delete');
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('Delete'),
        ),
      );
      await waitForSnackBar(tester, '1 deleted, 1 failed');
      expect((await billsIn(tester, dec)).single.note, 'Phone');
    });

    testWidgets('a bill that fails to move keeps its file where it was and '
        'the rest still move', (tester) async {
      final bills = threeBills();
      final rent = bills.first;
      await pumpApp(tester, bills: bills);
      await openDec(tester, ['Rent', 'Petrol']);
      await tester.longPress(find.text('Rent'));
      await tester.pump();
      await tester.tap(find.text('Petrol'));
      await tester.pumpAndSettle();

      // Rent's row disappears behind the screen's back, so its database
      // update fails after the file has moved, and the file must move back.
      await tester.runAsync(() => repo.delete(rent.id));
      await tapTooltip(tester, 'Move');
      await tester.tap(find.text('Nov'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Move to Nov 2026'));
      await waitForSnackBar(tester, '1 moved to Nov 2026, 1 failed');

      expect((await billsIn(tester, nov)).single.note, 'Petrol');
      expect(File(p.join(tempDir.path, rent.filePath)).existsSync(), isTrue);
      expect(
        File(p.join(tempDir.path, 'bills/2026-11/${rent.id}.jpg')).existsSync(),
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
