import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pdfx/pdfx.dart';

import '../data/providers.dart';
import '../models/bill.dart';
import '../models/bill_category.dart';
import '../models/year_month.dart';
import '../theme/app_theme.dart';
import '../utils/bill_paths.dart';
import '../utils/label_folders.dart';
import '../widgets/bill_dialogs.dart';
import '../widgets/empty_state.dart';
import '../widgets/move_sheet.dart';
import 'category_screen.dart';

/// Full-screen view of the bills of one [folder] (the one it was opened
/// from). Swipe sideways to go through them in the grid's order; photos
/// pinch-zoom, PDFs scroll their pages up and down. The bar at the bottom
/// moves, renames (edits the note of) or deletes the bill on screen.
class BillViewerScreen extends ConsumerStatefulWidget {
  const BillViewerScreen({
    super.key,
    required this.folder,
    required this.initialIndex,
  });

  final BillFolder folder;

  /// Position in the folder's bill list of the bill to open on.
  final int initialIndex;

  /// The route that opens the viewer on bill [initialIndex] of [folder].
  static Route<void> route(BillFolder folder, int initialIndex) =>
      MaterialPageRoute(
        builder: (_) =>
            BillViewerScreen(folder: folder, initialIndex: initialIndex),
      );

  @override
  ConsumerState<BillViewerScreen> createState() => _BillViewerScreenState();
}

class _BillViewerScreenState extends ConsumerState<BillViewerScreen> {
  late final _pages = PageController(initialPage: widget.initialIndex);
  late int _index = widget.initialIndex;

  /// True while the photo on screen is zoomed in. Swiping to another bill
  /// is turned off then, so a one-finger drag pans the photo instead.
  bool _zoomed = false;

  /// True while an action runs, so its buttons can't be pressed twice.
  bool _busy = false;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  Future<void> _move(Bill bill) async {
    final target = await showMoveSheet(
      context,
      currentMonth: bill.month,
      currentCategory: bill.category,
    );
    if (target == null) return;
    await _run(
      () => ref
          .read(billStorageProvider)
          .move(bill, target.month, target.category),
      done: 'Moved to ${placeLabel(target.month, target.category)}',
      failed: "Couldn't move the bill",
      otherMonth: target.month,
    );
  }

  Future<void> _editNote(Bill bill) async {
    final edited = await showEditNoteDialog(context, note: bill.note);
    if (edited == null) return;
    await _run(
      () => ref.read(billRepositoryProvider).updateNote(bill.id, edited.note),
      done: 'Note saved',
      failed: "Couldn't save the note",
    );
  }

  Future<void> _delete(Bill bill) async {
    if (!await confirmDeleteBills(context)) return;
    await _run(
      () => ref.read(billStorageProvider).delete(bill),
      done: 'Bill deleted',
      failed: "Couldn't delete the bill",
    );
  }

  /// Runs [action] on the bill on screen, then reloads the bill lists and
  /// reports [done] or [failed] in a snackbar. [otherMonth] is a second
  /// month the action changed (where a bill was moved to).
  ///
  /// A bill that left the folder (moved, deleted, or renamed into another
  /// label) drops out of the pager and the next one shows. If none are
  /// left, the viewer closes back to the category screen, or to Home if the
  /// whole month is empty (see [CategoryScreen.leaveIfEmptied]).
  Future<void> _run(
    Future<void> Function() action, {
    required String done,
    required String failed,
    YearMonth? otherMonth,
  }) async {
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    setState(() => _busy = true);
    var ok = true;
    try {
      await action();
    } catch (_) {
      ok = false;
    }
    ref.invalidate(monthsProvider);
    if (otherMonth != null) ref.invalidate(billsInMonthProvider(otherMonth));
    try {
      final monthBills = await ref.refresh(
        billsInMonthProvider(widget.folder.month).future,
      );
      final remaining = widget.folder.billsIn(monthBills);
      CategoryScreen.leaveIfEmptied(
        navigator,
        monthEmpty: monthBills.isEmpty,
        folderEmpty: remaining.isEmpty,
      );
      if (remaining.isNotEmpty && _index >= remaining.length) {
        // Deleting or moving the last bill leaves the pager past the end.
        _pages.jumpToPage(remaining.length - 1);
        _index = remaining.length - 1;
      }
    } catch (_) {
      // The list didn't reload; the viewer keeps the bills it had.
    } finally {
      // Always re-enable the buttons, even if the reload failed.
      if (mounted) {
        setState(() {
          _zoomed = false;
          _busy = false;
        });
      }
    }
    messenger.showSnackBar(SnackBar(content: Text(ok ? done : failed)));
  }

