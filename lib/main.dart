import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'screens/home_screen.dart';

void main() {
  // ProviderScope stores the state of every Riverpod provider.
  // It must wrap the whole app so any widget can read providers.
  runApp(const ProviderScope(child: BillBoxApp()));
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
