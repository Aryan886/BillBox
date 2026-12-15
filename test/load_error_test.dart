import 'package:billbox/data/providers.dart';
import 'package:billbox/models/month_summary.dart';
import 'package:billbox/screens/export_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('bills that fail to load show a friendly error, and Try again '
      'reloads them', (tester) async {
    var loads = 0;
    await tester.pumpWidget(
      ProviderScope(
        retry: noAutoRetry, // as in main()
        overrides: [
          monthsProvider.overrideWith((ref) async {
            if (loads++ == 0) throw Exception('database locked');
            return <MonthSummary>[];
          }),
        ],
        child: const MaterialApp(home: ExportScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text("Couldn't load your bills"), findsOneWidget);
    expect(find.textContaining('database locked'), findsNothing);

    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();

    expect(find.text('Nothing to export'), findsOneWidget);
  });
}
