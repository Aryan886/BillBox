import 'dart:io';

import 'package:billbox/utils/storage_errors.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a file write that hit ENOSPC is out of space', () {
    expect(
      isOutOfSpace(
        const FileSystemException(
          'writeFrom failed',
          'a.zip',
          OSError('No space left on device', 28),
        ),
      ),
      isTrue,
    );
  });

  test('a plugin write that hit ENOSPC is out of space', () {
    expect(
      isOutOfSpace(
        PlatformException(
          code: 'Error while saving file',
          message: 'write failed: ENOSPC (No space left on device)',
        ),
      ),
      isTrue,
    );
  });

  test('other errors are not out of space', () {
    expect(
      isOutOfSpace(
        const FileSystemException(
          'open failed',
          'a.zip',
          OSError('Permission denied', 13),
        ),
      ),
      isFalse,
    );
    expect(isOutOfSpace(PlatformException(code: 'x')), isFalse);
    expect(isOutOfSpace(StateError('x')), isFalse);
  });
}
