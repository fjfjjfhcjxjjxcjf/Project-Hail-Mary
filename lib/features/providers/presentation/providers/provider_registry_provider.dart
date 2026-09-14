import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../../translation/domain/entities/ai_provider.dart';
import '../../domain/entities/provider_registry.dart';
import '../../domain/services/provider_registry_service.dart';
import '../../data/sources/provider_registry_data_source.dart';

const _uuid = Uuid();

/// Provider for managing the provider registry.
/// Combines the registry service with data source for persistence.
class ProviderRegistryNotifier extends StateNotifier<ProviderRegistry> {
  final ProviderRegistryService _service = ProviderRegistryService();
  final ProviderRegistryDataSource _dataSource = ProviderRegistryDataSource();

  ProviderRegistryNotifier() : super(ProviderRegistry(providers: [])) {
    load();
  }

  /// Load providers from data source
  Future<void> load() async {
    try {
      final registry = _dataSource.load();
      state = registry;
    } catch (e) {
      print('[ProviderRegistryNotifier] Error loading providers: $e');
      state = ProviderRegistry(providers: []);
    }
  }

  /// Save current state to data source
  Future<void> _save() async {
    try {
      await _dataSource.save(state);
    } catch (e) {
      print('[ProviderRegistryNotifier] Error saving providers: $e');
    }
  }

  /// Add a new provider
  Future<void> addProvider(AiProvider provider) async {
    try {
      final updated = _service.addProvider(state, provider);
      state = updated;
      await _save();
    } catch (e) {
      rethrow;
    }
  }

  /// Update an existing provider
  Future<void> updateProvider(AiProvider provider) async {
    try {
      final updated = _service.updateProvider(state, provider);
      state = updated;
      await _save();
    } catch (e) {
      rethrow;
    }
  }

  /// Remove a provider
  Future<void> removeProvider(String providerId) async {
    try {
      final updated = _service.removeProvider(state, providerId);
      state = updated;
      await _save();
    } catch (e) {
      rethrow;
    }
  }

  /// Toggle provider active status
  Future<void> toggleProviderActive(String providerId) async {
    try {
      final updated = _service.toggleProviderActive(state, providerId);
      state = updated;
      await _save();
    } catch (e) {
      rethrow;
    }
  }

  /// Update provider API key
  Future<void> updateProviderApiKey(String providerId, String apiKey) async {
    try {
      final updated = _service.updateProviderApiKey(state, providerId, apiKey);
      state = updated;
      await _save();
    } catch (e) {
      rethrow;
    }
  }

  /// Update provider selected model
  Future<void> updateProviderModel(String providerId, String model) async {
    try {
      final updated = _service.updateProviderModel(state, providerId, model);
      state = updated;
      await _save();
    } catch (e) {
      rethrow;
    }
  }

  /// Get available providers
  List<AiProvider> get availableProviders =>
      _service.getAvailableProviders(state);

  /// Get registry statistics
  Map<String, dynamic> get stats => _service.getRegistryStats(state);

  /// Get provider by ID
  AiProvider? getProvider(String id) => state.getProvider(id);

  /// Check if provider exists
  bool hasProvider(String id) => state.hasProvider(id);
}

/// Riverpod provider for the provider registry
final providerRegistryProvider =
    StateNotifierProvider<ProviderRegistryNotifier, ProviderRegistry>((ref) {
      return ProviderRegistryNotifier();
    });

/// Provider for getting available providers
final availableProvidersProvider = Provider<List<AiProvider>>((ref) {
  final registry = ref.watch(providerRegistryProvider);
  final service = ProviderRegistryService();
  return service.getAvailableProviders(registry);
});

/// Provider for registry statistics
final registryStatsProvider = Provider<Map<String, dynamic>>((ref) {
  final registry = ref.watch(providerRegistryProvider);
  final service = ProviderRegistryService();
  return service.getRegistryStats(registry);
});
