import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_sharing_intent/model/sharing_file.dart';
import 'package:path/path.dart' as p;

import '../data/providers.dart';
import '../models/bill.dart';
import 'save_bills.dart';

/// Listens for images and PDFs shared from other apps (WhatsApp, Gmail…)
/// and opens the Save to month sheet for each share.
///
/// Wraps the home screen: the home route stays open under every other
/// screen, so this listens for as long as the app runs, and its context can
/// open sheets on top of whatever screen is showing.
class ShareInListener extends ConsumerStatefulWidget {
  const ShareInListener({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<ShareInListener> createState() => _ShareInListenerState();
}

class _ShareInListenerState extends ConsumerState<ShareInListener> {
  late final StreamSubscription<List<SharedFile>> _subscription;

  @override
  void initState() {
    super.initState();
    // Listening early matters: the share that launched the app is delivered
    // to the first listener.
    _subscription = ref
        .read(sharedFilesProvider)
        .listen(_onShared, onError: (Object _) => _onShareFailed());
  }

  @override
  void dispose() {
    _subscription.cancel();
    super.dispose();
  }

  Future<void> _onShared(List<SharedFile> shared) async {
    final files = [
      for (final file in shared)
        // Apps like Gmail add the subject as a text item: not a bill.
        if (file.type == SharedMediaType.IMAGE ||
            file.type == SharedMediaType.FILE)
          if (file.value case final path?)
            (path: path, mimeType: file.mimeType),
    ];
    try {
      await saveBills(context, files: files, source: BillSource.share);
    } finally {
      await _deleteCopies(files);
    }
  }

  /// Frees the copies the plugin made of [files]: each bill now has its own
  /// copy (or the share was cancelled).
  ///
  /// The plugin copies each file into its own folder, `<cache>/fsi/<uuid>/`,
  /// and that whole folder is deleted. A file shared by plain path
  /// (`file://`) is passed through uncopied: it's the sender's own file and
  /// is never touched.
  Future<void> _deleteCopies(List<IncomingFile> files) async {
    final cacheDir = ref.read(shareCacheDirProvider);
    for (final file in files) {
      final folder = p.dirname(file.path);
      if (!p.equals(p.dirname(folder), cacheDir.path)) continue;
      try {
        await Directory(folder).delete(recursive: true);
      } on FileSystemException {
        // Already gone: nothing to free.
      }
    }
  }

  void _onShareFailed() {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text("Couldn't open the shared files")),
    );
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
