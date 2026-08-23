import 'package:flutter_test/flutter_test';
import 'package:project_hail_mary/features/providers/domain/entities/provider_registry.dart';
import 'package:project_hail_mary/features/translation/domain/entities/ai_provider.dart';

void main() {
  group('ProviderRegistry', () {
    test('creates empty registry', () {
      final registry = ProviderRegistry(providers: []);
      expect(registry.providers, isEmpty);
      expect(registry.isValid, true);
    });

    test('creates registry with providers', () {
      final providers = [
        AiProvider(
          id: 'p1',
          name: 'Provider 1',
          type: ProviderType.openai,
          baseUrl: 'https://api.openai.com',
        ),
        AiProvider(
          id: 'p2',
          name: 'Provider 2',
          type: ProviderType.gemini,
          baseUrl: 'https://generativelanguage.googleapis.com',
        ),
      ];

      final registry = ProviderRegistry(providers: providers);
      expect(registry.providers.length, 2);
      expect(registry.isValid, true);
    });

    test('detects duplicate IDs as invalid', () {
      final providers = [
        AiProvider(
          id: 'same-id',
          name: 'P1',
          type: ProviderType.openai,
          baseUrl: 'https://a.com',
        ),
        AiProvider(
          id: 'same-id',
          name: 'P2',
          type: ProviderType.gemini,
          baseUrl: 'https://b.com',
        ),
      ];

      final registry = ProviderRegistry(providers: providers);
      expect(registry.isValid, false);
    });

    test('getProvider returns provider by ID', () {
      final provider = AiProvider(
        id: 'test-id',
        name: 'Test',
        type: ProviderType.openai,
        baseUrl: 'https://test.com',
      );

      final registry = ProviderRegistry(providers: [provider]);
      expect(registry.getProvider('test-id'), provider);
      expect(registry.getProvider('not-found'), isNull);
    });

    test('hasProvider returns correct value', () {
      final registry = ProviderRegistry(providers: [
        AiProvider(id: 'p1', name: 'P1', type: ProviderType.openai, baseUrl: 'https://a.com'),
      ]);

      expect(registry.hasProvider('p1'), true);
      expect(registry.hasProvider('p2'), false);
    });

    test('toList returns providers list', () {
      final providers = [
        AiProvider(id: 'p1', name: 'P1', type: ProviderType.openai, baseUrl: 'https://a.com'),
      ];
      final registry = ProviderRegistry(providers: providers);
      expect(registry.toList(), providers);
    });

    test('fromJson and toJson roundtrip', () {
      final original = ProviderRegistry(providers: [
        AiProvider(id: 'p1', name: 'Test', type: ProviderType.openai, baseUrl: 'https://test.com'),
      ]);

      final json = original.toJson();
      final restored = ProviderRegistry.fromJson(json);

      expect(restored.providers.length, 1);
      expect(restored.providers.first.id, 'p1');
    });
  });
}
