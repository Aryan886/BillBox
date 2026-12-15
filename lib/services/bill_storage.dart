import 'dart:io';

import 'package:path/path.dart' as p;

import '../data/bill_repository.dart';
import '../models/bill.dart';
import '../models/bill_category.dart';
import '../models/year_month.dart';
import '../utils/bill_paths.dart';

/// Moves and deletes stored bills, keeping each bill's file and its
/// database row in step.
class BillStorage {
  BillStorage({required this._repository, required this._docsDir});

  final BillRepository _repository;
  final Directory _docsDir;

  /// Files [bill] under [month] and [category].
  ///
  /// When the month changes, the file moves to `bills/<month>/` first, then
  /// the database is updated. If the update fails the file is moved back, so
  /// the row never points at a missing file. A category lives only in the
  /// database, so changing just the category moves no file.
  Future<void> move(Bill bill, YearMonth month, BillCategory category) async {
    if (month == bill.month) {
      return _repository.moveTo(
        bill.id,
        month,
        category,
        filePath: bill.filePath,
      );
    }
    final newPath = p.posix.join(
      'bills',
      month.key,
      p.posix.basename(bill.filePath),
    );
    final oldFile = billFile(_docsDir, bill.filePath);
    final newFile = billFile(_docsDir, newPath);
    await newFile.parent.create(recursive: true);
    await oldFile.rename(newFile.path);
    try {
      await _repository.moveTo(bill.id, month, category, filePath: newPath);
    } catch (_) {
      await newFile.rename(oldFile.path);
      rethrow;
    }
  }

  /// Removes [bill]: its database row, then its file. Row first, so a
  /// failure never leaves a bill on screen whose file is gone.
  Future<void> delete(Bill bill) async {
    await _repository.delete(bill.id);
    try {
      await billFile(_docsDir, bill.filePath).delete();
    } on FileSystemException {
      // The bill is already gone for the user. A file that couldn't be
      // removed (or was already missing) is only unused space, so this
      // isn't reported as a failed delete.
    }
  }
}
