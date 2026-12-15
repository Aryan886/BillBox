import 'bill_category.dart';
import 'year_month.dart';

enum BillFileType { image, pdf }

/// Where a bill came from.
enum BillSource { camera, gallery, file, share }

/// One stored bill: a JPEG or PDF file inside the app's documents directory.
class Bill {
  const Bill({
    required this.id,
    required this.month,
    required this.category,
    required this.filePath,
    required this.fileType,
    required this.source,
    this.note,
    required this.addedAt,
    required this.sizeBytes,
  });

  /// UUID, also used as the file name.
  final String id;

  /// The month the user filed this bill under.
  final YearMonth month;

  /// What kind of bill this is: GST, Kaccha bill or Client Receipt.
  final BillCategory category;

  /// Path relative to the app documents directory, e.g. `bills/2026-04/<id>.jpg`.
  /// Relative because the absolute path of the documents directory can change.
  final String filePath;

  final BillFileType fileType;
  final BillSource source;
  final String? note;

  /// When the bill was added, in milliseconds since epoch.
  final int addedAt;

  final int sizeBytes;

  /// What the bill is called on screen: its note ("Electricity"), or the
  /// day it was added ("12 Dec") when it has none. Display only: the stored
  /// file keeps its `<id>.jpg|.pdf` name.
  String get label {
    if (note case final note?) return note;
    final added = DateTime.fromMillisecondsSinceEpoch(addedAt);
    return '${added.day} ${YearMonth.of(added).shortName}';
  }

  /// Converts to a row for the `bills` table. Enums are stored by name.
  Map<String, Object?> toMap() => {
    'id': id,
    'year': month.year,
    'month': month.month,
    'category': category.name,
    'file_path': filePath,
    'file_type': fileType.name,
    'source': source.name,
    'note': note,
    'added_at': addedAt,
    'size_bytes': sizeBytes,
  };

  /// Builds a Bill from a row of the `bills` table.
  factory Bill.fromMap(Map<String, Object?> row) => Bill(
    id: row['id'] as String,
    month: YearMonth(row['year'] as int, row['month'] as int),
    category: BillCategory.values.byName(row['category'] as String),
    filePath: row['file_path'] as String,
    fileType: BillFileType.values.byName(row['file_type'] as String),
    source: BillSource.values.byName(row['source'] as String),
    note: row['note'] as String?,
    addedAt: row['added_at'] as int,
    sizeBytes: row['size_bytes'] as int,
  );
}
