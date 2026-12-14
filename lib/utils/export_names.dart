import 'package:path/path.dart' as p;

import '../models/bill.dart';
import '../models/year_month.dart';

/// A bill and the path it gets inside the exported ZIP.
typedef ZipEntry = ({Bill bill, String zipPath});

/// Where each of [bills] goes in the ZIP. [bills] must be grouped by month
/// and oldest first within a month, as BillRepository.billsIn returns them.
///
/// Each month gets a folder (`2026-04_Apr/`). Inside it, bills with a note
/// go in one folder per note (`Electricity/`); bills without one sit loose
/// in the month folder. Files are named by the day they were added and a
/// counter that runs within their folder: `2026-04-12_01.jpg`.
///
/// Notes that differ only in case or spacing ("electricity ",
/// "Electricity") share a folder, spelled like the earliest bill's note.
List<ZipEntry> zipEntriesFor(List<Bill> bills) {
  // "2026-04_Apr/electricity" -> "2026-04_Apr/Electricity"
  final noteFolders = <String, String>{};
  // How many files each folder has so far.
  final counts = <String, int>{};
  final entries = <ZipEntry>[];
  for (final bill in bills) {
    final monthFolder = bill.month.zipFolderName;
    final noteFolder = _folderName(bill.note);
    final folder = noteFolder == null
        ? monthFolder
        : noteFolders.putIfAbsent(
            '$monthFolder/${noteFolder.toLowerCase()}',
            () => '$monthFolder/$noteFolder',
          );
    final count = counts[folder] = (counts[folder] ?? 0) + 1;

    final added = DateTime.fromMillisecondsSinceEpoch(bill.addedAt);
    final day = added.day.toString().padLeft(2, '0');
    final counter = count.toString().padLeft(2, '0');
    final extension = p.extension(bill.filePath);
    entries.add((
      bill: bill,
      zipPath: '$folder/${YearMonth.of(added).key}-${day}_$counter$extension',
    ));
  }
  return entries;
}

/// Longest note folder name; longer notes are cut.
const _maxFolderLength = 50;

/// [note] as a folder name, or null if it makes none (no note, or only
/// spaces and dots). Characters that file systems refuse become `_`.
/// Leading and trailing dots go too, so a note like ".." can't point the
/// folder outside its month when the ZIP is unpacked.
String? _folderName(String? note) {
  if (note == null) return null;
  var name = note
      .replaceAll(RegExp(r'[/\\:*?"<>|\x00-\x1f]'), '_')
      .replaceAll(RegExp(r'\s+'), ' ');
  if (name.length > _maxFolderLength) {
    name = name.substring(0, _maxFolderLength);
  }
  name = name.replaceAll(RegExp(r'^[ .]+|[ .]+$'), '');
  return name.isEmpty ? null : name;
}

/// The ZIP's own file name: `BillBox_2026-04_to_2027-03.zip` from the
/// first and last of [months] (oldest first), or `BillBox_2026-04.zip` for
/// one month.
String zipNameFor(List<YearMonth> months) {
  final first = months.first.key;
  final last = months.last.key;
  return first == last ? 'BillBox_$first.zip' : 'BillBox_${first}_to_$last.zip';
}
