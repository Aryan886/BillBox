import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../utils/file_types.dart';

/// Opens a picker and returns the paths of the picked files: empty if the
/// user backed out.
typedef FilesPicker = Future<List<String>> Function();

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

/// Opens the system gallery for one image (multi-select comes in #8).
Future<List<String>> pickFromGallery() async {
  final picked = await ImagePicker().pickImage(source: ImageSource.gallery);
  return [?picked?.path];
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
