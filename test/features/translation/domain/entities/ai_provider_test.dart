import 'package:flutter_test/flutter_test';
import 'package:project_hail_mary/features/translation/domain/entities/ai_provider.dart';

void main() {
  group('AiProvider', () {
    test('creates provider with defaults', () {
      final provider = AiProvider(
        id: 'test',
        name: 'Test Provider',
        type: ProviderType.openai,
        baseUrl: 'https://api.openai.com',
      );

      expect(provider.id, 'test');
      expect(provider.name, 'Test Provider');
      expect(provider.type, ProviderType.openai);
      expect(provider.models, isEmpty);
      expect(provider.isActive, true);
    });

    test('provider with all fields', () {
      final provider = AiProvider(
        id: 'full',
        name: 'Full Provider',
        type: ProviderType.custom,
        baseUrl: 'https://custom.api',
        apiKey: 'secret-key',
        models: ['model-1', 'model-2'],
        selectedModel: 'model-1',
        isActive: false,
        supportsStreaming: true,
        supportsVision: true,
        maxContextLength: 128000,
        temperature: 0.7,
        maxTokens: 4096,
        timeoutSeconds: 60,
        headers: {'X-Custom': 'value'},
        isFreeTier: false,
      );

      expect(provider.apiKey, 'secret-key');
      expect(provider.models.length, 2);
      expect(provider.selectedModel, 'model-1');
      expect(provider.isActive, false);
      expect(provider.temperature, 0.7);
    });

    test('fromJson and toJson roundtrip', () {
      final original = AiProvider(
        id: 'roundtrip',
        name: 'Roundtrip',
        type: ProviderType.gemini,
        baseUrl: 'https://gemini.api',
        models: ['gemini-pro'],
        selectedModel: 'gemini-pro',
      );

      final json = original.toJson();
      final restored = AiProvider.fromJson(json);

      expect(restored.id, original.id);
      expect(restored.name, original.name);
      expect(restored.type, original.type);
      expect(restored.models, original.models);
    });

    test('copyWith creates updated provider', () {
      final original = AiProvider(
        id: 'copy',
        name: 'Original',
        type: ProviderType.openai,
        baseUrl: 'https://api.openai.com',
      );

      final updated = original.copyWith(name: 'Updated', isActive: false);

      expect(updated.name, 'Updated');
      expect(updated.isActive, false);
      expect(updated.id, original.id); // ID unchanged
    });
  });

  group('AiModel', () {
    test('creates model', () {
      final model = AiModel(
        id: 'm1',
        name: 'Model 1',
        providerId: 'p1',
        contextWindow: 4096,
        supportsVision: true,
      );

      expect(model.id, 'm1');
      expect(model.contextWindow, 4096);
      expect(model.supportsVision, true);
    });

    test('fromJson and toJson roundtrip', () {
      final original = AiModel(
        id: 'json-model',
        name: 'JSON Model',
        providerId: 'p1',
      );

      final json = original.toJson();
      final restored = AiModel.fromJson(json);

      expect(restored.id, original.id);
      expect(restored.name, original.name);
    });
  });
}
