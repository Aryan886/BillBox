import 'dart:typed_data';

import 'package:pdfx/pdfx.dart';

/// Width, in pixels, that thumbnails are decoded or rendered at: about the
/// size they're shown at, far below a stored 1600px image.
const thumbnailWidth = 400;

/// Renders the first page of the PDF at a path as image bytes.
/// The app uses [renderPdfThumbnail]; tests pass a fake.
typedef PdfThumbnailRenderer = Future<Uint8List?> Function(String path);

/// Renders page 1 of the PDF at [path] as a JPEG, [thumbnailWidth] pixels
/// wide, on white (PDF pages are often transparent). Null if pdfx gives
/// no image.
Future<Uint8List?> renderPdfThumbnail(String path) async {
  final document = await PdfDocument.openFile(path);
  try {
    final page = await document.getPage(1);
    try {
      final image = await page.render(
        width: thumbnailWidth.toDouble(),
        height: thumbnailWidth * page.height / page.width,
        format: PdfPageImageFormat.jpeg,
        backgroundColor: '#FFFFFF',
        quality: 80,
      );
      return image?.bytes;
    } finally {
      await page.close();
    }
  } finally {
    await document.close();
  }
}
