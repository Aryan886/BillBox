import 'dart:io';
import 'dart:typed_data';

import 'package:billbox/data/bill_repository.dart';
import 'package:billbox/data/database.dart';
import 'package:billbox/models/bill.dart';
import 'package:billbox/models/year_month.dart';
import 'package:billbox/services/bill_importer.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

const dec2026 = YearMonth(2026, 12);

void main() {
  late Database db;
  late BillRepository repo;
  late Directory tempDir;
  late Directory docsDir;
  late BillImporter importer;

  /// Stands in for the real JPEG compressor (a plugin, so it can't run here).
  final compressedBytes = Uint8List.fromList(
    List.generate(1234, (i) => i % 256),
  );
  Future<Uint8List> fakeCompress(String sourcePath) async => compressedBytes;

  setUpAll(sqfliteFfiInit);

  setUp(() async {
    db = await openBillDatabase(databaseFactoryFfi, inMemoryDatabasePath);
    repo = BillRepository(db);
    tempDir = await Directory.systemTemp.createTemp('billbox_test_');
    docsDir = await Directory(p.join(tempDir.path, 'docs')).create();
    importer = BillImporter(
      repository: repo,
      docsDir: docsDir,
      compressImage: fakeCompress,
      now: () => DateTime(2026, 12, 13, 10, 30),
    );
  });

  tearDown(() async {
    await db.close();
    await tempDir.delete(recursive: true);
  });

  /// A file in the "gallery", outside the app's documents directory.
  Future<String> galleryImage() async {
    final file = File(p.join(tempDir.path, 'gallery', 'IMG_0001.heic'));
    await file.create(recursive: true);
    await file.writeAsBytes([9, 9, 9]);
    return file.path;
  }

  test('a gallery image is stored compressed as bills/YYYY-MM/<id>.jpg '
      'in the current month', () async {
    await importer.importImage(
      await galleryImage(),
      source: BillSource.gallery,
    );

    final bill = (await repo.billsIn(dec2026)).single;
    expect(bill.filePath, 'bills/2026-12/${bill.id}.jpg');
    expect(bill.id, matches(RegExp(r'^[0-9a-f-]{36}$')));
    expect(bill.fileType, BillFileType.image);
    expect(bill.source, BillSource.gallery);
    expect(bill.addedAt, DateTime(2026, 12, 13, 10, 30).millisecondsSinceEpoch);
    expect(bill.sizeBytes, 1234);
    expect(
      await File(p.join(docsDir.path, bill.filePath)).readAsBytes(),
      compressedBytes,
    );
  });

  test('the bill survives the gallery original being deleted', () async {
    final original = await galleryImage();
    final bill = await importer.importImage(
      original,
      source: BillSource.gallery,
    );

    await File(original).delete();

    expect(bill.filePath, isNot(contains('gallery')));
    expect(await File(p.join(docsDir.path, bill.filePath)).exists(), isTrue);
  });

  test(
    'if the bill cannot be recorded, no stored file is left behind',
    () async {
      final original = await galleryImage();
      await db.close(); // makes the repository insert fail

      await expectLater(
        importer.importImage(original, source: BillSource.gallery),
        throwsA(anything),
      );

      final stored = Directory(p.join(docsDir.path, 'bills'));
      final leftovers = await stored.exists()
          ? await stored.list(recursive: true).where((e) => e is File).toList()
          : [];
      expect(leftovers, isEmpty);
    },
  );
}