  @override
  Widget build(BuildContext context) {
    // The grid already loaded this list, so it's normally ready.
    final bills = widget.folder.billsIn(
      ref.watch(billsInMonthProvider(widget.folder.month)).value ?? const [],
    );
    final current = bills.isEmpty
        ? null
        : bills[_index.clamp(0, bills.length - 1)];

    return Scaffold(
      appBar: AppBar(title: Text(current?.label ?? '')),
      body: PageView.builder(
        controller: _pages,
        physics: _zoomed ? const NeverScrollableScrollPhysics() : null,
        itemCount: bills.length,
        onPageChanged: (i) => setState(() {
          _index = i;
          _zoomed = false;
        }),
        itemBuilder: (_, i) {
          final bill = bills[i];
          final path = billFile(ref.watch(docsDirProvider), bill.filePath).path;
          return switch (bill.fileType) {
            BillFileType.image => _ZoomableImage(
              // Keyed by bill so a page never reuses another bill's zoom.
              key: ValueKey(bill.id),
              path: path,
              onZoomChanged: (zoomed) => setState(() => _zoomed = zoomed),
            ),
            BillFileType.pdf => _PdfPages(key: ValueKey(bill.id), path: path),
          };
        },
      ),
      bottomNavigationBar: current == null
          ? null
          : _ActionBar(
              onMove: _busy ? null : () => _move(current),
              onEditNote: _busy ? null : () => _editNote(current),
              onDelete: _busy ? null : () => _delete(current),
            ),
    );
  }
}

/// The viewer's bottom bar: Move, Edit note and Delete, each an icon over
/// its label. Null callbacks show the buttons disabled.
class _ActionBar extends StatelessWidget {
  const _ActionBar({
    required this.onMove,
    required this.onEditNote,
    required this.onDelete,
  });

  final VoidCallback? onMove;
  final VoidCallback? onEditNote;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
        child: Row(
          children: [
            _ActionButton(
              icon: Icons.drive_file_move_outline,
              label: 'Move',
              onPressed: onMove,
            ),
            _ActionButton(
              icon: Icons.edit_note,
              label: 'Edit note',
              onPressed: onEditNote,
            ),
            _ActionButton(
              icon: Icons.delete_outline,
              label: 'Delete',
              onPressed: onDelete,
            ),
          ],
        ),
      ),
    );
  }
}

class _ActionButton extends StatelessWidget {
  const _ActionButton({
    required this.icon,
    required this.label,
    required this.onPressed,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: TextButton(
        onPressed: onPressed,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon),
            const SizedBox(height: AppSpacing.xxs),
            Text(label),
          ],
        ),
      ),
    );
  }
}

/// A photo that pinch-zooms up to 5×. Tells the viewer when it goes in or
/// out of zoom.
class _ZoomableImage extends StatefulWidget {
  const _ZoomableImage({
    super.key,
    required this.path,
    required this.onZoomChanged,
  });

  final String path;
  final ValueChanged<bool> onZoomChanged;

  @override
  State<_ZoomableImage> createState() => _ZoomableImageState();
}

class _ZoomableImageState extends State<_ZoomableImage> {
  final _transform = TransformationController();

  @override
  void dispose() {
    _transform.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: AppColors.canvasSoft,
      child: InteractiveViewer(
        transformationController: _transform,
        maxScale: 5,
        onInteractionEnd: (_) =>
            widget.onZoomChanged(_transform.value.getMaxScaleOnAxis() > 1.01),
        child: Center(
          child: Image.file(
            File(widget.path),
            errorBuilder: (_, _, _) => _unreadableBill,
          ),
        ),
      ),
    );
  }
}

/// A PDF's pages, one screen each, scrolled up and down. Vertical so a
/// sideways swipe still moves to the next bill.
class _PdfPages extends StatefulWidget {
  const _PdfPages({super.key, required this.path});

  final String path;

  @override
  State<_PdfPages> createState() => _PdfPagesState();
}

class _PdfPagesState extends State<_PdfPages> {
  late final _document = PdfDocument.openFile(widget.path);
  late final _controller = PdfController(document: _document);

  @override
  void dispose() {
    _controller.dispose();
    // pdfx doesn't close the document itself; a file that failed to open
    // has nothing to close.
    _document.then((document) => document.close(), onError: (_) {});
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return PdfView(
      controller: _controller,
      scrollDirection: Axis.vertical,
      backgroundDecoration: const BoxDecoration(color: AppColors.canvasSoft),
      builders: PdfViewBuilders<DefaultBuilderOptions>(
        options: const DefaultBuilderOptions(),
        errorBuilder: (_, _) => _unreadableBill,
      ),
    );
  }
}

/// Shown in place of a bill whose file can't be opened: usually because it
/// was deleted from the phone's storage outside BillBox. The action bar
/// stays, so the user can still delete the bill.
const _unreadableBill = EmptyState(
  icon: Icons.broken_image_outlined,
  title: "Can't show this bill",
  message: 'Its file is missing or damaged. You can still delete it.',
);
