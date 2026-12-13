import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_image_compress/flutter_image_compress.dart';

/// Longest side, in pixels, of a stored bill image.
const maxLongEdge = 1600;

/// The size an image of [width] x [height] is stored at: scaled down so its
/// long edge is at most [maxLongEdge], same shape, never scaled up.
///
/// Sides are rounded down (but kept at least 1px): the plugin derives its
/// scale from the short side, so rounding it up would push the long edge
/// a few pixels past [maxLongEdge].
({int width, int height}) resizeTarget(int width, int height) {
  final scale = min(1.0, maxLongEdge / max(width, height));
  int scaled(int side) => max(1, (side * scale).floor());
  return (width: scaled(width), height: scaled(height));
}

/// Re-encodes the image at [sourcePath] (JPEG, PNG, HEIC...) as a JPEG,
/// quality 75, long edge at most [maxLongEdge]. EXIF (including GPS) is dropped
/// and the photo is rotated upright.
Future<Uint8List> compressImageToJpeg(String sourcePath) async {
  final (:width, :height) = await _imageSize(sourcePath);
  final target = resizeTarget(width, height);

  // The plugin shrinks by min(width / minWidth, height / minHeight) and never
  // enlarges. Passing the target's short side for both makes that ratio
  // at least long edge / 1600, for portrait and landscape alike. (Passing 1600
  // for both would leave a 4000x3000 photo at 2133x1600.)
  final shortSide = min(target.width, target.height);
  final bytes = await FlutterImageCompress.compressWithFile(
    sourcePath,
    minWidth: shortSide,
    minHeight: shortSide,
    quality: 75,
    format: CompressFormat.jpeg,
  );
  if (bytes == null) {
    throw Exception('Could not compress $sourcePath');
  }
  return bytes;
}

/// Reads only the image header to get its pixel size, without decoding it.
Future<({int width, int height})> _imageSize(String path) async {
  final buffer = await ui.ImmutableBuffer.fromFilePath(path);
  try {
    final descriptor = await ui.ImageDescriptor.encoded(buffer);
    final size = (width: descriptor.width, height: descriptor.height);
    descriptor.dispose();
    return size;
  } finally {
    buffer.dispose();
  }
}
