import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/month_summary.dart';
import '../services/bill_importer.dart';
import '../services/pickers.dart';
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

/// The app documents directory. Bills store paths relative to it, so screens
/// need it to find the files. Async to look up, so main() overrides this.
final docsDirProvider = Provider<Directory>((ref) {
  throw UnimplementedError('docsDirProvider is overridden in main()');
});

/// The current time. A provider so tests can pin "today".
final clockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

// Each picker is a provider so widget tests can swap in a fake (the real
// ones open Android screens).
final pickFromCameraProvider = Provider<FilesPicker>((ref) => pickFromCamera);
final pickFromGalleryProvider = Provider<FilesPicker>((ref) => pickFromGallery);
final pickFromFilesProvider = Provider<FilesPicker>((ref) => pickFromFiles);

/// Month folders for the home screen. Screens call
/// `ref.invalidate(monthsProvider)` after changing bills so it reloads.
final monthsProvider = FutureProvider<List<MonthSummary>>((ref) {
  return ref.watch(billRepositoryProvider).months();
});
