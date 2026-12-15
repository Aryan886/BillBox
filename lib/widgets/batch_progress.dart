import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/providers.dart';

import '../theme/app_theme.dart';

/// Runs [flow] once every batch queued before it has finished (see
/// BatchQueue), so a share arriving meanwhile opens its sheet after [flow]
/// instead of on top of it. Skipped if [context]'s screen closed while
/// waiting.
Future<void> runQueued(BuildContext context, Future<void> Function() flow) {
  final queue = ProviderScope.containerOf(
    context,
    listen: false,
  ).read(batchQueueProvider);
  return queue.run(() async {
    if (!context.mounted) return;
    await flow();
  });
}

/// Runs [action] on each of [items], one at a time, behind a blocking
/// "Saving 3 of 12…" dialog ([verb] is the first word). A failed item is
/// skipped and the rest still run, unless [stopOnError] is set for a batch
/// that fails as a whole. Returns the errors caught, one per failed item.
Future<List<Object>> runBatch<T>(
  NavigatorState navigator, {
  required String verb,
  required List<T> items,
  required Future<void> Function(T item) action,
  bool stopOnError = false,
}) async {
  // Which item is running, 1-based. The dialog rebuilds when it changes.
  final current = ValueNotifier(1);
  // Kept so we close exactly this dialog later, even if another route
  // (a share-in, say) has been pushed on top of it meanwhile.
  final dialog = DialogRoute<void>(
    context: navigator.context,
    barrierDismissible: false,
    builder: (_) =>
        _BatchDialog(verb: verb, current: current, total: items.length),
  );
  navigator.push(dialog);

  final errors = <Object>[];
  for (final (i, item) in items.indexed) {
    current.value = i + 1;
    try {
      await action(item);
    } catch (e) {
      errors.add(e);
      if (stopOnError) break;
    }
  }
  navigator.removeRoute(dialog);
  // Safe while the dialog's builder is still unsubscribing: removeListener
  // on a disposed notifier does nothing.
  current.dispose();
  return errors;
}

/// The snackbar text after a batch: [allDone] if nothing failed,
/// [noneDone] if everything failed, else e.g. "3 moved to Nov 2026,
/// 2 failed" from [someDone] ('moved to Nov 2026').
String batchMessage({
  required int done,
  required int failed,
  required String allDone,
  required String noneDone,
  required String someDone,
}) {
  if (failed == 0) return allDone;
  if (done == 0) return noneDone;
  return '$done $someDone, $failed failed';
}

/// "Saving 12 of 50…". Blocking: tapping outside (barrierDismissible: false
/// on its route) and the back button do nothing. runBatch closes it.
class _BatchDialog extends StatelessWidget {
  const _BatchDialog({
    required this.verb,
    required this.current,
    required this.total,
  });

  final String verb;
  final ValueListenable<int> current;
  final int total;

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      child: AlertDialog(
        content: Row(
          children: [
            const CircularProgressIndicator(),
            const SizedBox(width: AppSpacing.s2xl),
            ValueListenableBuilder(
              valueListenable: current,
              builder: (context, n, _) => Text('$verb $n of $total…'),
            ),
          ],
        ),
      ),
    );
  }
}
