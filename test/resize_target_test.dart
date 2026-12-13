import 'package:billbox/services/image_compressor.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('resizeTarget keeps the long edge at most 1600px', () {
    test('shrinks a landscape photo, keeping its shape', () {
      expect(resizeTarget(4000, 3000), (width: 1600, height: 1200));
    });

    test('shrinks a portrait photo, keeping its shape', () {
      expect(resizeTarget(3000, 4000), (width: 1200, height: 1600));
    });

    // Rounds down, never up: the compress plugin scales by the short side, so
    // a short side of 267 would give a 1602px long edge.
    test('shrinks a long receipt, rounding the short side down', () {
      expect(resizeTarget(1000, 6000), (width: 266, height: 1600));
    });

    test('keeps at least 1px on the short side of an extreme strip', () {
      expect(resizeTarget(10, 20000), (width: 1, height: 1600));
    });

    test('never upscales a small image', () {
      expect(resizeTarget(1000, 800), (width: 1000, height: 800));
    });
  });
}
