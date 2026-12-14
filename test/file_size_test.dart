import 'package:billbox/utils/file_size.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('sizes are shown in B, KB or MB, counting 1 KB as 1000 bytes', () {
    expect(formatFileSize(512), '512 B');
    expect(formatFileSize(820 * 1000), '820 KB');
    expect(formatFileSize(4200 * 1000), '4.2 MB');
  });
}
