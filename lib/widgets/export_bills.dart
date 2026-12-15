import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../data/providers.dart';
import '../models/bill.dart';
import '../models/year_month.dart';
import '../screens/export_result_screen.dart';
import '../utils/bill_paths.dart';
import '../utils/export_names.dart';
import '../utils/storage_errors.dart';
import 'batch_progress.dart';

/// Writes every bill of [months] into one ZIP behind an "Exporting 3 of
/// 12…" dialog, then opens the result screen to share it.
///
/// A bill whose file is gone from storage is left out and counted; the
/// result screen warns about it.
Future<void> exportBills(BuildContext context, Set<YearMonth> months) {
  return runQueued(context, () => _exportBills(context, months));
}

Future<void> _exportBills(BuildContext context, Set<YearMonth> months) async {
  // Grabbed before any await, so we never use context after the gap.
  final navigator = Navigator.of(context);
  final messenger = ScaffoldMessenger.of(context);
  final container = ProviderScope.containerOf(context, listen: false);
  final repository = container.read(billRepositoryProvider);
  final docsDir = container.read(docsDirProvider);
  final exportDir = container.read(exportDirProvider);

  // Oldest month first, so the ZIP lists them in order.
  final sorted = months.toList()..sort((a, b) => a.key.compareTo(b.key));
  final bills = [
    for (final month in sorted) ...await repository.billsIn(month),
  ];

  // A bill whose file is gone (deleted from storage outside BillBox) is
  // left out and reported. Checked before numbering, so the counters have
  // no gaps, and before writing, so any failure while writing means the
  // ZIP itself is broken.
  final present = <Bill>[];
  for (final bill in bills) {
    if (await billFile(docsDir, bill.filePath).exists()) present.add(bill);
  }
  final missingCount = bills.length - present.length;
  if (present.isEmpty) {
    messenger.showSnackBar(
      const SnackBar(
        content: Text("Couldn't export: the bills' files are missing"),
      ),
    );
    return;
  }

  final zip = File(p.join(exportDir.path, zipNameFor(sorted)));
  final int sizeBytes;
  try {
    sizeBytes = await _writeZip(navigator, zip, docsDir, present);
  } catch (e) {
    // Shown before cleaning up, so the user hears about it even if the
    // cleanup fails too.
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          isOutOfSpace(e)
              ? 'Not enough storage to create the ZIP'
              : "Couldn't create the ZIP",
        ),
      ),
    );
    // A half-written ZIP is useless and, on a full phone, in the way. It may
    // not exist, if the failure came before it was created.
    if (await zip.exists()) await zip.delete();
    return;
  }
  navigator.push(
    ExportResultScreen.route(
      zip: zip,
      sizeBytes: sizeBytes,
      missingCount: missingCount,
    ),
  );
}

/// Writes [bills] into [zip] behind an "Exporting 3 of 12…" dialog and
/// returns its size. Throws the first error, from any step: on a full
/// phone even creating the folder can fail.
Future<int> _writeZip(
  NavigatorState navigator,
  File zip,
  Directory docsDir,
  List<Bill> bills,
) async {
  // Only the latest export is kept: the share sheet is done with older ones.
  final exportDir = zip.parent;
  if (await exportDir.exists()) await exportDir.delete(recursive: true);
  await exportDir.create(recursive: true);

  // Stored, not deflated: JPEGs and PDFs are already compressed, so deflate
  // would only cost time. Each bill is streamed from its file into the ZIP
  // one at a time, so memory use stays small however many bills there are.
  final encoder = ZipFileEncoder()
    ..create(zip.path, level: ZipFileEncoder.store);
  // One failed bill breaks the whole ZIP, so stop there: on a full phone
  // every later bill would fail too.
  final errors = await runBatch(
    navigator,
    verb: 'Exporting',
    items: zipEntriesFor(bills),
    stopOnError: true,
    action: (entry) =>
        encoder.addFile(billFile(docsDir, entry.bill.filePath), entry.zipPath),
  );
  // Closing writes the ZIP's last bytes, so it can fail too. Caught so a
  // bill's error, which came first, is the one reported.
  try {
    await encoder.close();
  } catch (e) {
    errors.add(e);
  }
  if (errors.firstOrNull case final error?) throw error;
  return zip.length();
}
