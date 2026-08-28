import 'dart:io';
import 'package:dio/dio.dart';
import 'package:logger/logger.dart';
import '../../../translation/domain/entities/ai_provider.dart';

/// Health check result for a provider
class ProviderHealthCheck {
  final String providerId;
  final String providerName;
  final bool isHealthy;
  final Duration responseTime;
  final String? errorMessage;
  final DateTime checkedAt;

  const ProviderHealthCheck({
    required this.providerId,
    required this.providerName,
    required this.isHealthy,
    required this.responseTime,
    this.errorMessage,
    required this.checkedAt,
  });

  bool get isSuccess => isHealthy && responseTime < const Duration(seconds: 5);
  bool get isSlow => responseTime > const Duration(seconds: 2);
}

/// Service for discovering and testing free AI providers
class FreeProviderDiscoveryService {
  final Logger _logger = Logger(printer: PrettyPrinter(methodCount: 0));
  final Dio _dio = Dio();

  /// Known free providers to test
  static final List<Map<String, dynamic>> kFreeProviderTemplates = [
    {
      'id': 'google-free',
      'name': 'Google Translate (Free)',
      'type': 'googleFree',
      'baseUrl': 'https://translate.googleapis.com',
      'isFreeTier': true,
      'testEndpoint': '/translate_a/single',
    },
    {
      'id': 'libretranslate-public',
      'name': 'LibreTranslate (Public)',
      'type': 'libreTranslate',
      'baseUrl': 'https://libretranslate.com',
      'isFreeTier': true,
      'testEndpoint': '/translate',
    },
    {
      'id': 'huggingface-free',
      'name': 'Hugging Face (Free)',
      'type': 'custom',
      'baseUrl': 'https://api-inference.huggingface.co/models',
      'isFreeTier': true,
      'testEndpoint': '/health',
    },
    {
      'id': 'ollama-local',
      'name': 'Ollama (Local)',
      'type': 'ollama',
      'baseUrl': _adjustLocalhostUrl('http://localhost:11434'),
      'isFreeTier': true,
      'testEndpoint': '/api/tags',
    },
    {
      'id': 'lmstudio-local',
      'name': 'LM Studio (Local)',
      'type': 'lmStudio',
      'baseUrl': _adjustLocalhostUrl('http://localhost:1234'),
      'isFreeTier': true,
      'testEndpoint': '/v1/models',
    },
  ];

  /// Health check a provider
  Future<ProviderHealthCheck> healthCheck(AiProvider provider) async {
    final stopwatch = Stopwatch()..start();
    
    try {
      String endpoint;
      switch (provider.type) {
        case ProviderType.googleFree:
          endpoint = '/translate_a/single?client=gtx&sl=en&tl=fa&tq=TEST';
          break;
        case ProviderType.libreTranslate:
          endpoint = '/translate';
          break;
        case ProviderType.ollama:
        case ProviderType.lmStudio:
          endpoint = '/api/tags';
          break;
        default:
          endpoint = '/health';
      }

      final response = await _dio.get(
        '${provider.baseUrl}$endpoint',
        options: Options(
          connectTimeout: const Duration(seconds: 5),
          receiveTimeout: const Duration(seconds: 5),
        ),
      );

      stopwatch.stop();
      
      _logger.i('Health check passed for ${provider.name} (${stopwatch.elapsedMilliseconds}ms)');
      
      return ProviderHealthCheck(
        providerId: provider.id,
        providerName: provider.name,
        isHealthy: response.statusCode == 200,
        responseTime: stopwatch.elapsed,
        checkedAt: DateTime.now(),
      );
    } catch (e) {
      stopwatch.stop();
      _logger.e('Health check failed for ${provider.name}: $e');
      
      return ProviderHealthCheck(
        providerId: provider.id,
        providerName: provider.name,
        isHealthy: false,
        responseTime: stopwatch.elapsed,
        errorMessage: e.toString(),
        checkedAt: DateTime.now(),
      );
    }
  }

  /// Test a list of providers
  Future<List<ProviderHealthCheck>> testProviders(List<AiProvider> providers) async {
    final results = <ProviderHealthCheck>[];
    
    for (final provider in providers) {
      if (!provider.isFreeTier && provider.apiKey.isEmpty) continue;
      
      final result = await healthCheck(provider);
      results.add(result);
    }
    
    return results;
  }

  /// Discover available free providers
  Future<List<AiProvider>> discoverFreeProviders() async {
    final discovered = <AiProvider>[];
    
    for (final template in kFreeProviderTemplates) {
      final provider = AiProvider(
        id: template['id'] as String,
        name: template['name'] as String,
        type: _parseProviderType(template['type'] as String),
        baseUrl: template['baseUrl'] as String,
        isFreeTier: true,
        supportsStreaming: false,
        maxContextLength: 4096,
      );
      
      final health = await healthCheck(provider);
      
      if (health.isHealthy) {
        discovered.add(provider);
        _logger.i('Discovered working free provider: ${provider.name}');
      } else {
        _logger.w('Free provider not available: ${provider.name} (${health.errorMessage})');
      }
    }
    
    return discovered;
  }

  ProviderType _parseProviderType(String type) {
    switch (type) {
      case 'googleFree':
        return ProviderType.googleFree;
      case 'libreTranslate':
        return ProviderType.libreTranslate;
      case 'ollama':
        return ProviderType.ollama;
      case 'lmStudio':
        return ProviderType.lmStudio;
      default:
        return ProviderType.custom;
    }
  }

  /// Fix localhost URL for Android - maps 127.0.0.1/localhost to 10.0.2.2
  /// on Android emulator to reach the host machine
  static String _adjustLocalhostUrl(String url) {
    if (Platform.isAndroid) {
      return url
          .replaceAll('http://localhost', 'http://10.0.2.2')
          .replaceAll('http://127.0.0.1', 'http://10.0.2.2');
    }
    return url;
  }

  /// Get recommended free provider based on health checks
  Future<AiProvider?> getRecommendedFreeProvider() async {
    final providers = await discoverFreeProviders();
    
    if (providers.isEmpty) {
      _logger.w('No free providers available');
      return null;
    }
    
    // Return the first healthy provider (sorted by response time would be better)
    return providers.first;
  }

  /// Get all tested providers with their status
  Future<List<Map<String, dynamic>>> getProviderStatuses(List<AiProvider> providers) async {
    final results = <Map<String, dynamic>>[];
    
    for (final provider in providers.where((p) => p.isFreeTier || p.apiKey.isNotEmpty)) {
      final health = await healthCheck(provider);
      results.add({
        'provider': provider,
        'health': health.isHealthy,
        'responseTime': health.responseTime.inMilliseconds,
        'errorMessage': health.errorMessage,
      });
    }
    
    return results;
  }
}
