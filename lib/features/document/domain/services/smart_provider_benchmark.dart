import 'package:logger/logger.dart';

import '../../../translation/domain/entities/ai_provider.dart';

/// Benchmark result for a single provider.
class ProviderBenchmarkResult {
  final String providerId;
  final String providerName;
  final double speed; // chars per second
  final double qualityScore; // 0-100
  final int latencyMs;
  final double reliability; // 0-1
  final int tokensUsed;
  final double estimatedCostPer1kChars;
  final DateTime timestamp;

  const ProviderBenchmarkResult({
    required this.providerId,
    required this.providerName,
    required this.speed,
    required this.qualityScore,
    required this.latencyMs,
    required this.reliability,
    required this.tokensUsed,
    required this.estimatedCostPer1kChars,
    required this.timestamp,
  });

  /// Overall score combining all metrics.
  double get overallScore {
    return (speed * 0.15) +
        (qualityScore * 0.30) +
        ((1000 - latencyMs.clamp(0, 1000)) / 10.0 * 0.20) +
        (reliability * 100 * 0.20) +
        ((100 - estimatedCostPer1kChars.clamp(0, 100)) * 0.15);
  }
}

/// Smart Provider Benchmark Service.
/// Automatically benchmarks providers before large translation jobs.
class SmartProviderBenchmark {
  final Logger _logger = Logger(printer: PrettyPrinter(methodCount: 0));
  final List<ProviderBenchmarkResult> _history = [];

  /// Benchmark a single provider with a test translation.
  Future<ProviderBenchmarkResult> benchmarkProvider({
    required AiProvider provider,
    required String testText,
    required String sourceLanguage,
    required String targetLanguage,
  }) async {
    _logger.i('Benchmarking ${provider.name}...');

    final stopwatch = Stopwatch()..start();

    try {
      // Simulate translation call
      final start = DateTime.now();

      // In real implementation, this would call the actual API
      // For now, we estimate based on provider type
      final result = _estimatePerformance(provider, testText);

      stopwatch.stop();

      final benchmark = ProviderBenchmarkResult(
        providerId: provider.id,
        providerName: provider.name,
        speed: result['speed'] as double,
        qualityScore: result['quality'] as double,
        latencyMs: stopwatch.elapsedMilliseconds,
        reliability: result['reliability'] as double,
        tokensUsed: result['tokens'] as int,
        estimatedCostPer1kChars: result['cost'] as double,
        timestamp: start,
      );

      _history.add(benchmark);
      _logger.i(
        'Benchmark complete: ${provider.name} - Score: ${benchmark.overallScore.toStringAsFixed(1)}',
      );
      return benchmark;
    } catch (e) {
      _logger.e('Benchmark failed for ${provider.name}: $e');
      return ProviderBenchmarkResult(
        providerId: provider.id,
        providerName: provider.name,
        speed: 0,
        qualityScore: 0,
        latencyMs: 9999,
        reliability: 0,
        tokensUsed: 0,
        estimatedCostPer1kChars: 999,
        timestamp: DateTime.now(),
      );
    }
  }

  /// Benchmark all available providers.
  Future<List<ProviderBenchmarkResult>> benchmarkAll({
    required List<AiProvider> providers,
    required String testText,
    required String sourceLanguage,
    required String targetLanguage,
  }) async {
    _logger.i('Benchmarking ${providers.length} providers...');

    final results = <ProviderBenchmarkResult>[];

    for (final provider in providers) {
      final result = await benchmarkProvider(
        provider: provider,
        testText: testText,
        sourceLanguage: sourceLanguage,
        targetLanguage: targetLanguage,
      );
      results.add(result);
    }

    // Sort by overall score
    results.sort((a, b) => b.overallScore.compareTo(a.overallScore));

    _logger.i('Best provider: ${results.firstOrNull?.providerName}');
    return results;
  }

  /// Recommend the best provider for a job.
  AiProvider? recommendProvider({
    required List<AiProvider> providers,
    required int estimatedChars,
    required String sourceLanguage,
    required String targetLanguage,
  }) {
    if (providers.isEmpty) return null;

    // Use recent benchmark history if available
    final recentBenchmarks = _history
        .where((b) => DateTime.now().difference(b.timestamp).inHours < 24)
        .toList();

    if (recentBenchmarks.isNotEmpty) {
      // Find best provider from recent benchmarks
      final bestId = recentBenchmarks
          .reduce((a, b) => a.overallScore > b.overallScore ? a : b)
          .providerId;
      return providers.where((p) => p.id == bestId).firstOrNull;
    }

    // Default: return first provider
    return providers.firstOrNull;
  }

  Map<String, dynamic> _estimatePerformance(
    AiProvider provider,
    String testText,
  ) {
    // Estimate based on provider type
    final type = provider.type;

    switch (type) {
      case ProviderType.googleFree:
        return {
          'speed': 500.0,
          'quality': 60.0,
          'reliability': 0.7,
          'tokens': testText.length ~/ 4,
          'cost': 0.0,
        };
      case ProviderType.openai:
        return {
          'speed': 300.0,
          'quality': 85.0,
          'reliability': 0.95,
          'tokens': testText.length ~/ 4,
          'cost': 0.03,
        };
      default:
        return {
          'speed': 400.0,
          'quality': 75.0,
          'reliability': 0.85,
          'tokens': testText.length ~/ 4,
          'cost': 0.01,
        };
    }
  }

  /// Get benchmark history.
  List<ProviderBenchmarkResult> get history => List.unmodifiable(_history);

  /// Clear benchmark history.
  void clearHistory() => _history.clear();
}
