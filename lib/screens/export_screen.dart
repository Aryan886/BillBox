import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/providers.dart';
import '../models/year_month.dart';
import '../theme/app_theme.dart';
import '../utils/bill_count.dart';
import '../utils/fy_utils.dart';
import '../widgets/export_bills.dart';
import '../widgets/fy_header.dart';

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

  /// A button that ticks [months], greyed out when they're all ticked.
  Widget _tickButton(String label, Iterable<YearMonth> months) {
    return TextButton(
      onPressed: _selected.containsAll(months)
          ? null
          : () => setState(() => _selected.addAll(months)),
      child: Text(label),
    );
  }

  @override
  Widget build(BuildContext context) {
    final months = ref.watch(monthsProvider);
    // A ticked month whose bills were all moved or deleted (say from a
    // share-in's "View" on top of this screen) drops off the list: untick it.
    ref.listen(monthsProvider, (_, next) {
      if (next.value case final summaries?) {
        setState(() => _selected.retainAll(summaries.map((s) => s.month)));
      }
    });
    return Scaffold(
      appBar: AppBar(
        title: const Text('Export'),
        actions: [
          // Nothing to tick (so greyed out) while bills are loading.
          _tickButton(
            'Select all',
            months.value?.map((summary) => summary.month) ?? const [],
          ),
          TextButton(
            onPressed: _selected.isEmpty
                ? null
                : () => setState(_selected.clear),
            child: const Text('Clear'),
          ),
        ],
      ),
      body: months.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) =>
            Center(child: Text('Could not load bills: $error')),
        data: (months) => ListView(
          children: [
            for (final section in groupByFy(months)) ...[
              FyHeader(
                fy: section.fy,
                trailing: _tickButton(
                  'Select ${fyLabel(section.fy)}',
                  section.months.map((summary) => summary.month),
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
