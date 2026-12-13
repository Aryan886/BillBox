import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:pdfx/pdfx.dart';

import '../data/providers.dart';
import '../models/bill.dart';
import '../models/year_month.dart';
import '../theme/app_theme.dart';

/// Full-screen view of one month's bills. Swipe sideways to go through
/// them in the month screen's order; photos pinch-zoom, PDFs scroll their
/// pages up and down.
class BillViewerScreen extends ConsumerStatefulWidget {
  const BillViewerScreen({
    super.key,
    required this.month,
    required this.initialIndex,
  });

  final YearMonth month;

  /// Position in the month's bill list of the bill to open on.
  final int initialIndex;

  /// The route that opens the viewer on bill [initialIndex] of [month].
  static Route<void> route(YearMonth month, int initialIndex) =>
      MaterialPageRoute(
        builder: (_) =>
            BillViewerScreen(month: month, initialIndex: initialIndex),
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

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // The month screen already loaded this list, so it's normally ready.
    final bills = ref.watch(billsInMonthProvider(widget.month)).value ?? [];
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
          final path = p.join(ref.watch(docsDirProvider).path, bill.filePath);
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
            errorBuilder: (_, _, _) => const Icon(
              Icons.broken_image_outlined,
              color: AppColors.mute,
              size: 48,
            ),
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
        errorBuilder: (_, _) =>
            const Center(child: Text("Couldn't open this PDF")),
      ),
    );
  }
}
