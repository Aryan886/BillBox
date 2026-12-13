import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:billbox/main.dart';

void main() {
  testWidgets('App starts on the placeholder home screen', (tester) async {
    await tester.pumpWidget(const ProviderScope(child: BillBoxApp()));

    expect(find.text('BillBox'), findsOneWidget);
    expect(find.text('No bills yet'), findsOneWidget);
  });
}
