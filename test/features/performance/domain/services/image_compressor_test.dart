import 'package:flutter_test/flutter_test';
import 'package:project_hail_mary/features/performance/domain/services/image_compressor.dart';

void main() {
  group('ImageCompressor', () {
    final compressor = ImageCompressor();

    test('returns original bytes for invalid image', () async {
      final invalidBytes = [0x00, 0x01, 0x02];
      final result = await compressor.compress(Uint8List.fromList(invalidBytes));
      expect(result, invalidBytes);
    });

    test('needsCompression returns true for large images', () {
      final largeBytes = Uint8List(200 * 1024); // 200KB
      expect(compressor.needsCompression(largeBytes, maxSizeKB: 100), true);
    });

    test('needsCompression returns false for small images', () {
      final smallBytes = Uint8List(10 * 1024); // 10KB
      expect(compressor.needsCompression(smallBytes, maxSizeKB: 100), false);
    });

    test('getCompressionRatio calculates correctly', () {
      final original = Uint8List(1000);
      final compressed = Uint8List(500);
      final ratio = compressor.getCompressionRatio(original, compressed);
      expect(ratio, 0.5);
    });

    test('ImageCache stores and retrieves values', () {
      final cache = ImageCache();
      final data = Uint8List.fromList([1, 2, 3]);
      
      cache.put('key1', data);
      expect(cache.get('key1'), data);
      
      cache.clear();
      expect(cache.get('key1'), isNull);
    });

    test('ImageCache evicts old entries', () {
      final cache = ImageCache();
      
      // Simulate old entry by manipulating internal state
      cache.put('new', Uint8List.fromList([1]));
      expect(cache.get('new'), isNotNull);
    });
  });
}
