import 'package:flutter_test/flutter_test';
import 'package:project_hail_mary/features/providers/domain/services/community_catalog_service.dart';

void main() {
  group('CommunityCatalogService', () {
    final service = CommunityCatalogService();

    test('imports valid pack', () {
      final json = '''
      {
        "name": "Test Pack",
        "description": "A test pack",
        "author": "Test Author",
        "version": "1.0.0",
        "providers": [
          {
            "id": "test-provider",
            "name": "Test Provider",
            "type": "custom",
            "baseUrl": "https://api.test.com",
            "apiKey": "test-key",
            "selectedModel": "gpt-4",
            "models": ["gpt-4"],
            "isActive": true
          }
        ]
      }
      ''';

      final result = service.importPack(json);

      expect(result['success'], true);
      expect(result['name'], 'Test Pack');
      expect(result['count'], 1);
      expect(result['providers'], isA<List>());
    });

    test('imports pack with multiple providers', () {
      final json = '''
      {
        "name": "Multi Pack",
        "providers": [
          {"id": "p1", "name": "P1", "type": "openai", "baseUrl": "https://a.com"},
          {"id": "p2", "name": "P2", "type": "gemini", "baseUrl": "https://b.com"}
        ]
      }
      ''';

      final result = service.importPack(json);
      expect(result['success'], true);
      expect(result['count'], 2);
    });

    test('fails on invalid JSON', () {
      final result = service.importPack('not valid json');
      expect(result['success'], false);
    });

    test('fails on missing required fields', () {
      final json = '{"name": "Incomplete"}';
      final result = service.importPack(json);
      expect(result['success'], false);
    });

    test('exports providers to JSON', () {
      final providers = [
        {
          'id': 'test',
          'name': 'Test',
          'type': 'custom',
          'baseUrl': 'https://test.com',
        }
      ];

      final json = service.exportProviders(providers, name: 'Export Test');
      expect(json, contains('Export Test'));
      expect(json, contains('test'));
    });

    test('search packs returns filtered results', () async {
      // Search with empty query
      final results = await service.searchPacks('');
      expect(results, isA<List>());
    });
  });
}
