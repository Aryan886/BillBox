import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/providers.dart';
import '../models/bill.dart';
import '../models/bill_category.dart';
import '../models/year_month.dart';
import '../services/pickers.dart';
import '../theme/app_theme.dart';
import 'save_bills.dart';

/// The "Add bill" button: opens the Camera / Gallery / Files sheet, asks
/// which month to save to, then saves the picked files.
///
/// [month] is the month this button's screen is in, or null on the home
/// screen; [category] is the category, on a category or label screen. The
/// Save to month sheet starts on them, and saving there needs no "View"
/// action.
class AddBillButton extends ConsumerWidget {
  const AddBillButton({super.key, this.month, this.category});

  final YearMonth? month;
  final BillCategory? category;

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

  /// Picks files with [pick], then hands them to [saveBills]. If the
  /// picker for [source] fails to open, says so.
  Future<void> _addBills(
    BuildContext context,
    FilesPicker pick,
    BillSource source,
  ) async {
    // Grabbed before the await, so we never use context after the gap.
    final messenger = ScaffoldMessenger.of(context);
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
    } catch (_) {
      final picker = switch (source) {
        BillSource.camera => 'the camera',
        BillSource.gallery => 'the gallery',
        BillSource.file || BillSource.share => 'your files',
      };
      messenger.showSnackBar(
        SnackBar(content: Text("Couldn't open $picker. Try again.")),
      );
      return;
    }
    if (!context.mounted) return;
    await saveBills(
      context,
      files: [for (final path in paths) (path: path, mimeType: null)],
      source: source,
      openMonth: month,
      openCategory: category,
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
