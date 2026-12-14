import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../data/providers.dart';
import '../models/year_month.dart';
import '../screens/export_result_screen.dart';
import '../utils/bill_paths.dart';
import '../utils/export_names.dart';
import 'batch_progress.dart';

/// Writes every bill of [months] into one ZIP behind an "Exporting 3 of
/// 12…" dialog, then opens the result screen to share it.
///
/// A bill whose file is gone from storage is left out and counted; the
/// result screen warns about it.
Future<void> exportBills(BuildContext context, Set<YearMonth> months) {
  // Batches run one at a time (see BatchQueue), so a share arriving
  // mid-export opens its sheet after the export, not over its dialog.
  final queue = ProviderScope.containerOf(
    context,
    listen: false,
  ).read(batchQueueProvider);
  return queue.run(() async {
    if (!context.mounted) return;
    await _exportBills(context, months);
  });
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
  final entries = zipEntriesFor(bills);

  // A bill whose file is gone (deleted from storage outside BillBox) is
  // left out and reported. Checked up front, so any failure while writing
  // means the ZIP itself is broken.
  final present = <ZipEntry>[];
  for (final entry in entries) {
    if (await billFile(docsDir, entry.bill.filePath).exists()) {
      present.add(entry);
    }
  }
  final missing = entries.length - present.length;
  if (present.isEmpty) {
    messenger.showSnackBar(
      const SnackBar(
        content: Text("Couldn't export: the bills' files are missing"),
      ),
    );
    return;
  }

  // Only the latest export is kept: the share sheet is done with older ones.
  if (await exportDir.exists()) await exportDir.delete(recursive: true);
  await exportDir.create(recursive: true);
  final zip = File(p.join(exportDir.path, zipNameFor(sorted)));

  // Stored, not deflated: JPEGs and PDFs are already compressed, so deflate
  // would only cost time. Each bill is streamed from its file into the ZIP
  // one at a time, so memory use stays small however many bills there are.
  final encoder = ZipFileEncoder()
    ..create(zip.path, level: ZipFileEncoder.store);
  final failed = await runBatch(
    navigator,
    verb: 'Exporting',
    items: present,
    action: (entry) =>
        encoder.addFile(billFile(docsDir, entry.bill.filePath), entry.zipPath),
  );
  await encoder.close();

  if (failed > 0) {
    await zip.delete();
    messenger.showSnackBar(
      const SnackBar(content: Text("Couldn't create the ZIP")),
    );
    return;
  }
  navigator.push(
    ExportResultScreen.route(
      zip: zip,
      sizeBytes: await zip.length(),
      missing: missing,
    ),
  );
}
