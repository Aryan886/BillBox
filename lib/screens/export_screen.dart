import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/providers.dart';
import '../models/year_month.dart';
import '../theme/app_theme.dart';
import '../utils/bill_count.dart';
import '../utils/fy_utils.dart';
import '../widgets/export_bills.dart';

/// Checklist of every month that has bills, grouped by financial year like
/// the home screen. Export builds a ZIP of the ticked months.
class ExportScreen extends ConsumerStatefulWidget {
  const ExportScreen({super.key});

  static Route<void> route() =>
      MaterialPageRoute(builder: (_) => const ExportScreen());

  @override
  ConsumerState<ExportScreen> createState() => _ExportScreenState();
}

class _ExportScreenState extends ConsumerState<ExportScreen> {
  /// The ticked months. None to start with.
  final _selected = <YearMonth>{};

  void _toggle(YearMonth month) {
    setState(() {
      if (!_selected.remove(month)) _selected.add(month);
    });
  }

  @override
  Widget build(BuildContext context) {
    final months = ref.watch(monthsProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Export')),
      body: months.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) =>
            Center(child: Text('Could not load bills: $error')),
        data: (months) => ListView(
          children: [
            for (final section in groupByFy(months)) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.lg,
                  AppSpacing.lg,
                  AppSpacing.lg,
                  AppSpacing.xs,
                ),
                child: Text(
                  fyLabel(section.fy),
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
              for (final summary in section.months)
                CheckboxListTile(
                  value: _selected.contains(summary.month),
                  onChanged: (_) => _toggle(summary.month),
                  title: Text(summary.month.label),
                  subtitle: Text(billCountLabel(summary.billCount)),
                ),
            ],
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: FilledButton(
            onPressed: _selected.isEmpty
                ? null
                // A copy: the export may wait in the batch queue while
                // the user keeps ticking.
                : () => exportBills(context, {..._selected}),
            child: const Text('Export ZIP'),
          ),
        ),
      ),
    );
  }
}
