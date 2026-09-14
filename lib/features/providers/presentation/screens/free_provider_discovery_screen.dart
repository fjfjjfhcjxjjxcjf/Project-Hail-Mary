import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../translation/domain/entities/ai_provider.dart';
import '../../../translation/presentation/providers/ai_providers_provider.dart';
import '../../domain/services/free_provider_discovery_service.dart';
import '../../domain/services/free_provider_ranking_service.dart';
import '../providers/provider_registry_provider.dart';

/// Free Provider Discovery Screen
class FreeProviderDiscoveryScreen extends ConsumerStatefulWidget {
  const FreeProviderDiscoveryScreen({super.key});

  @override
  ConsumerState<FreeProviderDiscoveryScreen> createState() =>
      _FreeProviderDiscoveryScreenState();
}

class _FreeProviderDiscoveryScreenState
    extends ConsumerState<FreeProviderDiscoveryScreen> {
  final FreeProviderDiscoveryService _discoveryService =
      FreeProviderDiscoveryService();
  final FreeProviderRankingService _rankingService =
      FreeProviderRankingService();

  List<Map<String, dynamic>> _testedProviders = [];
  List<Map<String, dynamic>> _rankedProviders = [];
  bool _isDiscovering = false;
  String? _bestProviderId;
  int _testedCount = 0;
  int _healthyCount = 0;

  @override
  void initState() {
    super.initState();
    _discoverFreeProviders();
  }

  Future<void> _discoverFreeProviders() async {
    setState(() {
      _isDiscovering = true;
      _testedProviders = [];
      _rankedProviders = [];
      _testedCount = 0;
      _healthyCount = 0;
    });

    // Get all free-tier providers from registry
    final registry = ref.read(providerRegistryProvider);
    final freeProviders = registry.providers
        .where((p) => p.isFreeTier)
        .toList();

    // Also test known templates
    final templates = FreeProviderDiscoveryService.kFreeProviderTemplates.map((
      t,
    ) {
      return AiProvider(
        id: t['id'] as String,
        name: t['name'] as String,
        type: _parseType(t['type'] as String),
        baseUrl: t['baseUrl'] as String,
        isFreeTier: true,
      );
    }).toList();

    final allProviders = [
      ...freeProviders,
      ...templates,
    ].where((p) => !registry.hasProvider(p.id)).toList();

    _testedCount = allProviders.length;

    for (int i = 0; i < allProviders.length; i++) {
      if (!mounted) return;

      setState(() {
        _isDiscovering = true;
      });

      try {
        final health = await _discoveryService.healthCheck(allProviders[i]);

        if (mounted) {
          setState(() {
            if (health.isHealthy) _healthyCount++;
            _testedProviders.add({
              'provider': allProviders[i],
              'health': health.isHealthy,
              'responseTime': health.responseTime.inMilliseconds,
              'errorMessage': health.errorMessage,
            });
          });
        }
      } catch (e) {
        if (mounted) {
          setState(() {
            _testedProviders.add({
              'provider': allProviders[i],
              'health': false,
              'responseTime': 0,
              'errorMessage': e.toString(),
            });
          });
        }
      }
    }

    // Rank the tested providers
    if (mounted) {
      setState(() {
        _rankedProviders = _rankingService.rankProviders(_testedProviders);
        if (_rankedProviders.isNotEmpty) {
          _bestProviderId = _rankedProviders.first['provider'].id;
        }
        _isDiscovering = false;
      });
    }
  }

  ProviderType _parseType(String type) {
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

  void _addBestProvider() {
    if (_bestProviderId == null) return;

    final bestEntry = _rankedProviders.firstWhere(
      (e) => e['provider'].id == _bestProviderId,
      orElse: () => {},
    );

    if (bestEntry.isEmpty) return;

    final provider = bestEntry['provider'] as AiProvider;
    ref.read(providerRegistryProvider.notifier).addProvider(provider);

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Added ${provider.name} to registry')),
      );
    }
  }

  void _addProvider(AiProvider provider) {
    ref.read(providerRegistryProvider.notifier).addProvider(provider);
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Added ${provider.name}')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Free Provider Discovery'),
        actions: [
          if (!_isDiscovering)
            IconButton(
              icon: const Icon(Icons.refresh),
              onPressed: _discoverFreeProviders,
            ),
        ],
      ),
      body: Column(
        children: [
          // Stats Banner
          _buildStatsBanner(),

          const Divider(),

          // Best Provider Card
          if (_rankedProviders.isNotEmpty) _buildBestProviderCard(),

          // Action Buttons
          if (_rankedProviders.isNotEmpty)
            Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: _addBestProvider,
                      icon: const Icon(Icons.add_circle),
                      label: const Text('Add Best Provider'),
                    ),
                  ),
                ],
              ),
            ),

          // Provider List
          Expanded(
            child: _rankedProviders.isEmpty
                ? _buildEmptyState()
                : ListView.builder(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    itemCount: _rankedProviders.length,
                    itemBuilder: (context, index) {
                      final entry = _rankedProviders[index];
                      return _buildProviderTile(entry, index + 1);
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatsBanner() {
    return Container(
      margin: const EdgeInsets.all(16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.primaryContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          _buildStatItem('Tested', _testedCount),
          _buildStatItem('Healthy', _healthyCount),
          _buildStatItem('Available', _rankedProviders.length),
        ],
      ),
    );
  }

  Widget _buildStatItem(String label, int value) {
    return Column(
      children: [
        Text(
          value.toString(),
          style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
        ),
        Text(label, style: const TextStyle(fontSize: 12, color: Colors.grey)),
      ],
    );
  }

  Widget _buildBestProviderCard() {
    final best = _rankedProviders.first;
    final provider = best['provider'] as AiProvider;
    final responseTime = best['responseTime'] as int;
    final score = best['score'] as double;

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      color: Theme.of(context).colorScheme.primaryContainer,
      child: ListTile(
        leading: const CircleAvatar(
          backgroundColor: Colors.green,
          child: Icon(Icons.emoji_events, color: Colors.white),
        ),
        title: const Text(
          'Best Provider',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(provider.name),
            Text(
              'Response: ${responseTime}ms | Score: ${(score * 100).toStringAsFixed(0)}%',
            ),
          ],
        ),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => _addProvider(provider),
      ),
    );
  }

  Widget _buildProviderTile(Map<String, dynamic> entry, int rank) {
    final provider = entry['provider'] as AiProvider;
    final isHealthy = entry['health'] as bool;
    final responseTime = entry['responseTime'] as int;
    final score = entry['score'] as double? ?? 0.0;
    final errorMessage = entry['errorMessage'] as String?;

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ExpansionTile(
        leading: CircleAvatar(
          backgroundColor: isHealthy
              ? Colors.green.shade100
              : Colors.red.shade100,
          child: Text(
            '#$rank',
            style: TextStyle(
              color: isHealthy ? Colors.green.shade800 : Colors.red.shade800,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        title: Text(
          provider.name,
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  isHealthy ? Icons.check_circle : Icons.error,
                  color: isHealthy ? Colors.green : Colors.red,
                  size: 16,
                ),
                const SizedBox(width: 4),
                Text(isHealthy ? 'Healthy' : 'Unhealthy'),
                const SizedBox(width: 12),
                Icon(Icons.speed, size: 16, color: Colors.grey),
                const SizedBox(width: 4),
                Text('$responseTime ms'),
              ],
            ),
            if (errorMessage != null)
              Text(
                'Error: $errorMessage',
                style: const TextStyle(color: Colors.red, fontSize: 12),
              ),
          ],
        ),
        trailing: Chip(
          label: Text('${(score * 100).toStringAsFixed(0)}%'),
          backgroundColor: score > 0.7
              ? Colors.green.shade100
              : score > 0.5
              ? Colors.orange.shade100
              : Colors.red.shade100,
        ),
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: isHealthy ? () => _addProvider(provider) : null,
                icon: const Icon(Icons.add),
                label: const Text('Add to Registry'),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.search_off, size: 64, color: Colors.grey),
          const SizedBox(height: 16),
          const Text(
            'No free providers found',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w500),
          ),
          const SizedBox(height: 8),
          const Text(
            'Try refreshing or adding providers manually',
            style: TextStyle(color: Colors.grey),
          ),
          const SizedBox(height: 24),
          ElevatedButton.icon(
            onPressed: _discoverFreeProviders,
            icon: const Icon(Icons.refresh),
            label: const Text('Retry Discovery'),
          ),
        ],
      ),
    );
  }
}
