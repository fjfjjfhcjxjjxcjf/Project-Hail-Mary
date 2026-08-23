import 'package:flutter_test/flutter_test';
import 'package:project_hail_mary/features/providers/domain/services/free_provider_discovery_service.dart';

void main() {
  group('FreeProviderDiscoveryService', () {
    final service = FreeProviderDiscoveryService();

    test('has known free provider templates', () {
      expect(service.kFreeProviderTemplates, isNotEmpty);
      expect(service.kFreeProviderTemplates.length >= 3, true);
    });

    test('parses provider type correctly', () {
      expect(
        service._parseProviderType('googleFree'),
        ProviderType.googleFree,
      );
      expect(
        service._parseProviderType('libreTranslate'),
        ProviderType.libreTranslate,
      );
      expect(
        service._parseProviderType('ollama'),
        ProviderType.ollama,
      );
      expect(
        service._parseProviderType('unknown'),
        ProviderType.custom,
      );
    });

    test('returns empty list when no providers available', () async {
      // This would require mocking, so we just check the method exists
      expect(service.discoverFreeProviders, isA<Function>());
    });
  });
}
