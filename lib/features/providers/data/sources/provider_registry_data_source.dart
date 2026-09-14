import 'package:hive_flutter/hive_flutter.dart';

import '../../../translation/domain/entities/ai_provider.dart';
import '../../domain/entities/provider_registry.dart';

import 'package:path_provider/path_provider.dart';

/// Data source for persisting provider registry to Hive.
class ProviderRegistryDataSource {
  static const String _boxName = 'provider_registry';

  late Box<String> _box;

  /// Initialize the data source
  Future<void> init() async {
    final appDir = await getApplicationDocumentsDirectory();
    await Hive.initFlutter(appDir.path);
    _box = await Hive.openBox<String>(_boxName);
  }

  /// Load the provider registry from storage
  ProviderRegistry load() {
    final providers = <AiProvider>[];

    for (final key in _box.keys) {
      final json = _box.get(key);
      if (json != null) {
        try {
          final provider = AiProvider.fromJson(_convertToJsonMap(json));
          providers.add(provider);
        } catch (e) {
          print('[ProviderRegistryDataSource] Error loading provider $key: $e');
        }
      }
    }

    return ProviderRegistry(providers: providers);
  }

  /// Save the provider registry to storage
  Future<void> save(ProviderRegistry registry) async {
    // Clear existing data
    await _box.clear();

    // Save all providers
    for (final provider in registry.providers) {
      await _box.put(provider.id, _toJsonString(provider.toJson()));
    }
  }

  /// Add a single provider
  Future<void> addProvider(AiProvider provider) async {
    await _box.put(provider.id, _toJsonString(provider.toJson()));
  }

  /// Update a single provider
  Future<void> updateProvider(AiProvider provider) async {
    await _box.put(provider.id, _toJsonString(provider.toJson()));
  }

  /// Remove a single provider
  Future<void> removeProvider(String providerId) async {
    await _box.delete(providerId);
  }

  /// Clear all providers
  Future<void> clearAll() async {
    await _box.clear();
  }

  /// Convert dynamic JSON to Map<String, dynamic>
  Map<String, dynamic> _convertToJsonMap(dynamic json) {
    if (json is Map) {
      return json.map((key, value) => MapEntry(key.toString(), value));
    }
    return {};
  }

  /// Convert Map to JSON string
  String _toJsonString(Map<String, dynamic> json) {
    return json.entries
        .map((e) => '"${e.key}":${_toJsonValue(e.value)}')
        .join(',');
  }

  /// Convert value to JSON representation
  String _toJsonValue(dynamic value) {
    if (value == null) return 'null';
    if (value is String) return '"$value"';
    if (value is num) return value.toString();
    if (value is bool) return value ? 'true' : 'false';
    if (value is List) {
      final items = value.map((v) => _toJsonValue(v)).join(',');
      return '[$items]';
    }
    if (value is Map) {
      final entries = value.entries
          .map((e) => '"${e.key}":${_toJsonValue(e.value)}')
          .join(',');
      return '{$entries}';
    }
    return '"$value"';
  }
}
