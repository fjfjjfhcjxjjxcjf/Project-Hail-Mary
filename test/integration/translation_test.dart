import 'package:flutter_test/flutter_test.dart';
import 'package:holkimanyus/features/translation/domain/entities/ai_provider.dart';
import 'package:holkimanyus/features/translation/domain/entities/translation_job.dart';
import 'package:holkimanyus/features/translation/data/repositories/translation_repository.dart';
import 'package:holkimanyus/features/translation/data/sources/translation_data_source.dart';
import 'package:holkimanyus/core/debug/debug_log.dart';

void main() {
  test('Integration: translate("hello", "en", "fa")', () async {
    print('[TEST] Test started');
    // Use the production repository and data source
    final dataSource = TranslationDataSourceImpl();
    print('[TEST] TranslationDataSourceImpl instantiated');
    final repository = TranslationRepository(dataSource);
    print('[TEST] TranslationRepository instantiated');

    const openRouterProxy = AiProvider(
      id: 'openrouter-proxy',
      name: 'OpenRouter Proxy',
      type: ProviderType.openrouter,
      baseUrl: 'https://router.bynara.id/v1',
      apiKey: 'REDACTED', // Replace with the real key from memory
      models: ['gpt-4o-mini'], // Use the first model from /v1/models
      selectedModel: 'gpt-4o-mini',
    );

    print('[TEST] Calling repository.translateChunk...');
    // Call the exact same method used by the UI
    final result = await repository.translateChunk(
      text: 'hello',
      sourceLanguage: 'en',
      targetLanguage: 'fa',
      profile: TranslationProfile.balanced,
      provider: openRouterProxy,
    );

    print('[TEST] Translation result: $result');
    dlog('TEST', 'Translation result: $result');
    
    // Should return "سلام"
    expect(result, isNotEmpty);
    expect(result, contains('سلام'));
  });
}