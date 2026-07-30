import 'package:hive/hive.dart';
import 'package:holkimanyus/core/storage/local_storage_service.dart';
import 'package:holkimanyus/features/translation/domain/entities/ai_provider.dart';

void main() async {
  Hive.init('/data/data/com.termux/files/home/doclingo/hive');
  final storage = LocalStorageService();
  await storage.init();

  // Clear the providers box
  final box = await Hive.openBox<Map>('providers');
  await box.clear();
  print('Cleared Hive providers box');

  // Add a custom provider
  final customProvider = AiProvider(
    id: 'custom-test',
    name: 'My OpenRouter',
    type: ProviderType.custom,
    baseUrl: 'https://openrouter.ai/api/v1',
    apiKey: 'test-key',
    selectedModel: 'openai/gpt-4o-mini',
  );

  await storage.saveProvider(customProvider);
  print('Saved custom provider');

  // Load providers
  final providers = storage.getProviders();
  print('Loaded ${providers.length} providers:');
  for (final p in providers) {
    print('  - ${p.id} (${p.name}): ${p.type}');
  }
}