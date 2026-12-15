import 'package:path/path.dart' as p;

import '../models/bill.dart';
import '../models/year_month.dart';
import 'label_folders.dart';

/// A bill and the path it gets inside the exported ZIP.
typedef ZipEntry = ({Bill bill, String zipPath});

/// Where each of [bills] goes in the ZIP, in the order given. [bills] must
/// be oldest first within a month, as BillRepository.billsIn returns them.
///
/// Each month gets a folder (`2026-04_Apr/`), and inside it each category
/// with bills gets one (`GST/`). Inside that, bills go in their label
/// folders (`Electricity/`, see [groupByLabel]); bills without a label sit
/// loose in the category folder. Files are named by the day they were
/// added and a counter that runs within their folder: `2026-04-12_01.jpg`.
List<ZipEntry> zipEntriesFor(List<Bill> bills) {
  // "2026-04_Apr/GST" -> that month and category's bills, oldest first.
  final byCategory = <String, List<Bill>>{};
  for (final bill in bills) {
    byCategory
        .putIfAbsent(
          '${bill.month.zipFolderName}/${bill.category.label}',
          () => [],
        )
        .add(bill);
  }
  final folderOf = <Bill, String>{};
  for (final MapEntry(key: categoryFolder, value: categoryBills)
      in byCategory.entries) {
    final groups = groupByLabel(categoryBills);
    for (final bill in groups.loose) {
      folderOf[bill] = categoryFolder;
    }
    for (final label in groups.folders) {
      for (final bill in label.bills) {
        folderOf[bill] = '$categoryFolder/${label.name}';
      }
    }
  }

  // How many files each folder has so far.
  final counts = <String, int>{};
  final entries = <ZipEntry>[];
  for (final bill in bills) {
    final folder = folderOf[bill]!;
    final count = counts[folder] = (counts[folder] ?? 0) + 1;
    entries.add((bill: bill, zipPath: '$folder/${_fileName(bill, count)}'));
  }
  return entries;
}

/// `2026-04-12_01.jpg`: the day [bill] was added and its [counter] within
/// its folder, with the bill's own extension.
String _fileName(Bill bill, int counter) {
  final added = DateTime.fromMillisecondsSinceEpoch(bill.addedAt);
  final day = added.day.toString().padLeft(2, '0');
  final number = counter.toString().padLeft(2, '0');
  return '${YearMonth.of(added).key}-${day}_$number${p.extension(bill.filePath)}';
}

/// The ZIP's own file name: `BillBox_2026-04_to_2027-03.zip` from the
/// first and last of [months] (oldest first), or `BillBox_2026-04.zip` for
/// one month.
String zipNameFor(List<YearMonth> months) {
  final first = months.first.key;
  final last = months.last.key;
  return first == last ? 'BillBox_$first.zip' : 'BillBox_${first}_to_$last.zip';
}
