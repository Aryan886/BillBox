import 'package:billbox/models/bill_category.dart';
import 'package:billbox/models/year_month.dart';
import 'package:billbox/widgets/move_sheet.dart';
import 'package:billbox/widgets/save_to_month_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

void main() {
  /// What the sheet returned; stays 'not closed' until it closes.
  late Object? result;

  /// Opens the sheet that [show] shows, from a bare app.
  Future<void> openFrom(
    WidgetTester tester,
    Future<Object?> Function(BuildContext context) show,
  ) async {
    result = 'not closed';
    useTallScreen(tester);
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async => result = await show(context),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  /// Opens the Save to month sheet with [initialMonth] (and
  /// [initialCategory], if given) pre-selected.
  Future<void> openSheet(
    WidgetTester tester,
    YearMonth initialMonth, {
    BillCategory? initialCategory,
  }) => openFrom(
    tester,
    (context) => showSaveToMonthSheet(
      context,
      initialMonth: initialMonth,
      initialCategory: initialCategory,
    ),
  );

  /// Taps the [label] chip (or month, or button) and lets the sheet settle.
  Future<void> tap(WidgetTester tester, String label) async {
    await tester.tap(find.text(label));
    await tester.pumpAndSettle();
  }

  /// Whether the FilledButton reading [label] can be pressed.
  bool enabled(WidgetTester tester, String label) =>
      tester
          .widget<FilledButton>(find.widgetWithText(FilledButton, label))
          .onPressed !=
      null;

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
    await tap(tester, 'Jun');
    await tap(tester, 'GST');
    await tap(tester, 'Save to Jun 2027');

    expect(result, (
      month: const YearMonth(2027, 6),
      category: BillCategory.gst,
      note: null,
    ));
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
    await tap(tester, 'Kaccha bill');
    await tap(tester, 'Save to Dec 2026');

    expect(result, (
      month: const YearMonth(2026, 12),
      category: BillCategory.kaccha,
      note: 'Electricity',
    ));
  });

  testWidgets('a note of only spaces counts as no note', (tester) async {
    await openSheet(tester, const YearMonth(2026, 12));

    await tester.enterText(find.byType(TextField), '   ');
    await tap(tester, 'GST');
    await tap(tester, 'Save to Dec 2026');

    expect(result, (
      month: const YearMonth(2026, 12),
      category: BillCategory.gst,
      note: null,
    ));
  });

  testWidgets('no category starts selected, and Save is off until one is '
      'tapped', (tester) async {
    await openSheet(tester, const YearMonth(2026, 12));

    expect(enabled(tester, 'Save to Dec 2026'), isFalse);
    await tap(tester, 'Client Receipt');
    expect(enabled(tester, 'Save to Dec 2026'), isTrue);
    await tap(tester, 'Save to Dec 2026');

    expect(result, (
      month: const YearMonth(2026, 12),
      category: BillCategory.clientReceipt,
      note: null,
    ));
  });

  testWidgets('a category given by "+" starts selected', (tester) async {
    await openSheet(
      tester,
      const YearMonth(2026, 12),
      initialCategory: BillCategory.kaccha,
    );

    expect(enabled(tester, 'Save to Dec 2026'), isTrue);
    await tap(tester, 'Save to Dec 2026');

    expect(result, (
      month: const YearMonth(2026, 12),
      category: BillCategory.kaccha,
      note: null,
    ));
  });

  testWidgets('cancelling returns nothing', (tester) async {
    await openSheet(tester, const YearMonth(2026, 12));

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    expect(result, isNull);
  });

  group('Move sheet', () {
    Future<void> openMoveSheet(WidgetTester tester) => openFrom(
      tester,
      (context) => showMoveSheet(
        context,
        currentMonth: const YearMonth(2026, 12),
        currentCategory: BillCategory.kaccha,
      ),
    );

    testWidgets('starts on the current month and category, where Move is '
        'off', (tester) async {
      await openMoveSheet(tester);

      expect(
        tester
            .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Kaccha bill'))
            .selected,
        isTrue,
      );
      expect(enabled(tester, 'Move to Dec 2026 · Kaccha bill'), isFalse);
    });

    testWidgets('changing only the category moves within the month', (
      tester,
    ) async {
      await openMoveSheet(tester);

      await tap(tester, 'GST');
      await tap(tester, 'Move to Dec 2026 · GST');

      expect(result, (
        month: const YearMonth(2026, 12),
        category: BillCategory.gst,
      ));
    });

    testWidgets('changing only the month keeps the category', (tester) async {
      await openMoveSheet(tester);

      await tap(tester, 'Nov');
      await tap(tester, 'Move to Nov 2026 · Kaccha bill');

      expect(result, (
        month: const YearMonth(2026, 11),
        category: BillCategory.kaccha,
      ));
    });
  });
}
