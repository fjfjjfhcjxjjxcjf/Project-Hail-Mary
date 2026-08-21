import 'package:dio/dio.dart';
import 'package:logger/logger.dart';
import '../../../../translation/domain/entities/ai_provider.dart';
import '../../../../translation/data/sources/provider_data_source.dart';

/// Service for discovering AI models from providers.
/// Handles fetching model lists, parsing responses, and caching results.
class ModelDiscoveryService {
  final Logger _logger = Logger(printer: PrettyPrinter(methodCount: 0));
  final ProviderDataSource _dataSource;

  ModelDiscoveryService(this._dataSource);

  /// Cache for discovered models to avoid repeated API calls
  final Map<String, List<String>> _modelCache = {};
  final Map<String, DateTime> _cacheTimestamps = {};
  static const Duration _cacheValidity = Duration(minutes: 30);

  /// Discover models for a provider
  Future<List<String>> discoverModels(AiProvider provider) async {
    // Check cache first
    if (_isCacheValid(provider.id)) {
      return _modelCache[provider.id] ?? [];
    }

    try {
      _logger.i('Discovering models for: ${provider.name} (${provider.type})');
      
      final models = await _dataSource.fetchModels(provider);
      
      // Cache the result
      _modelCache[provider.id] = models;
      _cacheTimestamps[provider.id] = DateTime.now();
      
      _logger.i('Discovered ${models.length} models for ${provider.name}');
      return models;
    } catch (e) {
      _logger.e('Failed to discover models for ${provider.name}: $e');
      // Return cached models if available
      return _modelCache[provider.id] ?? [];
    }
  }

  /// Check if cache is still valid
  bool _isCacheValid(String providerId) {
    final cachedAt = _cacheTimestamps[providerId];
    if (cachedAt == null) return false;
    return DateTime.now().difference(cachedAt) < _cacheValidity;
  }

  /// Clear cache for a specific provider
  void clearCache(String providerId) {
    _modelCache.remove(providerId);
    _cacheTimestamps.remove(providerId);
  }

  /// Clear all caches
  void clearAllCaches() {
    _modelCache.clear();
    _cacheTimestamps.clear();
  }

  /// Get cached models without making a new request
  List<String>? getCachedModels(String providerId) {
    return _modelCache[providerId];
  }

  /// Get discovery status for a provider
  DiscoveryStatus getStatus(String providerId) {
    if (_cacheTimestamps[providerId] == null) {
      return DiscoveryStatus.notStarted;
    }
    if (_modelCache[providerId] == null) {
      return DiscoveryStatus.failed;
    }
    return DiscoveryStatus.success;
  }
}

/// Status of model discovery
enum DiscoveryStatus {
  notStarted,
  discovering,
  success,
  failed,
}

/// Result of model discovery
class ModelDiscoveryResult {
  final String providerId;
  final String providerName;
  final List<String> models;
  final DiscoveryStatus status;
  final String? errorMessage;
  final DateTime discoveredAt;

  const ModelDiscoveryResult({
    required this.providerId,
    required this.providerName,
    required this.models,
    required this.status,
    this.errorMessage,
    required this.discoveredAt,
  });

  bool get isSuccess => status == DiscoveryStatus.success;
  bool get isEmpty => models.isEmpty;
}
