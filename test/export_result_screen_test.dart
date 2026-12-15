import 'dart:io';

import 'package:billbox/data/providers.dart';
import 'package:billbox/screens/export_result_screen.dart';
import 'package:billbox/services/pickers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final zip = File('BillBox_2026-04_to_2026-05.zip');

  /// Opens the result screen for a ZIP of [sizeBytes], with [save] in
  /// place of Android's Save to… screen.
  Future<void> pumpResultScreen(
    WidgetTester tester, {
    int sizeBytes = 1000,
    ZipSaver? save,
  }) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          if (save != null) saveZipToDeviceProvider.overrideWithValue(save),
        ],
        child: MaterialApp(
          home: ExportResultScreen(
            zip: zip,
            sizeBytes: sizeBytes,
            missingCount: 0,
          ),
        ),
      ),
    );
  }

  testWidgets('warns only when the ZIP is over 100 MB', (tester) async {
    await pumpResultScreen(tester, sizeBytes: largeZipBytes);
    expect(find.textContaining('Over 100 MB'), findsNothing);

    await pumpResultScreen(tester, sizeBytes: largeZipBytes + 1);
    expect(find.textContaining('Over 100 MB'), findsOneWidget);
  });

  testWidgets('Save to device saves the ZIP and says so', (tester) async {
    File? savedFile;
    await pumpResultScreen(
      tester,
      save: (file) async {
        savedFile = file;
        return true;
      },
    );

    await tester.tap(find.text('Save to device'));
    await tester.pump();

    expect(savedFile, zip);
    expect(find.text('ZIP saved'), findsOneWidget);
  });

  testWidgets('backing out of Save to device shows nothing', (tester) async {
    await pumpResultScreen(tester, save: (file) async => false);

    await tester.tap(find.text('Save to device'));
    await tester.pump();

    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('a full device gets its own error', (tester) async {
    await pumpResultScreen(
      tester,
      save: (file) => throw PlatformException(
        code: 'Error while saving file',
        message: 'write failed: ENOSPC (No space left on device)',
      ),
    );

    await tester.tap(find.text('Save to device'));
    await tester.pump();

    expect(
      find.text('Not enough storage there to save the ZIP'),
      findsOneWidget,
    );
  });
}
