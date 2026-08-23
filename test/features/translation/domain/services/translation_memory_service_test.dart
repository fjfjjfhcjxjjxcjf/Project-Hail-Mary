import 'package:flutter_test/flutter_test';
import 'package:project_hail_mary/features/translation/domain/services/translation_memory_service.dart';

void main() {
  group('TranslationMemoryService', () {
    final service = TranslationMemoryService();

    test('stores and retrieves translation', () async {
      await service.store(
        sourceText: 'Hello world',
        targetText: 'سلام دنیا',
        sourceLang: 'en',
        targetLang: 'fa',
      );

      final result = await service.lookup(
        sourceText: 'Hello world',
        sourceLang: 'en',
        targetLang: 'fa',
      );

      expect(result, 'سلام دنیا');
    });

    test('returns null for non-existent translation', () async {
      final result = await service.lookup(
        sourceText: 'Non-existent',
        sourceLang: 'en',
        targetLang: 'fa',
      );

      expect(result, isNull);
    });

    test('clears all memories', () async {
      await service.store(
        sourceText: 'Test',
        targetText: 'Test FA',
        sourceLang: 'en',
        targetLang: 'fa',
      );

      await service.clear();

      final result = await service.lookup(
        sourceText: 'Test',
        sourceLang: 'en',
        targetLang: 'fa',
      );

      expect(result, isNull);
    });

    test('gets memory size', () {
      final size = service.size;
      expect(size, isA<int>());
      expect(size >= 0, true);
    });
  });
}
