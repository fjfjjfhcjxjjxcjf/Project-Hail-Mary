import 'package:dio/dio.dart';
import 'package:logger/logger.dart';
import 'package:holkimanyus/features/translation/domain/entities/ai_provider.dart';
import 'package:holkimanyus/features/translation/data/sources/provider_data_source.dart';

final logger = Logger(printer: PrettyPrinter(methodCount: 0));

void main() async {
  // Official OpenRouter
  final officialProvider = AiProvider(
    id: 'official-openrouter',
    name: 'Official OpenRouter',
    type: ProviderType.openrouter,
    baseUrl: '', // Ignored for official providers
    apiKey: '<API_KEY>', // Replace with real key
    selectedModel: 'openai/gpt-4o-mini',
  );

  // Custom OpenRouter (identical settings)
  final customProvider = AiProvider(
    id: 'custom-openrouter',
    name: 'Custom OpenRouter',
    type: ProviderType.custom,
    baseUrl: 'https://openrouter.ai/api/v1', // Same as defaultEndpoint
    apiKey: '<API_KEY>', // Replace with real key
    selectedModel: 'openai/gpt-4o-mini',
  );

  final dataSource = ProviderDataSourceImpl();

  logger.i('Testing Official OpenRouter...');
  try {
    final result = await dataSource.translate(
      text: 'Hello, world!',
      sourceLang: 'en',
      targetLang: 'es',
      provider: officialProvider,
    );
    logger.i('Official OpenRouter Success: $result');
  } catch (e) {
    logger.e('Official OpenRouter Error: $e');
  }

  logger.i('Testing Custom OpenRouter...');
  try {
    final result = await dataSource.translate(
      text: 'Hello, world!',
      sourceLang: 'en',
      targetLang: 'es',
      provider: customProvider,
    );
    logger.i('Custom OpenRouter Success: $result');
  } catch (e) {
    logger.e('Custom OpenRouter Error: $e');
  }
}