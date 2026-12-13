import 'package:path/path.dart' as p;

import '../models/bill.dart';

/// Image formats the compressor can read and turn into a JPEG.
const imageExtensions = ['jpg', 'jpeg', 'png', 'heic', 'heif', 'webp'];

/// Every extension BillBox accepts as a bill: the images plus PDF.
const supportedExtensions = [...imageExtensions, 'pdf'];

/// What kind of bill the file at [path] would be, judged by its extension:
/// an image, a PDF, or null if BillBox can't store it.
BillFileType? billFileTypeFor(String path) {
  final extension = p.extension(path).toLowerCase().replaceFirst('.', '');
  if (imageExtensions.contains(extension)) return BillFileType.image;
  if (extension == 'pdf') return BillFileType.pdf;
  return null;
}
