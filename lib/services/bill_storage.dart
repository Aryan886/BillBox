import 'dart:io';

import 'package:path/path.dart' as p;

import '../data/bill_repository.dart';
import '../models/bill.dart';
import '../models/year_month.dart';

/// Moves and deletes stored bills, keeping each bill's file and its
/// database row in step.
class BillStorage {
  BillStorage({required this._repository, required this._docsDir});

  final BillRepository _repository;
  final Directory _docsDir;

  File _fileAt(String relativePath) =>
      File(p.join(_docsDir.path, relativePath));

  /// Files [bill] under [month]: its file moves to `bills/<month>/` first,
  /// then the database is updated. If the update fails the file is moved
  /// back, so the row never points at a missing file.
  Future<void> move(Bill bill, YearMonth month) async {
    final newPath = p.posix.join(
      'bills',
      month.key,
      p.posix.basename(bill.filePath),
    );
    final oldFile = _fileAt(bill.filePath);
    final newFile = _fileAt(newPath);
    await newFile.parent.create(recursive: true);
    await oldFile.rename(newFile.path);
    try {
      await _repository.moveTo(bill.id, month, newFilePath: newPath);
    } catch (_) {
      await newFile.rename(oldFile.path);
      rethrow;
    }
  }

  /// Removes [bill]: its database row, then its file. Row first, so a
  /// failure never leaves a bill on screen whose file is gone.
  Future<void> delete(Bill bill) async {
    await _repository.delete(bill.id);
    final file = _fileAt(bill.filePath);
    if (await file.exists()) await file.delete();
  }
}
