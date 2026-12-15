import 'package:sqflite/sqflite.dart';

/// Bump this and add an `onUpgrade` step whenever the schema changes.
const _schemaVersion = 1;

/// Opens (and on first run creates) the BillBox database at [path].
///
/// [factory] is passed in so tests can use an in-memory database on the PC
/// (sqflite_common_ffi), while the app uses sqflite's normal Android factory.
Future<Database> openBillDatabase(DatabaseFactory factory, String path) {
  return factory.openDatabase(
    path,
    options: OpenDatabaseOptions(
      version: _schemaVersion,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE bills (
            id         TEXT PRIMARY KEY,
            year       INTEGER NOT NULL,
            month      INTEGER NOT NULL,
            category   TEXT NOT NULL,
            file_path  TEXT NOT NULL,
            file_type  TEXT NOT NULL,
            source     TEXT NOT NULL,
            note       TEXT,
            added_at   INTEGER NOT NULL,
            size_bytes INTEGER NOT NULL
          )
        ''');
        // Most queries filter or group by month, so index it.
        await db.execute('CREATE INDEX bills_by_month ON bills (year, month)');
      },
    ),
  );
}
