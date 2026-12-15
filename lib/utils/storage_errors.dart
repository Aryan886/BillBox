import 'dart:io';

import 'package:flutter/services.dart';

/// Linux's error number for "No space left on device", which Android uses.
const _enospc = 28;

/// Whether [error] means the phone's storage is full.
///
/// Dart's own file writes throw a [FileSystemException] carrying the error
/// number. A write through a plugin (file_picker's Save to device) arrives
/// as a [PlatformException] whose message is Android's, e.g.
/// "write failed: ENOSPC (No space left on device)".
bool isOutOfSpace(Object error) => switch (error) {
  FileSystemException(:final osError) => osError?.errorCode == _enospc,
  PlatformException(:final message) => message?.contains('ENOSPC') ?? false,
  _ => false,
};
