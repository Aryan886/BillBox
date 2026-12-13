import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/providers.dart';
import '../models/bill.dart';

/// Home screen: a simple list of months with their bill counts.
/// The FY-grouped grid of month folders replaces this list in #9.
class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final months = ref.watch(monthsProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('BillBox')),
      body: months.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) =>
            Center(child: Text('Could not load bills: $error')),
        data: (months) {
          if (months.isEmpty) {
            return const Center(child: Text('No bills yet'));
          }
          return ListView(
            children: [
              for (final summary in months)
                ListTile(
                  title: Text(summary.month.label),
                  subtitle: Text(
                    summary.billCount == 1
                        ? '1 bill'
                        : '${summary.billCount} bills',
                  ),
                ),
            ],
          );
        },
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => _showAddSheet(context, ref),
        tooltip: 'Add bill',
        child: const Icon(Icons.add),
      ),
    );
  }

  /// The "+" sheet. Camera and Files join Gallery in #6 and #7.
  void _showAddSheet(BuildContext context, WidgetRef ref) {
    showModalBottomSheet<void>(
      context: context,
      builder: (sheetContext) => SafeArea(
        child: ListTile(
          leading: const Icon(Icons.photo_library_outlined),
          title: const Text('Gallery'),
          onTap: () {
            Navigator.pop(sheetContext);
            _addFromGallery(context, ref);
          },
        ),
      ),
    );
  }

  Future<void> _addFromGallery(BuildContext context, WidgetRef ref) async {
    // Grabbed before any await, so we never use context after the gap.
    final messenger = ScaffoldMessenger.of(context);
    final path = await ref.read(pickGalleryImageProvider)();
    if (path == null) return; // user backed out of the picker

    try {
      await ref
          .read(billImporterProvider)
          .importImage(path, source: BillSource.gallery);
    } catch (_) {
      messenger.showSnackBar(
        const SnackBar(content: Text("Couldn't add the bill")),
      );
      return;
    }
    ref.invalidate(monthsProvider);
  }
}
