import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';

import '../data/bill_repository.dart';
import '../models/bill.dart';
import '../models/year_month.dart';

/// Turns the image at a path into JPEG bytes ready to store.
/// The app uses [compressImageToJpeg]; tests pass a fake.
typedef ImageCompressor = Future<Uint8List> Function(String sourcePath);

/// Copies picked files into app storage and records them as bills.
///
/// The picked file is only read, never kept: after import the bill lives
/// entirely inside [docsDir], so the gallery copy can be deleted safely.
class BillImporter {
  BillImporter({
    required this._repository,
    required this._docsDir,
    required this._compressImage,
    this._now = DateTime.now,
  });

  final BillRepository _repository;
  final Directory _docsDir;
  final ImageCompressor _compressImage;
  final DateTime Function() _now;

  /// Compresses the image at [sourcePath] and saves it as a bill in the
  /// current month.
  Future<Bill> importImage(
    String sourcePath, {
    required BillSource source,
  }) async {
    final now = _now();
    final month = YearMonth(now.year, now.month);
    final id = const Uuid().v4();
    // Stored with forward slashes whatever the OS, so the DB value is stable.
    final relativePath = p.posix.join('bills', month.key, '$id.jpg');

    final bytes = await _compressImage(sourcePath);
    final file = File(p.join(_docsDir.path, relativePath));
    await file.parent.create(recursive: true);
    await file.writeAsBytes(bytes);

    final bill = Bill(
      id: id,
      month: month,
      filePath: relativePath,
      fileType: BillFileType.image,
      source: source,
      addedAt: now.millisecondsSinceEpoch,
      sizeBytes: bytes.length,
    );
    try {
      await _repository.add(bill);
    } catch (_) {
      // A file with no DB row would never be shown or exported: remove it.
      await file.delete();
      rethrow;
    }
    return bill;
  }
}
