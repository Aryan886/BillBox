import 'package:sqflite/sqflite.dart';

import '../models/bill.dart';
import '../models/month_summary.dart';
import '../models/year_month.dart';

/// Thrown when an update targets a bill id that isn't in the database.
class BillNotFoundException implements Exception {
  BillNotFoundException(this.id);

  final String id;

  @override
  String toString() => 'BillNotFoundException: no bill with id $id';
}

/// Reads and writes bill metadata in the `bills` table.
///
/// This class only touches the database. Copying, moving and deleting the
/// bill files themselves is done by the file storage service.
class BillRepository {
  BillRepository(this._db);

  final Database _db;

  Future<void> add(Bill bill) async {
    await _db.insert('bills', bill.toMap());
  }

  /// All bills filed under [month], oldest first.
  Future<List<Bill>> billsIn(YearMonth month) async {
    final rows = await _db.query(
      'bills',
      where: 'year = ? AND month = ?',
      whereArgs: [month.year, month.month],
      orderBy: 'added_at ASC',
    );
    return rows.map(Bill.fromMap).toList();
  }

  /// Files bill [id] under [month]. The caller has already moved the file
  /// to [newFilePath] (bills/YYYY-MM/ changes with the month).
  Future<void> moveTo(
    String id,
    YearMonth month, {
    required String newFilePath,
  }) async {
    final changed = await _db.update(
      'bills',
      {'year': month.year, 'month': month.month, 'file_path': newFilePath},
      where: 'id = ?',
      whereArgs: [id],
    );
    if (changed == 0) throw BillNotFoundException(id);
  }

  /// Sets the note of bill [id]; null removes it.
  Future<void> updateNote(String id, String? note) async {
    await _db.update('bills', {'note': note}, where: 'id = ?', whereArgs: [id]);
  }

  /// Removes bill [id] from the database (the file is deleted separately).
  Future<void> delete(String id) async {
    await _db.delete('bills', where: 'id = ?', whereArgs: [id]);
  }

  /// Every month that has at least one bill, newest month first.
  Future<List<MonthSummary>> months() async {
    // One row per month: that month's most recently added bill, plus how
    // many bills the month has. Written with plain subqueries (no window
    // functions) because Android 7 ships an old SQLite that lacks them.
    final rows = await _db.rawQuery('''
      SELECT b.*,
             (SELECT COUNT(*) FROM bills c
               WHERE c.year = b.year AND c.month = b.month) AS bill_count
      FROM bills b
      WHERE b.id = (SELECT l.id FROM bills l
                     WHERE l.year = b.year AND l.month = b.month
                     ORDER BY l.added_at DESC, l.id DESC
                     LIMIT 1)
      ORDER BY b.year DESC, b.month DESC
    ''');
    return [
      for (final row in rows)
        MonthSummary(
          month: YearMonth(row['year'] as int, row['month'] as int),
          billCount: row['bill_count'] as int,
          latestBill: Bill.fromMap(row),
        ),
    ];
  }
}
