import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/providers.dart';
import '../models/bill.dart';
import '../services/pdf_thumbnail.dart';
import '../theme/app_theme.dart';
import '../utils/bill_paths.dart';

/// A small preview of [bill] that fills its box: the photo cropped to fit,
/// or for a PDF its first page with a "PDF" badge in the corner.
/// Used by the home screen's month tiles and the month screen's grid.
class BillThumbnail extends ConsumerWidget {
  const BillThumbnail({super.key, required this.bill});

  final Bill bill;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final file = billFile(ref.watch(docsDirProvider), bill.filePath);
    return ColoredBox(
      color: AppColors.canvasSoft,
      child: switch (bill.fileType) {
        BillFileType.image => Image.file(
          file,
          fit: BoxFit.cover,
          cacheWidth: thumbnailWidth, // decode small to save memory
          errorBuilder: (_, _, _) =>
              const ThumbnailPlaceholder(Icons.broken_image_outlined),
        ),
        BillFileType.pdf => Stack(
          fit: StackFit.expand,
          children: [
            // The document icon shows while page 1 renders. A PDF that
            // can't be opened (its file is missing or damaged) gets the
            // same broken icon as such a photo.
            switch (ref.watch(pdfThumbnailProvider(file.path))) {
              AsyncData(value: final firstPage?) => Image.memory(
                firstPage,
                fit: BoxFit.cover,
                alignment: Alignment.topCenter, // keep the page's header
                errorBuilder: (_, _, _) =>
                    const ThumbnailPlaceholder(Icons.broken_image_outlined),
              ),
              AsyncError() => const ThumbnailPlaceholder(
                Icons.broken_image_outlined,
              ),
              _ => const ThumbnailPlaceholder(Icons.picture_as_pdf_outlined),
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

/// A grey icon centred in a thumbnail's box: shown while a thumbnail
/// loads, if it can't, or for an empty folder.
class ThumbnailPlaceholder extends StatelessWidget {
  const ThumbnailPlaceholder(this.icon, {super.key});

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
          style: Theme.of(context).textTheme.labelSmall
              ?.copyWith(color: AppColors.onPrimary),
        ),
      ),
    );
  }
}
