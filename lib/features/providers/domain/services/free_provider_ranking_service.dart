import 'package:logger/logger.dart';

import 'free_provider_discovery_service.dart';

/// Ranking criteria for providers
class RankingCriteria {
  final double healthWeight;
  final double speedWeight;
  final double reliabilityWeight;

  const RankingCriteria({
    this.healthWeight = 0.5,
    this.speedWeight = 0.3,
    this.reliabilityWeight = 0.2,
  });
}

/// Service for ranking free providers
class FreeProviderRankingService {
  final Logger _logger = Logger(printer: PrettyPrinter(methodCount: 0));

  /// Rank providers based on health, speed, and reliability
  List<Map<String, dynamic>> rankProviders(
    List<Map<String, dynamic>> testedProviders,
  ) {
    if (testedProviders.isEmpty) return [];

    final ranked = <Map<String, dynamic>>[];

    for (final entry in testedProviders) {
      final score = _calculateScore(entry);
      ranked.add({...entry, 'score': score});
    }

    // Sort by score descending
    ranked.sort(
      (a, b) => (b['score'] as double).compareTo(a['score'] as double),
    );

    // Assign ranks
    for (int i = 0; i < ranked.length; i++) {
      ranked[i]['rank'] = i + 1;
    }

    _logger.i('Ranked ${ranked.length} providers');
    return ranked;
  }

  double _calculateScore(Map<String, dynamic> entry) {
    final healthScore = entry['health'] as bool ? 1.0 : 0.0;

    // CRITICAL FIX: If health check failed (exception/crash), force score to 0
    // Even if responseTime is fast (e.g., 16ms for a connection refused),
    // a failed connection means the provider is offline/unhealthy
    if (healthScore == 0.0) {
      return 0.0;
    }

    final responseTime = entry['responseTime'] as int;
    final speedScore = _calculateSpeedScore(responseTime);
    final reliabilityScore = 0.8; // Default reliability

    final criteria = RankingCriteria();

    return (healthScore * criteria.healthWeight) +
        (speedScore * criteria.speedWeight) +
        (reliabilityScore * criteria.reliabilityWeight);
  }

  double _calculateSpeedScore(int responseTimeMs) {
    if (responseTimeMs <= 500) return 1.0;
    if (responseTimeMs <= 1000) return 0.9;
    if (responseTimeMs <= 2000) return 0.7;
    if (responseTimeMs <= 5000) return 0.5;
    return 0.2;
  }

  /// Get best provider from ranked list
  Map<String, dynamic>? getBestProvider(
    List<Map<String, dynamic>> rankedProviders,
  ) {
    if (rankedProviders.isEmpty) return null;
    return rankedProviders.first;
  }

  /// Get top N providers
  List<Map<String, dynamic>> getTopProviders(
    List<Map<String, dynamic>> rankedProviders,
    int n,
  ) {
    return rankedProviders.take(n).toList();
  }
}
