import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/providers.dart';
import '../models/bill.dart';
import '../models/year_month.dart';
import '../services/pickers.dart';
import '../theme/app_theme.dart';
import '../screens/month_screen.dart';
import '../utils/file_types.dart';
import 'save_to_month_sheet.dart';

/// The "Add bill" button: opens the Camera / Gallery / Files sheet, asks
/// which month to save to, then saves the picked files.
///
/// [month] is the month screen this button sits on, or null on the home
/// screen. The Save to month sheet starts on it (else on the current month),
/// and saving to it needs no "View" action.
class AddBillButton extends ConsumerWidget {
  const AddBillButton({super.key, this.month});

  final YearMonth? month;

  /// Space to leave under a screen's scrolling content so this button
  /// never covers the last item.
  static const clearance = 96.0;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return FloatingActionButton.extended(
      onPressed: () => _showAddSheet(context, ref),
      icon: const Icon(Icons.add),
      label: const Text('Add bill'),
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
      return _SheetOption(
        icon: icon,
        label: label,
        onTap: () {
          Navigator.pop(context);
          _addBills(context, pick, source);
        },
      );
    }

    showModalBottomSheet<void>(
      context: context,
      builder: (_) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.s2xl,
            0,
            AppSpacing.s2xl,
            AppSpacing.s2xl,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Add bill', style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: AppSpacing.lg),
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
      ),
    );
  }

  /// Picks files with [pick], asks which month to file them under, then
  /// saves them one by one and reports the outcome in a snackbar.
  Future<void> _addBills(
    BuildContext context,
    FilesPicker pick,
    BillSource source,
  ) async {
    // Grabbed before any await, so we never use context after the gap.
    // The container (not this widget's ref) outlives the button, so the
    // screens still refresh if it's gone by the time saving ends.
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final container = ProviderScope.containerOf(context, listen: false);
    final importer = container.read(billImporterProvider);
    final today = container.read(clockProvider)();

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
      initialMonth: month ?? YearMonth.of(today),
    );
    if (target == null || !context.mounted) return; // cancelled: save nothing

    // Which file is being saved, 1-based. The dialog rebuilds when it changes.
    final current = ValueNotifier(1);
    // Kept so we close exactly this dialog later, even if another route
    // (a share-in, say) has been pushed on top of it meanwhile.
    final dialog = DialogRoute<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _SavingDialog(current: current, total: paths.length),
    );
    navigator.push(dialog);

    // One file at a time, so only one image is ever in memory.
    var failed = 0;
    for (final (i, path) in paths.indexed) {
      current.value = i + 1;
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
    navigator.removeRoute(dialog);
    // Safe while the dialog's builder is still unsubscribing: removeListener
    // on a disposed notifier does nothing.
    current.dispose();
    container.invalidate(monthsProvider);
    container.invalidate(billsInMonthProvider(target.month));

    final saved = paths.length - failed;
    final label = target.month.label;
    final String message;
    if (failed == 0) {
      message = 'Saved to $label';
    } else if (saved == 0) {
      message = paths.length == 1
          ? "Couldn't add the bill"
          : "Couldn't add the bills";
    } else {
      message = '$saved saved to $label, $failed failed';
    }
    // "View" opens the month the bills went to, unless that month's screen
    // is the one already open.
    final canView = saved > 0 && target.month != month;
    messenger.showSnackBar(
      SnackBar(
        content: Text(message),
        action: canView
            ? SnackBarAction(
                label: 'View',
                onPressed: () =>
                    navigator.push(MonthScreen.route(target.month)),
              )
            : null,
      ),
    );
  }
}

/// Shown while a batch saves: "Saving 12 of 50…". Blocking: tapping outside
/// (barrierDismissible: false on its route) and the back button do
/// nothing. The save loop closes it when it's done.
class _SavingDialog extends StatelessWidget {
  const _SavingDialog({required this.current, required this.total});

  final ValueListenable<int> current;
  final int total;

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      child: AlertDialog(
        content: Row(
          children: [
            const CircularProgressIndicator(),
            const SizedBox(width: AppSpacing.s2xl),
            ValueListenableBuilder(
              valueListenable: current,
              builder: (context, n, _) => Text('Saving $n of $total…'),
            ),
          ],
        ),
      ),
    );
  }
}

/// A row in the add sheet: icon in a soft square, then the label.
class _SheetOption extends StatelessWidget {
  const _SheetOption({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppRadius.button),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: AppColors.canvasSoft,
                borderRadius: BorderRadius.circular(AppRadius.button),
              ),
              child: Icon(icon, color: AppColors.ink, size: 22),
            ),
            const SizedBox(width: AppSpacing.md),
            Text(label, style: Theme.of(context).textTheme.titleMedium),
          ],
        ),
      ),
    );
  }
}
