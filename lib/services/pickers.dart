import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;

import '../utils/file_types.dart';

/// Opens a picker and returns the paths of the picked files: empty if the
/// user backed out.
typedef FilesPicker = Future<List<String>> Function();

/// Lets the user pick where to save [zip] and copies it there. Returns
/// false if the user backed out.
typedef ZipSaver = Future<bool> Function(File zip);

/// Thrown by [pickFromCamera] when the user has denied camera access.
class CameraAccessDeniedException implements Exception {}

/// Opens the camera app for one photo.
Future<List<String>> pickFromCamera() async {
  try {
    final picked = await ImagePicker().pickImage(source: ImageSource.camera);
    return [?picked?.path];
  } on PlatformException catch (e) {
    // The error code image_picker uses when camera permission is refused.
    if (e.code == 'camera_access_denied') throw CameraAccessDeniedException();
    rethrow;
  }
}

/// Opens the system gallery for any number of images.
Future<List<String>> pickFromGallery() async {
  final picked = await ImagePicker().pickMultiImage();
  return [for (final file in picked) file.path];
}

/// Opens the system file picker for any number of images and PDFs.
Future<List<String>> pickFromFiles() async {
  // Android copies each pick into the app cache, so every file has a path.
  final picked = await FilePicker.pickFiles(
    type: FileType.custom,
    allowedExtensions: supportedExtensions,
  );
  return [for (final file in picked) ?file.path];
}

/// Opens Android's "Save to…" screen, where the user picks a folder
/// (Downloads, Drive…) and can rename the file, then copies [zip] there.
///
/// No storage permission is needed: Android grants access to the one file
/// the user picked. If writing fails, the error is thrown. file_picker
/// deletes the half-written copy when a block fails to write, but not when
/// only the final step (closing the file) does. A full local folder reports
/// ENOSPC (see isOutOfSpace); cloud folders like Drive may report other
/// errors.
Future<bool> saveZipToDevice(File zip) async {
  final saved = await FilePicker.saveFileFromStream(
    fileName: p.basename(zip.path),
    data: _readInBlocks(zip),
    mimeType: 'application/zip',
  );
  return saved != null;
}

/// [file]'s bytes, 4 MB at a time: the most file_picker sends to Android in
/// one call. Bigger than File.openRead's 64 KB chunks, so a 100 MB ZIP takes
/// 25 calls instead of 1600, and still never sits in memory whole.
Stream<Uint8List> _readInBlocks(File file) async* {
  final opened = await file.open();
  try {
    while (true) {
      final block = await opened.read(4 * 1024 * 1024);
      if (block.isEmpty) return;
      yield block;
    }
  } finally {
    await opened.close();
  }
}
