import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/providers.dart';
import '../models/bill.dart';
import '../models/year_month.dart';
import '../screens/month_screen.dart';
import '../utils/file_types.dart';
import 'batch_progress.dart';
import 'save_to_month_sheet.dart';

/// A file about to become a bill. [mimeType] is only known for shared
/// files, whose names may have no extension.
typedef IncomingFile = ({String path, String? mimeType});

/// Asks which month to file [files] under, then saves them one by one and
/// reports the outcome in a snackbar. Used by the "+" button and share-in.
///
/// [openMonth] is the month screen the user is on, if any. The Save to month
/// sheet starts on it (else on the current month), and saving to it needs no
/// "View" action.
Future<void> saveBills(
  BuildContext context, {
  required List<IncomingFile> files,
  required BillSource source,
  YearMonth? openMonth,
}) {
  // Batches run one at a time: see BatchQueue.
  final queue = ProviderScope.containerOf(
    context,
    listen: false,
  ).read(batchQueueProvider);
  return queue.run(() async {
    // The caller may have closed while earlier flows ran.
    if (!context.mounted) return;
    await _saveBills(
      context,
      files: files,
      source: source,
      openMonth: openMonth,
    );
  });
}

Future<void> _saveBills(
  BuildContext context, {
  required List<IncomingFile> files,
  required BillSource source,
  required YearMonth? openMonth,
}) async {
  if (files.isEmpty) return;

  // Grabbed before any await, so we never use context after the gap.
  // The container (not a widget's ref) outlives the caller, so the screens
  // still refresh if it's gone by the time saving ends.
  final messenger = ScaffoldMessenger.of(context);
  final navigator = Navigator.of(context);
  final container = ProviderScope.containerOf(context, listen: false);
  final importer = container.read(billImporterProvider);
  final today = container.read(clockProvider)();

  // Don't ask for a month when nothing can be saved. In a mixed batch the
  // unsupported files fail in the importer and count as failed.
  final supported = files.any(
    (file) => billFileTypeFor(file.path, mimeType: file.mimeType) != null,
  );
  if (!supported) {
    messenger.showSnackBar(
      const SnackBar(content: Text('Only images and PDFs can be added')),
    );
    return;
  }

  final target = await showSaveToMonthSheet(
    context,
    initialMonth: openMonth ?? YearMonth.of(today),
  );
  if (target == null || !context.mounted) return; // cancelled: save nothing

  // One file at a time, so only one image is ever in memory.
  final failed = await runBatch(
    navigator,
    verb: 'Saving',
    items: files,
    action: (file) => importer.importFile(
      file.path,
      source: source,
      month: target.month,
      note: target.note,
      mimeType: file.mimeType,
    ),
  );
  container.invalidate(monthsProvider);
  container.invalidate(billsInMonthProvider(target.month));

  final saved = files.length - failed;
  final label = target.month.label;
  final message = batchMessage(
    done: saved,
    failed: failed,
    allDone: 'Saved to $label',
    noneDone: files.length == 1
        ? "Couldn't add the bill"
        : "Couldn't add the bills",
    someDone: 'saved to $label',
  );
  // "View" opens the month the bills went to, unless that month's screen
  // is the one already open.
  final canView = saved > 0 && target.month != openMonth;
  messenger.showSnackBar(
    SnackBar(
      content: Text(message),
      action: canView
          ? SnackBarAction(
              label: 'View',
              onPressed: () => navigator.push(MonthScreen.route(target.month)),
            )
          : null,
    ),
  );
}
