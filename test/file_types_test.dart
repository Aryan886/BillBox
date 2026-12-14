import 'package:billbox/models/bill.dart';
import 'package:billbox/utils/file_types.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('photos in common formats are images, whatever the letter case', () {
    for (final path in [
      '/x/a.jpg',
      '/x/a.JPEG',
      '/x/a.png',
      '/x/IMG_1.HEIC',
      '/x/a.heif',
      '/x/a.webp',
    ]) {
      expect(billFileTypeFor(path), BillFileType.image, reason: path);
    }
  });

  test('PDFs are PDFs', () {
    expect(billFileTypeFor('/x/Invoice.PDF'), BillFileType.pdf);
  });

  test('anything else is not a bill', () {
    for (final path in ['/x/a.docx', '/x/a.zip', '/x/no_extension']) {
      expect(billFileTypeFor(path), isNull, reason: path);
    }
  });

  test('with no known extension, the MIME type decides', () {
    expect(
      billFileTypeFor('/x/invoice', mimeType: 'application/pdf'),
      BillFileType.pdf,
    );
    expect(
      billFileTypeFor('/x/IMG_1', mimeType: 'image/heic'),
      BillFileType.image,
    );
    expect(billFileTypeFor('/x/clip', mimeType: 'video/mp4'), isNull);
  });

  test('a known extension wins over the MIME type', () {
    expect(
      billFileTypeFor('/x/a.pdf', mimeType: 'application/octet-stream'),
      BillFileType.pdf,
    );
  });
}
