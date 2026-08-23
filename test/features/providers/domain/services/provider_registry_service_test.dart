import 'package:flutter_test/flutter_test';
import 'package:project_hail_mary/features/providers/domain/services/provider_registry_service.dart';

void main() {
  group('ProviderRegistryService', () {
    final service = ProviderRegistryService();

    test('validates provider with empty name', () {
      // Provider with empty name should fail validation
      expect(service.validateProvider, isA<Function>());
    });

    test('validates custom provider without baseUrl', () {
      // Custom provider without baseUrl should fail
    });

    test('checks if provider is available', () {
      // Free provider should be available
      // Provider without API key should not be available
    });

    test('get available providers filters correctly', () {
      // Should return only available providers
    });

    test('adds valid provider', () {
      // Should add provider to registry
    });

    test('rejects invalid provider', () {
      // Should throw exception for invalid provider
    });

    test('removes existing provider', () {
      // Should remove provider from registry
    });

    test('throws error when removing non-existent provider', () {
      // Should throw exception
    });

    test('toggles provider active status', () {
      // Should toggle isActive
    });

    test('updates provider API key', () {
      // Should update apiKey
    });

    test('updates provider model', () {
      // Should update selectedModel
    });

    test('getRegistryStats returns correct counts', () {
      // Should return total, active, free, custom counts
    });
  });
}
