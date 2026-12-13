import 'package:flutter/material.dart';

/// Home screen. For now just a placeholder; the month folders arrive in M4.
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('BillBox')),
      body: const Center(child: Text('No bills yet')),
    );
  }
}
