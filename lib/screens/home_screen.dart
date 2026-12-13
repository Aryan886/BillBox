import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/providers.dart';
import '../models/bill.dart';
import '../models/year_month.dart';
import '../services/pickers.dart';
import '../utils/file_types.dart';
import '../widgets/save_to_month_sheet.dart';

/// Home screen: a simple list of months with their bill counts.
/// The FY-grouped grid of month folders replaces this list in #9.
class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final months = ref.watch(monthsProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('BillBox')),
      body: months.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) =>
            Center(child: Text('Could not load bills: $error')),
        data: (months) {
          if (months.isEmpty) {
            return const Center(child: Text('No bills yet'));
          }
          return ListView(
            children: [
              for (final summary in months)
                ListTile(
                  title: Text(summary.month.label),
                  subtitle: Text(
                    summary.billCount == 1
                        ? '1 bill'
                        : '${summary.billCount} bills',
                  ),
                ),
            ],
          );
        },
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => _showAddSheet(context, ref),
        tooltip: 'Add bill',
        child: const Icon(Icons.add),
      ),
    );
  }

  /// The "+" sheet: where new bills come from.
  void _showAddSheet(BuildContext context, WidgetRef ref) {
    Widget option(
      IconData icon,
      String label,
      FilesPicker pick,
      BillSource source,
    ) {
      return ListTile(
        leading: Icon(icon),
        title: Text(label),
        onTap: () {
          Navigator.pop(context);
          _addBills(context, ref, pick, source);
        },
      );
    }

    showModalBottomSheet<void>(
      context: context,
      builder: (_) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            option(
              Icons.photo_camera_outlined,
              'Camera',
              ref.read(pickFromCameraProvider),
              BillSource.camera,
            ),
            option(
              Icons.photo_library_outlined,
              'Gallery',
              ref.read(pickFromGalleryProvider),
              BillSource.gallery,
            ),
            option(
              Icons.folder_open_outlined,
              'Files',
              ref.read(pickFromFilesProvider),
              BillSource.file,
            ),
          ],
        ),
      ),
    );
  }

  /// Picks files with [pick], asks which month to file them under, then
  /// saves them one by one and reports the outcome in a snackbar.
  Future<void> _addBills(
    BuildContext context,
    WidgetRef ref,
    FilesPicker pick,
    BillSource source,
  ) async {
    // Grabbed before any await, so we never use context after the gap.
    final messenger = ScaffoldMessenger.of(context);
    final importer = ref.read(billImporterProvider);
    final today = ref.read(clockProvider)();

    final List<String> paths;
    try {
      paths = await pick();
    } on CameraAccessDeniedException {
      messenger.showSnackBar(
        const SnackBar(
          content: Text(
            'Camera access is off. Allow it in Settings to take photos.',
          ),
        ),
      );
      return;
    }
    if (paths.isEmpty || !context.mounted) return; // user backed out

    // Don't ask for a month when nothing can be saved. In a mixed pick the
    // unsupported files fail in the importer and count as failed.
    if (paths.every((path) => billFileTypeFor(path) == null)) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Only images and PDFs can be added')),
      );
      return;
    }

    final target = await showSaveToMonthSheet(
      context,
      initialMonth: YearMonth.of(today),
    );
    if (target == null) return; // cancelled: save nothing

    var failed = 0;
    for (final path in paths) {
      try {
        await importer.importFile(
          path,
          source: source,
          month: target.month,
          note: target.note,
        );
      } catch (_) {
        failed++;
      }
    }
    ref.invalidate(monthsProvider);

    final saved = paths.length - failed;
    final month = target.month.label;
    final String message;
    if (failed == 0) {
      message = 'Saved to $month';
    } else if (saved == 0) {
      message = paths.length == 1
          ? "Couldn't add the bill"
          : "Couldn't add the bills";
    } else {
      message = '$saved saved to $month, $failed failed';
    }
    messenger.showSnackBar(SnackBar(content: Text(message)));
  }
}
