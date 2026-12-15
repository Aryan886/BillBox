import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_sharing_intent/flutter_sharing_intent.dart';
import 'package:flutter_sharing_intent/model/sharing_file.dart';

import '../models/bill.dart';
import '../models/month_summary.dart';
import '../models/year_month.dart';
import '../services/bill_importer.dart';
import '../services/bill_storage.dart';
import '../services/pdf_thumbnail.dart';
import '../services/batch_queue.dart';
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

/// Moves and deletes bills (file and DB row together).
final billStorageProvider = Provider<BillStorage>((ref) {
  return BillStorage(
    repository: ref.watch(billRepositoryProvider),
    docsDir: ref.watch(docsDirProvider),
  );
});

/// The current time. A provider so tests can pin "today".
final clockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

// Each picker is a provider so widget tests can swap in a fake (the real
// ones open Android screens).
final pickFromCameraProvider = Provider<FilesPicker>((ref) => pickFromCamera);
final pickFromGalleryProvider = Provider<FilesPicker>((ref) => pickFromGallery);
final pickFromFilesProvider = Provider<FilesPicker>((ref) => pickFromFiles);
final saveZipToDeviceProvider = Provider<ZipSaver>((ref) => saveZipToDevice);

/// Makes batches of work on bills wait for each other.
final batchQueueProvider = Provider<BatchQueue>((ref) => BatchQueue());

/// The folder the share plugin copies shared files into (`<cache>/fsi`).
/// Only copies in here are BillBox's to delete. Async to look up, so main()
/// overrides this.
final shareCacheDirProvider = Provider<Directory>((ref) {
  throw UnimplementedError('shareCacheDirProvider is overridden in main()');
});

/// Where exported ZIPs are written (`<cache>/exports`). Each export empties
/// it first, so only the latest ZIP takes up space. Async to look up, so
/// main() overrides this.
final exportDirProvider = Provider<Directory>((ref) {
  throw UnimplementedError('exportDirProvider is overridden in main()');
});

/// Files shared into BillBox from other apps: first the share that launched
/// the app, if any, then each share that arrives while it runs. A provider
/// so widget tests can share fake files.
final sharedFilesProvider = Provider<Stream<List<SharedFile>>>(
  (ref) => FlutterSharingIntent.instance.sharedFiles,
);

/// Renders PDF first pages. A provider so widget tests can fake pdfx.
final renderPdfThumbnailProvider = Provider<PdfThumbnailRenderer>(
  (ref) => renderPdfThumbnail,
);

/// The rendered first page of the PDF at an absolute path. Freed once no
/// thumbnail shows it, so memory doesn't grow with every PDF ever seen and
/// a failed render is retried next time.
final pdfThumbnailProvider = FutureProvider.autoDispose
    .family<Uint8List?, String>((ref, path) {
      return ref.watch(renderPdfThumbnailProvider)(path);
    });

/// The app's retry policy for failed providers: never retry on its own.
/// Every provider reads the phone's own storage (database, files, PDFs),
/// where a failure won't fix itself a moment later; Riverpod's default
/// retries would only keep a spinner up. Screens offer Try again instead.
Duration? noAutoRetry(int retryCount, Object error) => null;

/// Month folders for the home screen. Screens call
/// `ref.invalidate(monthsProvider)` after changing bills so it reloads.
final monthsProvider = FutureProvider<List<MonthSummary>>((ref) {
  return ref.watch(billRepositoryProvider).months();
});

/// The bills of one month, for the month screen. Like [monthsProvider],
/// invalidate it after changing that month's bills.
final billsInMonthProvider = FutureProvider.family<List<Bill>, YearMonth>((
  ref,
  month,
) {
  return ref.watch(billRepositoryProvider).billsIn(month);
});
