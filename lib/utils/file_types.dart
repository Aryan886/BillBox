import 'package:path/path.dart' as p;

import '../models/bill.dart';

/// Image formats the compressor can read and turn into a JPEG.
const imageExtensions = ['jpg', 'jpeg', 'png', 'heic', 'heif', 'webp'];

/// Every extension BillBox accepts as a bill: the images plus PDF.
const supportedExtensions = [...imageExtensions, 'pdf'];

/// What kind of bill the file at [path] would be: an image, a PDF, or null
/// if BillBox can't store it.
///
/// Judged by the extension. Shared files can come without one (Gmail may
/// share "invoice"), so when the extension says nothing, [mimeType] decides:
/// its subtype is read like an extension ('image/heic' → 'heic',
/// 'application/pdf' → 'pdf').
BillFileType? billFileTypeFor(String path, {String? mimeType}) {
  final extension = p.extension(path).toLowerCase().replaceFirst('.', '');
  final subtype = mimeType?.split('/').last.toLowerCase();
  return _typeOf(extension) ?? (subtype == null ? null : _typeOf(subtype));
}

BillFileType? _typeOf(String extension) {
  if (imageExtensions.contains(extension)) return BillFileType.image;
  if (extension == 'pdf') return BillFileType.pdf;
  return null;
}
