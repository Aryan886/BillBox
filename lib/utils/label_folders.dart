import '../models/bill.dart';
import '../models/bill_category.dart';
import '../models/year_month.dart';

/// Bills that share a label (their note), shown as one folder.
class LabelFolder {
  LabelFolder(this.name);

  /// The folder's name: the earliest bill's note, cleaned to be safe as a
  /// file system folder name.
  final String name;

  /// The folder's bills, oldest first.
  final List<Bill> bills = [];
}

/// The bills of one category split into label folders, plus the [loose]
/// bills that have no label.
typedef LabelGroups = ({List<LabelFolder> folders, List<Bill> loose});

/// Splits [bills] (one category's, oldest first) by label.
///
/// Notes that differ only in case or spacing ("electricity ",
/// "Electricity") share a folder, spelled like the earliest bill's note.
/// Bills whose note makes no folder name go in [LabelGroups.loose].
/// Folders are sorted by name. The category screen, the label screen and
/// the ZIP export all use this, so the app and the ZIP always agree.
LabelGroups groupByLabel(Iterable<Bill> bills) {
  // "electricity" -> the folder named "Electricity"
  final folders = <String, LabelFolder>{};
  final loose = <Bill>[];
  for (final bill in bills) {
    final name = _folderName(bill.note);
    if (name == null) {
      loose.add(bill);
    } else {
      folders
          .putIfAbsent(name.toLowerCase(), () => LabelFolder(name))
          .bills
          .add(bill);
    }
  }
  final sorted = folders.keys.toList()..sort();
  return (folders: [for (final key in sorted) folders[key]!], loose: loose);
}

/// [monthBills] of [category], split by label (see [groupByLabel]).
LabelGroups labelGroupsOf(List<Bill> monthBills, BillCategory category) =>
    groupByLabel(monthBills.where((bill) => bill.category == category));

/// Longest label folder name; longer notes are cut.
const _maxFolderLength = 50;

final _illegalChars = RegExp(r'[/\\:*?"<>|\x00-\x1f]');
final _spaces = RegExp(r'\s+');
final _edgeDotsAndSpaces = RegExp(r'^[ .]+|[ .]+$');

/// [note] as a folder name, or null if it makes none (no note, or only
/// spaces and dots). Characters that file systems refuse become `_`, and
/// runs of spaces become one. Leading and trailing dots go too, so a note
/// like ".." can't point a ZIP folder outside its category when unpacked.
String? _folderName(String? note) {
  if (note == null) return null;
  var name = note.replaceAll(_illegalChars, '_').replaceAll(_spaces, ' ');
  if (name.length > _maxFolderLength) {
    name = name.substring(0, _maxFolderLength);
  }
  name = name.replaceAll(_edgeDotsAndSpaces, '');
  return name.isEmpty ? null : name;
}

/// A place in the folder hierarchy that lists bills: one label folder of a
/// category, or (with no [label]) that category's loose bills.
class BillFolder {
  const BillFolder(this.month, this.category, {this.label});

  final YearMonth month;
  final BillCategory category;

  /// The label folder's name, or null for the category's loose bills.
  final String? label;

  /// This folder's bills out of all [monthBills] (oldest first).
  List<Bill> billsIn(List<Bill> monthBills) =>
      billsFrom(labelGroupsOf(monthBills, category));

  /// This folder's bills out of [groups], its category's label groups.
  List<Bill> billsFrom(LabelGroups groups) =>
      label == null ? groups.loose : labelFolderFrom(groups)?.bills ?? const [];

  /// This label folder as it is now in [groups], or null for loose bills or
  /// a label with no bills left. Labels match ignoring case, so the folder
  /// is still found after a note edit changes its spelling.
  LabelFolder? labelFolderFrom(LabelGroups groups) {
    final label = this.label?.toLowerCase();
    if (label == null) return null;
    for (final folder in groups.folders) {
      if (folder.name.toLowerCase() == label) return folder;
    }
    return null;
  }
}
