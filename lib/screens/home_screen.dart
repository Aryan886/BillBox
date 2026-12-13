import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/providers.dart';
import '../models/bill.dart';
import '../models/month_summary.dart';
import '../models/year_month.dart';
import '../services/pickers.dart';
import '../theme/app_theme.dart';
import '../utils/file_types.dart';
import '../widgets/app_card.dart';
import '../widgets/save_to_month_sheet.dart';

/// Home screen: one card per month with its bill count.
/// The FY-grouped grid of month folders replaces this list in #9.
class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  /// Space under the last card so the Add bill button never covers it.
  static const _fabClearance = 96.0;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final months = ref.watch(monthsProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('BillBox')),
      body: months.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) =>
            Center(child: Text('Could not load bills: $error')),
        data: (months) => months.isEmpty
            ? const _EmptyState()
            : ListView.separated(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.lg,
                  AppSpacing.xs,
                  AppSpacing.lg,
                  _fabClearance,
                ),
                itemCount: months.length,
                separatorBuilder: (_, _) =>
                    const SizedBox(height: AppSpacing.md),
                itemBuilder: (_, i) => _MonthCard(summary: months[i]),
              ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showAddSheet(context, ref),
        icon: const Icon(Icons.add),
        label: const Text('Add bill'),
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
      return _SheetOption(
        icon: icon,
        label: label,
        onTap: () {
          Navigator.pop(context);
          _addBills(context, ref, pick, source);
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

    if (!context.mounted) return;
    final navigator = Navigator.of(context);
    // Which file is being saved, 1-based. The dialog rebuilds when it changes.
    final current = ValueNotifier(1);
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _SavingDialog(current: current, total: paths.length),
    );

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
    navigator.pop(); // closes the progress dialog
    current.dispose();
    // The bills are saved either way; only refresh a screen that still exists.
    if (context.mounted) ref.invalidate(monthsProvider);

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
    // TODO(#10): add a "View" action that opens the month screen.
    messenger.showSnackBar(SnackBar(content: Text(message)));
  }
}

/// Shown while a batch saves: "Saving 12 of 50…". Blocking: tapping outside
/// (barrierDismissible: false in [showDialog]) and the back button do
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

/// One month: "Dec 2026" in the display face, the bill count as a badge.
class _MonthCard extends StatelessWidget {
  const _MonthCard({required this.summary});

  final MonthSummary summary;

  @override
  Widget build(BuildContext context) {
    final count = summary.billCount;
    return AppCard(
      child: Row(
        children: [
          Expanded(
            child: Text(
              summary.month.label,
              style: Theme.of(context).textTheme.titleLarge,
            ),
          ),
          _Badge(count == 1 ? '1 bill' : '$count bills'),
        ],
      ),
    );
  }
}

/// Small grey pill for metadata such as a bill count.
class _Badge extends StatelessWidget {
  const _Badge(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: AppColors.canvasSoft,
        borderRadius: BorderRadius.all(Radius.circular(AppRadius.full)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.xs,
          vertical: AppSpacing.xxs,
        ),
        child: Text(text, style: Theme.of(context).textTheme.bodySmall),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState();

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.s2xl),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(AppSpacing.s5xl),
          decoration: BoxDecoration(
            color: AppColors.canvasSoft,
            border: Border.all(color: AppColors.hairline),
            borderRadius: BorderRadius.circular(AppRadius.card),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.receipt_long_outlined,
                size: 40,
                color: AppColors.mute,
              ),
              const SizedBox(height: AppSpacing.lg),
              Text('No bills yet', style: textTheme.titleLarge),
              const SizedBox(height: AppSpacing.xs),
              Text(
                'Tap Add bill to start.',
                textAlign: TextAlign.center,
                style: textTheme.bodyLarge?.copyWith(color: AppColors.body),
              ),
            ],
          ),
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
