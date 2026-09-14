import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../translation/presentation/providers/ai_providers_provider.dart';
import '../../../providers/presentation/providers/provider_registry_provider.dart';

/// Dashboard Screen
/// Shows statistics and quick actions
class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final registry = ref.watch(providerRegistryProvider);
    final stats = ref.watch(registryStatsProvider);
    final activeProviders = ref.watch(activeProvidersProvider);

    return Scaffold(
      body: CustomScrollView(
        slivers: [
          // App Bar
          SliverAppBar(
            expandedHeight: 200,
            floating: false,
            pinned: true,
            flexibleSpace: FlexibleSpaceBar(
              title: const Text('Dashboard'),
              titlePadding: const EdgeInsets.only(left: 16, bottom: 16),
              background: Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      Theme.of(context).colorScheme.primary,
                      Theme.of(context).colorScheme.secondary,
                    ],
                  ),
                ),
                child: Center(
                  child: Icon(
                    Icons.translate,
                    size: 80,
                    color: Theme.of(context).colorScheme.onPrimary
                        .withOpacity(0.3),
                  ),
                ),
              ),
            ),
          ),

          // Stats Grid
          SliverPadding(
            padding: const EdgeInsets.all(16),
            sliver: SliverGrid(
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                mainAxisSpacing: 12,
                crossAxisSpacing: 12,
                childAspectRatio: 1.5,
              ),
              delegate: SliverChildBuilderDelegate((context, index) {
                final statsData = [
                  {
                    'label': 'Total Providers',
                    'value': stats['total'] ?? 0,
                    'icon': Icons.storage,
                    'color': Colors.blue,
                  },
                  {
                    'label': 'Active',
                    'value': stats['active'] ?? 0,
                    'icon': Icons.check_circle,
                    'color': Colors.green,
                  },
                  {
                    'label': 'Available',
                    'value': stats['available'] ?? 0,
                    'icon': Icons.sync,
                    'color': Colors.orange,
                  },
                  {
                    'label': 'Free',
                    'value': stats['free'] ?? 0,
                    'icon': Icons.free_breakfast,
                    'color': Colors.purple,
                  },
                ][index];

                return _buildStatCard(
                  context,
                  statsData['label'] as String,
                  statsData['value'] as int,
                  statsData['icon'] as IconData,
                  statsData['color'] as Color,
                );
              }, childCount: 4),
            ),
          ),

          // Quick Actions
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            sliver: SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Quick Actions',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 12),
                  _buildQuickActionCard(
                    context,
                    icon: Icons.translate,
                    title: 'Translate Document',
                    subtitle: 'Start a new translation',
                    onTap: () => _navigateTo(context, '/translation'),
                  ),
                  const SizedBox(height: 8),
                  _buildQuickActionCard(
                    context,
                    icon: Icons.api,
                    title: 'Manage Providers',
                    subtitle: 'Configure AI providers',
                    onTap: () => _navigateTo(context, '/providers'),
                  ),
                  const SizedBox(height: 8),
                  _buildQuickActionCard(
                    context,
                    icon: Icons.history,
                    title: 'Translation History',
                    subtitle: 'View past translations',
                    onTap: () => _navigateTo(context, '/history'),
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 16),

          // Recent Translations
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            sliver: SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Recent Translations',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 12),
                  // Would populate with actual history
                  Center(
                    child: Padding(
                      padding: const EdgeInsets.all(32),
                      child: Column(
                        children: [
                          Icon(
                            Icons.description_outlined,
                            size: 48,
                            color: Colors.grey[400],
                          ),
                          const SizedBox(height: 12),
                          Text(
                            'No recent translations',
                            style: TextStyle(color: Colors.grey[600]),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SliverToBoxAdapter(child: SizedBox(height: 16)),
        ],
      ),
    );
  }

  Widget _buildStatCard(
    BuildContext context,
    String label,
    int value,
    IconData icon,
    Color color,
  ) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: color, size: 32),
            const SizedBox(height: 8),
            Text(
              value.toString(),
              style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 4),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                color: Theme.of(context).textTheme.bodySmall?.color,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildQuickActionCard(
    BuildContext context, {
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return Card(
      child: ListTile(
        leading: Icon(icon, color: Theme.of(context).colorScheme.primary),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: Text(subtitle),
        trailing: const Icon(Icons.chevron_right),
        onTap: onTap,
      ),
    );
  }

  void _navigateTo(BuildContext context, String route) {
    Navigator.of(context).pushNamed(route);
  }
}
