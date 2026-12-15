import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/providers.dart';
import '../models/bill.dart';
import '../models/bill_category.dart';
import '../models/year_month.dart';
import '../screens/month_screen.dart';
import '../utils/file_types.dart';
import '../utils/storage_errors.dart';
import 'batch_progress.dart';
import 'save_to_month_sheet.dart';

/// A file about to become a bill. [mimeType] is only known for shared
/// files, whose names may have no extension.
typedef IncomingFile = ({String path, String? mimeType});

/// Asks which month to file [files] under, then saves them one by one and
/// reports the outcome in a snackbar. Used by the "+" button and share-in.
///
/// [openMonth] is the month the user is in, if any, and [openCategory] the
/// category (on a category or label screen). The Save to month sheet starts
/// on them (else on the current month, with no category), and saving to
/// where the user already is needs no "View" action.
Future<void> saveBills(
  BuildContext context, {
  required List<IncomingFile> files,
  required BillSource source,
  YearMonth? openMonth,
  BillCategory? openCategory,
}) {
  return runQueued(
    context,
    () => _saveBills(
      context,
      files: files,
      source: source,
      openMonth: openMonth,
      openCategory: openCategory,
    ),
  );
}

Future<void> _saveBills(
  BuildContext context, {
  required List<IncomingFile> files,
  required BillSource source,
  required YearMonth? openMonth,
  required BillCategory? openCategory,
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
    initialCategory: openCategory,
  );
  if (target == null || !context.mounted) return; // cancelled: save nothing

  // One file at a time, so only one image is ever in memory.
  final errors = await runBatch(
    navigator,
    verb: 'Saving',
    items: files,
    action: (file) => importer.importFile(
      file.path,
      source: source,
      month: target.month,
      category: target.category,
      note: target.note,
      mimeType: file.mimeType,
    ),
  );
  container.invalidate(monthsProvider);
  container.invalidate(billsInMonthProvider(target.month));

  final failed = errors.length;
  final saved = files.length - failed;
  final label = target.month.label;
  final billsNoun = files.length == 1 ? 'the bill' : 'the bills';
  // A full phone is something the user can fix, so say so.
  final outOfSpace = errors.any(isOutOfSpace);
  final message = [
    batchMessage(
      done: saved,
      failed: failed,
      allDone: 'Saved to $label',
      noneDone: outOfSpace
          ? 'Not enough storage to add $billsNoun'
          : "Couldn't add $billsNoun",
      someDone: 'saved to $label',
    ),
    if (outOfSpace && saved > 0) 'Phone storage is full',
  ].join('. ');
  // "View" opens the month the bills went to, unless the user is already
  // there: on that month, or in that category of it.
  final alreadyThere =
      target.month == openMonth &&
      (openCategory == null || target.category == openCategory);
  final canView = saved > 0 && !alreadyThere;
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
