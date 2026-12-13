import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import 'data/bill_repository.dart';
import 'data/database.dart';
import 'data/providers.dart';
import 'screens/home_screen.dart';

Future<void> main() async {
  // Needed before using plugins (sqflite) ahead of runApp.
  WidgetsFlutterBinding.ensureInitialized();

  final db = await openBillDatabase(
    databaseFactory,
    p.join(await getDatabasesPath(), 'billbox.db'),
  );

  // ProviderScope stores the state of every Riverpod provider.
  // It must wrap the whole app so any widget can read providers.
  runApp(
    ProviderScope(
      overrides: [billRepositoryProvider.overrideWithValue(BillRepository(db))],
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
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.teal),
      ),
      home: const HomeScreen(),
    );
  }
}
