import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:share_plus/share_plus.dart';

import '../theme/app_theme.dart';
import '../utils/bill_count.dart';
import '../utils/file_size.dart';

/// Shown once a ZIP is built: its name and size, a warning if bills were
/// left out, and a Share button that opens Android's share sheet.
class ExportResultScreen extends StatelessWidget {
  const ExportResultScreen({
    super.key,
    required this.zip,
    required this.sizeBytes,
    required this.missingCount,
  });

  final File zip;
  final int sizeBytes;

  /// How many bills were left out because their files are gone.
  final int missingCount;

  static Route<void> route({
    required File zip,
    required int sizeBytes,
    required int missingCount,
  }) => MaterialPageRoute(
    builder: (_) => ExportResultScreen(
      zip: zip,
      sizeBytes: sizeBytes,
      missingCount: missingCount,
    ),
  );

  Future<void> _share() => SharePlus.instance.share(
    ShareParams(files: [XFile(zip.path, mimeType: 'application/zip')]),
  );

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Export ready')),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: [
          const Icon(
            Icons.folder_zip_outlined,
            size: 48,
            color: AppColors.mute,
          ),
          const SizedBox(height: AppSpacing.lg),
          Text(
            p.basename(zip.path),
            textAlign: TextAlign.center,
            style: textTheme.titleMedium,
          ),
          Text(
            formatFileSize(sizeBytes),
            textAlign: TextAlign.center,
            style: textTheme.bodyLarge?.copyWith(color: AppColors.body),
          ),
          if (missingCount > 0) ...[
            const SizedBox(height: AppSpacing.s2xl),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.warning_amber_rounded, color: AppColors.error),
                const SizedBox(width: AppSpacing.xs),
                Expanded(
                  child: Text(
                    '${billCountLabel(missingCount)} left out: '
                    "deleted from the phone's storage.",
                    style: textTheme.bodyLarge,
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: FilledButton.icon(
            onPressed: _share,
            icon: const Icon(Icons.share_outlined),
            label: const Text('Share'),
          ),
        ),
      ),
    );
  }
}
