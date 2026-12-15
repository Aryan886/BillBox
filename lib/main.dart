import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

import 'data/bill_repository.dart';
import 'data/database.dart';
import 'data/providers.dart';
import 'screens/home_screen.dart';
import 'services/bill_importer.dart';
import 'services/image_compressor.dart';
import 'theme/app_theme.dart';
import 'widgets/share_in_listener.dart';

Future<void> main() async {
  // Needed before using plugins (sqflite) ahead of runApp.
  WidgetsFlutterBinding.ensureInitialized();

  // The OFL requires shipping the font's licence; this lists it on the
  // app's licences page.
  LicenseRegistry.addLicense(() async* {
    final text = await rootBundle.loadString('assets/fonts/CalSans-OFL.txt');
    yield LicenseEntryWithLineBreaks(['Cal Sans'], text);
  });

  final db = await openBillDatabase(
    databaseFactory,
    p.join(await getDatabasesPath(), 'billbox.db'),
  );
  final repository = BillRepository(db);
  final docsDir = await getApplicationDocumentsDirectory();
  // On Android this is the app cache dir; the share plugin copies into
  // its "fsi" folder.
  final cacheDir = await getTemporaryDirectory();
  final shareCacheDir = Directory(p.join(cacheDir.path, 'fsi'));
  final exportDir = Directory(p.join(cacheDir.path, 'exports'));
  final importer = BillImporter(
    repository: repository,
    docsDir: docsDir,
    compressImage: compressImageToJpeg,
  );

  // ProviderScope stores the state of every Riverpod provider.
  // It must wrap the whole app so any widget can read providers.
  runApp(
    ProviderScope(
      retry: noAutoRetry,
      overrides: [
        billRepositoryProvider.overrideWithValue(repository),
        billImporterProvider.overrideWithValue(importer),
        docsDirProvider.overrideWithValue(docsDir),
        shareCacheDirProvider.overrideWithValue(shareCacheDir),
        exportDirProvider.overrideWithValue(exportDir),
      ],
      child: const BillBoxApp(),
    ),
  );
}

class BillBoxApp extends StatelessWidget {
  const BillBoxApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'BillBox',
      theme: buildAppTheme(),
      home: const ShareInListener(child: HomeScreen()),
    );
  }
}
