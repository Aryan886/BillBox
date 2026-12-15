import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';

import '../data/bill_repository.dart';
import '../models/bill.dart';
import '../models/bill_category.dart';
import '../models/year_month.dart';
import '../utils/bill_paths.dart';
import '../utils/file_types.dart';

/// Thrown when asked to import a file that is neither an image nor a PDF.
class UnsupportedBillFileException implements Exception {
  UnsupportedBillFileException(this.path);

  final String path;

  @override
  String toString() => 'UnsupportedBillFileException: $path';
}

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

  /// Saves the file at [sourcePath] as a bill filed under [month] and
  /// [category], with an optional [note]. Images are compressed to JPEG;
  /// PDFs are copied as they are. Throws [UnsupportedBillFileException] for
  /// any other file.
  ///
  /// [mimeType] is the type the sending app gave a shared file; see
  /// [billFileTypeFor] for how it's used.
  Future<Bill> importFile(
    String sourcePath, {
    required BillSource source,
    required YearMonth month,
    required BillCategory category,
    String? note,
    String? mimeType,
  }) async {
    final fileType = billFileTypeFor(sourcePath, mimeType: mimeType);
    if (fileType == null) throw UnsupportedBillFileException(sourcePath);

    final now = _now();
    final id = const Uuid().v4();
    final (extension, bytes) = switch (fileType) {
      BillFileType.image => ('jpg', await _compressImage(sourcePath)),
      BillFileType.pdf => ('pdf', await File(sourcePath).readAsBytes()),
    };
    // Stored with forward slashes whatever the OS, so the DB value is stable.
    final relativePath = p.posix.join('bills', month.key, '$id.$extension');
    final file = billFile(_docsDir, relativePath);
    await file.parent.create(recursive: true);
    await file.writeAsBytes(bytes);

    final bill = Bill(
      id: id,
      month: month,
      category: category,
      filePath: relativePath,
      fileType: fileType,
      source: source,
      note: note,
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
