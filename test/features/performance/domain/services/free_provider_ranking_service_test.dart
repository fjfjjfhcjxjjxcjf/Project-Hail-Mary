import 'package:flutter_test/flutter_test';
import 'package:project_hail_mary/features/performance/domain/services/free_provider_ranking_service.dart';

void main() {
  group('FreeProviderRankingService', () {
    final service = FreeProviderRankingService();

    test('ranks providers by score', () {
      final providers = [
        {
          'provider': {'id': 'p1', 'name': 'Fast'},
          'health': true,
          'responseTime': 100,
        },
        {
          'provider': {'id': 'p2', 'name': 'Slow'},
          'health': true,
          'responseTime': 3000,
        },
        {
          'provider': {'id': 'p3', 'name': 'Unhealthy'},
          'health': false,
          'responseTime': 0,
        },
      ];

      final ranked = service.rankProviders(providers);
      
      expect(ranked.length, 3);
      // Fast should be ranked first (lowest response time)
      expect(ranked.first['provider']['name'], 'Fast');
    });

    test('returns empty list for empty input', () {
      final ranked = service.rankProviders([]);
      expect(ranked, isEmpty);
    });

    test('gets best provider', () {
      final providers = [
        {'provider': {'id': 'p1'}, 'score': 0.9},
        {'provider': {'id': 'p2'}, 'score': 0.7},
      ];

      final best = service.getBestProvider(providers);
      expect(best?['provider']['id'], 'p1');
    });

    test('gets top N providers', () {
      final providers = List.generate(5, (i) => {
        'provider': {'id': 'p$i'},
        'score': 1.0 - i * 0.1,
      });

      final top3 = service.getTopProviders(providers, 3);
      expect(top3.length, 3);
    });
  });
}
