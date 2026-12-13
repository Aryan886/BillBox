import 'package:billbox/models/year_month.dart';
import 'package:billbox/widgets/save_to_month_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  /// What the sheet returned; stays 'not closed' until it closes.
  late Object? result;

  /// Opens the sheet from a bare app with [initialMonth] pre-selected.
  Future<void> openSheet(WidgetTester tester, YearMonth initialMonth) async {
    result = 'not closed';
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async {
                result = await showSaveToMonthSheet(
                  context,
                  initialMonth: initialMonth,
                );
              },
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  testWidgets('opens on the given month, inside its financial year', (
    tester,
  ) async {
    await openSheet(tester, const YearMonth(2026, 12));

    expect(find.text('FY 2026–27'), findsOneWidget);
    expect(find.text('Save to Dec 2026'), findsOneWidget);
  });

  testWidgets('the 12 months read Apr to Mar, row by row', (tester) async {
    await openSheet(tester, const YearMonth(2026, 12));

    const fyOrder = [
      'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', //
      'Oct', 'Nov', 'Dec', 'Jan', 'Feb', 'Mar',
    ];
    final positions = {
      for (final name in fyOrder) name: tester.getCenter(find.text(name)),
    };
    final readingOrder = [...fyOrder]
      ..sort((a, b) {
        final byRow = positions[a]!.dy.compareTo(positions[b]!.dy);
        return byRow != 0
            ? byRow
            : positions[a]!.dx.compareTo(positions[b]!.dx);
      });
    expect(readingOrder, fyOrder);
  });

  testWidgets('any month can be chosen, including one in a future FY', (
    tester,
  ) async {
    await openSheet(tester, const YearMonth(2026, 12));

    await tester.tap(find.byTooltip('Next financial year'));
    await tester.pumpAndSettle();
    expect(find.text('FY 2027–28'), findsOneWidget);
    await tester.tap(find.text('Jun'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save to Jun 2027'));
    await tester.pumpAndSettle();

    expect(result, (month: const YearMonth(2027, 6), note: null));
  });

  testWidgets('January to March belong to the year after the FY starts', (
    tester,
  ) async {
    await openSheet(tester, const YearMonth(2026, 5));

    await tester.tap(find.byTooltip('Previous financial year'));
    await tester.pumpAndSettle();
    expect(find.text('FY 2025–26'), findsOneWidget);
    await tester.tap(find.text('Feb'));
    await tester.pumpAndSettle();

    expect(find.text('Save to Feb 2026'), findsOneWidget);
  });

  testWidgets('the optional note is returned, trimmed', (tester) async {
    await openSheet(tester, const YearMonth(2026, 12));

    await tester.enterText(find.byType(TextField), '  Electricity ');
    await tester.tap(find.text('Save to Dec 2026'));
    await tester.pumpAndSettle();

    expect(result, (month: const YearMonth(2026, 12), note: 'Electricity'));
  });

  testWidgets('a note of only spaces counts as no note', (tester) async {
    await openSheet(tester, const YearMonth(2026, 12));

    await tester.enterText(find.byType(TextField), '   ');
    await tester.tap(find.text('Save to Dec 2026'));
    await tester.pumpAndSettle();

    expect(result, (month: const YearMonth(2026, 12), note: null));
  });

  testWidgets('cancelling returns nothing', (tester) async {
    await openSheet(tester, const YearMonth(2026, 12));

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    expect(result, isNull);
  });
}
