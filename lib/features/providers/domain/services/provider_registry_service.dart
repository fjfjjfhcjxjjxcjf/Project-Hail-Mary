import 'dart:async';
import 'dart:convert';

import 'package:logger/logger.dart';

import '../../../translation/domain/entities/ai_provider.dart';
import '../entities/provider_registry.dart';

/// Service for managing provider registry operations.
/// Handles validation, health checks, and registry updates.
class ProviderRegistryService {
  final Logger _logger = Logger(printer: PrettyPrinter(methodCount: 0));

  /// Validate provider configuration
  bool validateProvider(AiProvider provider) {
    if (provider.name.isEmpty) {
      _logger.w('Provider name is empty');
      return false;
    }

    if (provider.type == ProviderType.custom && provider.baseUrl.isEmpty) {
      _logger.w('Custom provider must have a baseUrl');
      return false;
    }

    // Validate URL format for custom providers
    if (provider.baseUrl.isNotEmpty) {
      try {
        final uri = Uri.parse(provider.baseUrl);
        if (uri.scheme.isEmpty || uri.host.isEmpty) {
          _logger.w('Invalid baseUrl format: ${provider.baseUrl}');
          return false;
        }
      } catch (e) {
        _logger.w('BaseUrl parse error: $e');
        return false;
      }
    }

    // Validate model name if specified
    if (provider.selectedModel.isNotEmpty &&
        !provider.models.contains(provider.selectedModel)) {
      _logger.w(
        'Selected model not in models list for provider ${provider.name}',
      );
      return false;
    }

    return true;
  }

  /// Check if provider is available (has API key or is free)
  bool isProviderAvailable(AiProvider provider) {
    // Free providers are always available
    if (provider.isFreeTier) return true;

    // Custom providers without API key are not available
    if (provider.type == ProviderType.custom && provider.apiKey.isEmpty) {
      return false;
    }

    // Other providers need API key
    return provider.apiKey.isNotEmpty;
  }

  /// Get available providers from registry
  List<AiProvider> getAvailableProviders(ProviderRegistry registry) {
    return registry.providers.where((p) => isProviderAvailable(p)).toList();
  }

  /// Add provider to registry with validation
  ProviderRegistry addProvider(ProviderRegistry registry, AiProvider provider) {
    if (!validateProvider(provider)) {
      throw Exception('Invalid provider configuration');
    }

    // Check for duplicate IDs
    if (registry.hasProvider(provider.id)) {
      throw Exception('Provider with ID ${provider.id} already exists');
    }

    _logger.i('Adding provider: ${provider.name} (${provider.type})');
    return ProviderRegistry(providers: [...registry.providers, provider]);
  }

  /// Update provider in registry
  ProviderRegistry updateProvider(
    ProviderRegistry registry,
    AiProvider provider,
  ) {
    if (!validateProvider(provider)) {
      throw Exception('Invalid provider configuration');
    }

    if (!registry.hasProvider(provider.id)) {
      throw Exception('Provider ${provider.id} not found');
    }

    _logger.i('Updating provider: ${provider.name} (${provider.type})');
    return ProviderRegistry(
      providers: registry.providers
          .map((p) => p.id == provider.id ? provider : p)
          .toList(),
    );
  }

  /// Remove provider from registry
  ProviderRegistry removeProvider(
    ProviderRegistry registry,
    String providerId,
  ) {
    if (!registry.hasProvider(providerId)) {
      throw Exception('Provider $providerId not found');
    }

    _logger.i('Removing provider: $providerId');
    return ProviderRegistry(
      providers: registry.providers.where((p) => p.id != providerId).toList(),
    );
  }

  /// Toggle provider active status
  ProviderRegistry toggleProviderActive(
    ProviderRegistry registry,
    String providerId,
  ) {
    final provider = registry.getProvider(providerId);
    if (provider == null) {
      throw Exception('Provider $providerId not found');
    }

    _logger.i(
      'Toggling provider ${provider.name} to active: ${!provider.isActive}',
    );
    final updated = provider.copyWith(isActive: !provider.isActive);
    return ProviderRegistry(
      providers: registry.providers
          .map((p) => p.id == providerId ? updated : p)
          .toList(),
    );
  }

  /// Update provider API key
  ProviderRegistry updateProviderApiKey(
    ProviderRegistry registry,
    String providerId,
    String apiKey,
  ) {
    final provider = registry.getProvider(providerId);
    if (provider == null) {
      throw Exception('Provider $providerId not found');
    }

    _logger.i('Updating API key for provider: ${provider.name}');
    final updated = provider.copyWith(apiKey: apiKey);
    return ProviderRegistry(
      providers: registry.providers
          .map((p) => p.id == providerId ? updated : p)
          .toList(),
    );
  }

  /// Update provider selected model
  ProviderRegistry updateProviderModel(
    ProviderRegistry registry,
    String providerId,
    String model,
  ) {
    final provider = registry.getProvider(providerId);
    if (provider == null) {
      throw Exception('Provider $providerId not found');
    }

    if (!provider.models.contains(model)) {
      throw Exception(
        'Model $model not available for provider ${provider.name}',
      );
    }

    _logger.i('Updating model for provider ${provider.name} to: $model');
    final updated = provider.copyWith(selectedModel: model);
    return ProviderRegistry(
      providers: registry.providers
          .map((p) => p.id == providerId ? updated : p)
          .toList(),
    );
  }

  /// Get provider statistics
  Map<String, dynamic> getRegistryStats(ProviderRegistry registry) {
    final total = registry.providers.length;
    final active = registry.providers.where((p) => p.isActive).length;
    final available = getAvailableProviders(registry).length;
    final freeProviders = registry.providers.where((p) => p.isFreeTier).length;
    final customProviders = registry.providers
        .where((p) => p.type == ProviderType.custom)
        .length;

    return {
      'total': total,
      'active': active,
      'available': available,
      'free': freeProviders,
      'custom': customProviders,
    };
  }
}
