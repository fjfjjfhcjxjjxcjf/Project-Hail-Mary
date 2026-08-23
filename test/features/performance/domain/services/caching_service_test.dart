import 'package:flutter_test/flutter_test';
import 'package:project_hail_mary/features/performance/domain/services/caching_service.dart';

void main() {
  group('CachingService', () {
    final cache = CachingService();

    test('init creates cache directory', () async {
      await cache.init();
      // Should not throw
    });

    test('cache and retrieve translation', () async {
      await cache.init();
      
      await cache.cache(
        text: 'Hello world',
        sourceLang: 'en',
        targetLang: 'fa',
        providerId: 'test',
        translatedText: 'سلام دنیا',
      );

      final result = await cache.getCached(
        text: 'Hello world',
        sourceLang: 'en',
        targetLang: 'fa',
        providerId: 'test',
      );

      expect(result, 'سلام دنیا');
    });

    test('returns null for uncached translation', () async {
      final result = await cache.getCached(
        text: 'Non-existent',
        sourceLang: 'en',
        targetLang: 'fa',
        providerId: 'test',
      );

      expect(result, isNull);
    });

    test('getStats returns valid data', () {
      final stats = cache.getStats();
      expect(stats['memoryEntries'], isA<int>());
      expect(stats['diskSizeMB'], isA<String>());
    });

    test('clear removes all cache', () async {
      await cache.init();
      await cache.cache(
        text: 'Test',
        sourceLang: 'en',
        targetLang: 'fa',
        providerId: 'test',
        translatedText: 'Test FA',
      );

      await cache.clear();

      final result = await cache.getCached(
        text: 'Test',
        sourceLang: 'en',
        targetLang: 'fa',
        providerId: 'test',
      );

      expect(result, isNull);
    });
  });
}
