import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/providers.dart';
import '../models/year_month.dart';
import '../theme/app_theme.dart';
import '../utils/bill_count.dart';
import '../utils/fy_utils.dart';
import '../widgets/empty_state.dart';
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

  /// The onPressed for a button that ticks [months]: null (greyed out)
  /// when they're all ticked already.
  VoidCallback? _tick(Iterable<YearMonth> months) {
    return _selected.containsAll(months)
        ? null
        : () => setState(() => _selected.addAll(months));
  }

  @override
  Widget build(BuildContext context) {
    final months = ref.watch(monthsProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Export'),
        actions: [
          IconButton(
            icon: const Icon(Icons.select_all),
            tooltip: 'Select all',
            // Nothing to tick (so greyed out) while bills are loading.
            onPressed: _tick(
              months.value?.map((summary) => summary.month) ?? const [],
            ),
          ),
          IconButton(
            icon: const Icon(Icons.deselect),
            tooltip: 'Clear',
            onPressed: _selected.isEmpty
                ? null
                : () => setState(_selected.clear),
          ),
        ],
      ),
      body: months.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, _) =>
            LoadErrorState(onRetry: () => ref.invalidate(monthsProvider)),
        // Home hides Export when there are no bills, so this shows only if
        // they were all deleted some other way.
        data: (months) => months.isEmpty
            ? const EmptyState(
                icon: Icons.ios_share_outlined,
                title: 'Nothing to export',
                message: 'Add some bills first, then export them here.',
              )
            : ListView(
                children: [
                  for (final section in groupByFy(months)) ...[
                    FyHeader(
                      fy: section.fy,
                      trailing: TextButton(
                        onPressed: _tick(
                          section.months.map((summary) => summary.month),
                        ),
                        child: Text('Select ${fyLabel(section.fy)}'),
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
