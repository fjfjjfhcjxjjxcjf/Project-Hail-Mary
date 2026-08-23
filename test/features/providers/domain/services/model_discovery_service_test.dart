import 'package:flutter_test/flutter_test';
import 'package:project_hail_mary/features/providers/domain/services/model_discovery_service.dart';

void main() {
  group('ModelDiscoveryService', () {
    test('creates service instance', () {
      final service = ModelDiscoveryService(MockProviderDataSource());
      expect(service, isNotNull);
    });

    test('cache is initially empty', () {
      final service = ModelDiscoveryService(MockProviderDataSource());
      expect(service.getCachedModels('test'), isNull);
    });

    test('clears all caches', () {
      final service = ModelDiscoveryService(MockProviderDataSource());
      service.clearAllCaches();
      expect(service.getCachedModels('test'), isNull);
    });
  });
}
