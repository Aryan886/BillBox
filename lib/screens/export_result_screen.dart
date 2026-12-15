import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:share_plus/share_plus.dart';

import '../data/providers.dart';
import '../theme/app_theme.dart';
import '../utils/bill_count.dart';
import '../utils/file_size.dart';
import '../utils/storage_errors.dart';

/// Above this the result screen warns that the ZIP may be too big to share.
/// In bytes, counted like formatFileSize, so "100.0 MB" is the line.
const largeZipBytes = 100 * 1000 * 1000;

/// Shown once a ZIP is built: its name and size, warnings if it's big or
/// bills were left out, and buttons to share it or save it to the device.
class ExportResultScreen extends ConsumerStatefulWidget {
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

  @override
  ConsumerState<ExportResultScreen> createState() => _ExportResultScreenState();
}

class _ExportResultScreenState extends ConsumerState<ExportResultScreen> {
  /// True while the ZIP is being copied, so it can't be started twice.
  var _saving = false;

  Future<void> _share() => SharePlus.instance.share(
    ShareParams(files: [XFile(widget.zip.path, mimeType: 'application/zip')]),
  );

  Future<void> _saveToDevice() async {
    final messenger = ScaffoldMessenger.of(context);
    final save = ref.read(saveZipToDeviceProvider);
    setState(() => _saving = true);
    try {
      final saved = await save(widget.zip);
      if (saved) {
        messenger.showSnackBar(const SnackBar(content: Text('ZIP saved')));
      }
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            isOutOfSpace(e)
                ? 'Not enough storage there to save the ZIP'
                : "Couldn't save the ZIP",
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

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
            p.basename(widget.zip.path),
            textAlign: TextAlign.center,
            style: textTheme.titleMedium,
          ),
          Text(
            formatFileSize(widget.sizeBytes),
            textAlign: TextAlign.center,
            style: textTheme.bodyLarge?.copyWith(color: AppColors.body),
          ),
          if (widget.sizeBytes > largeZipBytes)
            const _Warning(
              'Over 100 MB: may be too big to share by email or some chat '
              'apps. Try exporting fewer months, or use Save to device.',
            ),
          if (widget.missingCount > 0)
            _Warning(
              '${billCountLabel(widget.missingCount)} left out: '
              "deleted from the phone's storage.",
            ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _saving ? null : _saveToDevice,
                  icon: const Icon(Icons.download_outlined),
                  label: const Text('Save to device'),
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: FilledButton.icon(
                  onPressed: _saving ? null : _share,
                  icon: const Icon(Icons.share_outlined),
                  label: const Text('Share'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A warning icon and [message], spaced off what's above it.
class _Warning extends StatelessWidget {
  const _Warning(this.message);

  final String message;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.s2xl),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.warning_amber_rounded, color: AppColors.error),
          const SizedBox(width: AppSpacing.xs),
          Expanded(
            child: Text(message, style: Theme.of(context).textTheme.bodyLarge),
          ),
        ],
      ),
    );
  }
}
