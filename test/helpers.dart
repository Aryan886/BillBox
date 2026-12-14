import 'package:flutter_test/flutter_test.dart';

/// Widget tests run on a fake clock, but the database and file writes are
/// real I/O. This lets real time pass in small steps until [done] is true.
Future<void> pumpUntil(WidgetTester tester, bool Function() done) async {
  for (var i = 0; i < 150 && !done(); i++) {
    await tester.runAsync(
      () => Future.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump();
  }
}

/// [pumpUntil] [finder] finds exactly one widget.
Future<void> pumpUntilFound(WidgetTester tester, Finder finder) async {
  await pumpUntil(tester, () => finder.evaluate().isNotEmpty);
  expect(finder, findsOneWidget);
}
