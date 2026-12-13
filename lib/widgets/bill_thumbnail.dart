import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../data/providers.dart';
import '../models/bill.dart';
import '../theme/app_theme.dart';

/// A small preview of [bill] that fills its box: the photo cropped to fit,
/// or for a PDF its first page with a "PDF" badge in the corner.
/// Used by the home screen's month tiles and the month screen's grid.
class BillThumbnail extends ConsumerWidget {
  const BillThumbnail({super.key, required this.bill});

  final Bill bill;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final file = File(p.join(ref.watch(docsDirProvider).path, bill.filePath));
    return ColoredBox(
      color: AppColors.canvasSoft,
      child: switch (bill.fileType) {
        BillFileType.image => Image.file(
          file,
          fit: BoxFit.cover,
          // Decode at about tile size, not the stored 1600px, to save memory.
          cacheWidth: 400,
          errorBuilder: (_, _, _) => const _Placeholder(
            Icons.broken_image_outlined,
          ),
        ),
        BillFileType.pdf => Stack(
          fit: StackFit.expand,
          children: [
            // The document icon shows while page 1 renders, or if it can't.
            switch (ref.watch(pdfThumbnailProvider(file.path)).value) {
              final firstPage? => Image.memory(
                firstPage,
                fit: BoxFit.cover,
                alignment: Alignment.topCenter, // keep the page's header
                errorBuilder: (_, _, _) => const _Placeholder(
                  Icons.picture_as_pdf_outlined,
                ),
              ),
              null => const _Placeholder(Icons.picture_as_pdf_outlined),
            },
            const Positioned(
              top: AppSpacing.xs,
              right: AppSpacing.xs,
              child: _PdfBadge(),
            ),
          ],
        ),
      },
    );
  }
}

/// A grey icon centred in the thumbnail's box.
class _Placeholder extends StatelessWidget {
  const _Placeholder(this.icon);

  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Center(child: Icon(icon, color: AppColors.mute));
  }
}

/// Small dark pill marking a thumbnail as a PDF.
class _PdfBadge extends StatelessWidget {
  const _PdfBadge();

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: AppColors.ink,
        borderRadius: BorderRadius.all(Radius.circular(AppRadius.full)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.xs,
          vertical: AppSpacing.xxs,
        ),
        child: Text(
          'PDF',
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
            color: AppColors.onPrimary,
          ),
        ),
      ),
    );
  }
}
