import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../models/month_summary.dart';
import '../services/bill_importer.dart';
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

/// Opens the system gallery and returns the picked image's path, or null if
/// the user backed out. A provider so widget tests can swap in a fake.
final pickGalleryImageProvider = Provider<Future<String?> Function()>((ref) {
  return () async {
    final picked = await ImagePicker().pickImage(source: ImageSource.gallery);
    return picked?.path;
  };
});

/// Month folders for the home screen. Screens call
/// `ref.invalidate(monthsProvider)` after changing bills so it reloads.
final monthsProvider = FutureProvider<List<MonthSummary>>((ref) {
  return ref.watch(billRepositoryProvider).months();
});
