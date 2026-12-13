import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../models/month_summary.dart';
import '../services/bill_importer.dart';
import '../utils/file_types.dart';
import 'bill_repository.dart';

/// The app's one BillRepository.
///
/// Opening the database is async, but we don't want every screen to handle a
/// "still loading" state just to get the repository. So main() opens the
/// database before the app starts and overrides this provider with the real
/// repository. Reading it without that override is a programming error.
final billRepositoryProvider = Provider<BillRepository>((ref) {
  throw UnimplementedError('billRepositoryProvider is overridden in main()');
});

/// The app's one BillImporter. Like the repository, main() builds it (it
/// needs the documents directory, which is async to look up) and overrides this.
final billImporterProvider = Provider<BillImporter>((ref) {
  throw UnimplementedError('billImporterProvider is overridden in main()');
});

/// The current time. A provider so tests can pin "today".
final clockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

/// Opens a picker and returns the paths of the picked files: empty if the
/// user backed out. Each picker is a provider so widget tests can swap in a
/// fake (the real ones open Android screens).
typedef FilesPicker = Future<List<String>> Function();

/// Thrown by the camera picker when the user has denied camera access.
class CameraAccessDeniedException implements Exception {}

/// Opens the camera app for one photo.
final pickFromCameraProvider = Provider<FilesPicker>((ref) {
  return () async {
    try {
      final picked = await ImagePicker().pickImage(source: ImageSource.camera);
      return [?picked?.path];
    } on PlatformException catch (e) {
      // The error code image_picker uses when camera permission is refused.
      if (e.code == 'camera_access_denied') throw CameraAccessDeniedException();
      rethrow;
    }
  };
});

/// Opens the system gallery for one image (multi-select comes in #8).
final pickFromGalleryProvider = Provider<FilesPicker>((ref) {
  return () async {
    final picked = await ImagePicker().pickImage(source: ImageSource.gallery);
    return [?picked?.path];
  };
});

/// Opens the system file picker for any number of images and PDFs.
final pickFromFilesProvider = Provider<FilesPicker>((ref) {
  return () async {
    // Android copies each pick into the app cache, so every file has a path.
    final picked = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: [...imageExtensions, 'pdf'],
    );
    return [for (final file in picked) ?file.path];
  };
});

/// Month folders for the home screen. Screens call
/// `ref.invalidate(monthsProvider)` after changing bills so it reloads.
final monthsProvider = FutureProvider<List<MonthSummary>>((ref) {
  return ref.watch(billRepositoryProvider).months();
});
