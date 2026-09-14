import 'dart:async';

import 'package:logger/logger.dart';

import '../entities/ai_provider.dart';
import 'provider_health_service.dart';
import '../../data/sources/provider_data_source.dart';
import 'profile_engine.dart';

/// Handles provider reliability: fallback, retry, and health detection.
class ProviderReliabilityService {
  final Logger _logger = Logger(printer: PrettyPrinter(methodCount: 0));
  final ProviderDataSource _dataSource;
  final ProviderHealthService _healthService;

  ProviderReliabilityService(this._dataSource, this._healthService);

  /// Translate with automatic fallback and retry.
  Future<String> translateWithFallback({
    required String text,
    required String sourceLang,
    required String targetLang,
    required AiProvider primaryProvider,
    List<AiProvider> fallbackProviders = const [],
    int maxRetries = 2,
  }) async {
    // Try primary provider first
    try {
      final result = await _translateWithRetry(
        text: text,
        sourceLang: sourceLang,
        targetLang: targetLang,
        provider: primaryProvider,
        maxRetries: maxRetries,
      );
      _healthService.recordSuccess(primaryProvider.id);
      return result;
    } catch (e) {
      _healthService.recordFailure(primaryProvider.id, e.toString());
      _logger.w('Primary provider ${primaryProvider.name} failed: $e');
    }

    // Try fallback providers
    for (final fallback in fallbackProviders) {
      if (!_healthService.isAvailable(fallback.id)) {
        _logger.d('Skipping unhealthy fallback: ${fallback.name}');
        continue;
      }

      try {
        final result = await _translateWithRetry(
          text: text,
          sourceLang: sourceLang,
          targetLang: targetLang,
          provider: fallback,
          maxRetries: 1,
        );
        _healthService.recordSuccess(fallback.id);
        _logger.i('Fallback provider ${fallback.name} succeeded');
        return result;
      } catch (e) {
        _healthService.recordFailure(fallback.id, e.toString());
        _logger.w('Fallback provider ${fallback.name} failed: $e');
      }
    }

    throw Exception(
      'All providers failed. Please check your API keys and try again.',
    );
  }

  /// Translate with retry logic.
  Future<String> _translateWithRetry({
    required String text,
    required String sourceLang,
    required String targetLang,
    required AiProvider provider,
    required int maxRetries,
  }) async {
    for (int attempt = 1; attempt <= maxRetries; attempt++) {
      try {
        final stopwatch = Stopwatch()..start();
        final result = await _dataSource.translate(
          text: text,
          sourceLang: sourceLang,
          targetLang: targetLang,
          provider: provider,
          profile: const TranslationProfileConfig(
            id: 'default',
            name: 'Default',
            description: 'Default translation profile',
            systemPrompt: '',
          ),
        );
        stopwatch.stop();
        _logger.d(
          'Provider ${provider.name} translated in ${stopwatch.elapsedMilliseconds}ms',
        );
        return result;
      } catch (e) {
        if (attempt == maxRetries) rethrow;

        // Exponential backoff
        final delay = Duration(seconds: attempt * 2);
        _logger.d(
          'Provider ${provider.name} attempt $attempt failed, retrying in ${delay.inSeconds}s...',
        );
        await Future.delayed(delay);
      }
    }

    throw Exception('Provider failed after $maxRetries attempts');
  }

  /// Check if a provider is healthy.
  Future<bool> checkHealth(AiProvider provider) async {
    try {
      final result = await _dataSource.testConnection(provider);
      if (result.success) {
        _healthService.recordSuccess(provider.id);
        return true;
      } else {
        _healthService.recordFailure(provider.id, result.errorMessage);
        return false;
      }
    } catch (e) {
      _healthService.recordFailure(provider.id, e.toString());
      return false;
    }
  }
}
