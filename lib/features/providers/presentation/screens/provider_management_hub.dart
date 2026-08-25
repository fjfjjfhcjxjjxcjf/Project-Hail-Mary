import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../providers/provider_registry_provider.dart';
import 'model_discovery_screen.dart';
import 'provider_registry_screen.dart';

/// Provider management hub
class ProviderManagementHub extends ConsumerWidget {
  const ProviderManagementHub({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final registry = ref.watch(providerRegistryProvider);
    final stats = ref.watch(registryStatsProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Provider Management'),
        actions: [
          IconButton(
            icon: const Icon(Icons.sync),
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => const ModelDiscoveryScreen(),
                ),
              );
            },
          ),
        ],
      ),
      body: ListView(
        children: [
          // Stats Card
          _buildStatsCard(context, stats),
          
          const Divider(),
          
          // Quick Actions
          _buildQuickActions(context),
          
          const Divider(),
          
          // Provider List
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
              'Providers (${registry.providers.length})',
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
          
          ...registry.providers.map((provider) => _buildProviderItem(context, provider)),
        ],
      ),
    );
  }

  Widget _buildStatsCard(BuildContext context, Map<String, dynamic> stats) {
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
          _buildStatItem('Total', stats['total'] ?? 0),
          _buildStatItem('Active', stats['active'] ?? 0),
          _buildStatItem('Free', stats['free'] ?? 0),
        ],
      ),
    );
  }

  Widget _buildStatItem(String label, int value) {
    return Column(
      children: [
        Text(
          value.toString(),
          style: const TextStyle(
            fontSize: 24,
            fontWeight: FontWeight.bold,
          ),
        ),
        Text(
          label,
          style: const TextStyle(fontSize: 12, color: Colors.grey),
        ),
      ],
    );
  }

  Widget _buildQuickActions(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        children: [
          Expanded(
            child: ElevatedButton.icon(
              onPressed: () {
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => const ProviderRegistryScreen(),
                  ),
                );
              },
              icon: const Icon(Icons.storage),
              label: const Text('Manage'),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: OutlinedButton.icon(
              onPressed: () {
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => const ModelDiscoveryScreen(),
                  ),
                );
              },
              icon: const Icon(Icons.search),
              label: const Text('Discover'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildProviderItem(BuildContext context, dynamic provider) {
    final isAvailable = provider.isActive && 
                       (provider.isFreeTier || provider.apiKey.isNotEmpty);
    
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: ListTile(
        leading: _buildProviderIcon(provider, context),
        title: Text(
          provider.name,
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (provider.selectedModel.isNotEmpty)
              Text('Model: ${provider.selectedModel}'),
            Text(provider.baseUrl.isNotEmpty ? provider.baseUrl : 'No URL'),
          ],
        ),
        trailing: _buildStatusChip(provider, isAvailable),
        onTap: () => _showProviderActions(context, provider),
      ),
    );
  }

  Widget _buildProviderIcon(dynamic provider, BuildContext context) {
    final icons = <ProviderType, IconData>{
      'openai': Icons.auto_awesome,
      'gemini': Icons.wb_sunny,
      'openrouter': Icons.router,
      'deepseek': Icons.psychology,
      'claude': Icons.face,
      'ollama': Icons.computer,
      'lmStudio': Icons.laptop,
      'googleAI': Icons.cloud,
      'googleFree': Icons.translate,
      'custom': Icons.build,
      'libreTranslate': Icons.language,
    };
    
    final icon = icons[provider.type.name] ?? Icons.api;
    
    return CircleAvatar(
      backgroundColor: Theme.of(context).colorScheme.primaryContainer,
      child: Icon(icon, color: Theme.of(context).colorScheme.primary, size: 20),
    );
  }

  Widget _buildStatusChip(dynamic provider, bool isAvailable) {
    Color backgroundColor;
    Color textColor;
    String label;

    if (!provider.isActive) {
      backgroundColor = Colors.grey.shade300;
      textColor = Colors.grey.shade700;
      label = 'Off';
    } else if (provider.isFreeTier) {
      backgroundColor = Colors.green.shade100;
      textColor = Colors.green.shade800;
      label = 'Free';
    } else if (isAvailable) {
      backgroundColor = Colors.green.shade100;
      textColor = Colors.green.shade800;
      label = 'Ready';
    } else {
      backgroundColor = Colors.orange.shade100;
      textColor = Colors.orange.shade800;
      label = 'No Key';
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: textColor,
          fontSize: 12,
          fontWeight: FontWeight.w500,
        ),
      ),
    );
  }

  void _showProviderActions(BuildContext context, dynamic provider) {
    showModalBottomSheet(
      context: context,
      builder: (ctx) => _ProviderActionsSheet(provider: provider),
    );
  }
}

/// Provider Actions Sheet
class _ProviderActionsSheet extends ConsumerWidget {
  final dynamic provider;
  
  const _ProviderActionsSheet({required this.provider});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
        left: 16,
        right: 16,
        top: 16,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            provider.name,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 16),
          
          // API Key Field
          TextField(
            decoration: const InputDecoration(
              labelText: 'API Key',
              border: OutlineInputBorder(),
            ),
            obscureText: true,
            controller: TextEditingController(text: provider.apiKey),
            onChanged: (value) {
              final updated = provider.copyWith(apiKey: value);
              ref.read(providerRegistryProvider.notifier).updateProvider(updated);
            },
          ),
          const SizedBox(height: 12),
          
          // Model Selection
          DropdownButtonFormField<String>(
            value: provider.selectedModel.isNotEmpty ? provider.selectedModel : null,
            decoration: const InputDecoration(
              labelText: 'Model',
              border: OutlineInputBorder(),
            ),
            items: provider.models.map((model) {
              return DropdownMenuItem(
                value: model,
                child: Text(model),
              );
            }).toList(),
            onChanged: (value) {
              final updated = provider.copyWith(selectedModel: value ?? '');
              ref.read(providerRegistryProvider.notifier).updateProvider(updated);
            },
          ),
          const SizedBox(height: 24),
          
          // Actions
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () {
                    ref.read(providerRegistryProvider.notifier)
                        .toggleProviderActive(provider.id);
                    Navigator.pop(context);
                  },
                  child: Text(provider.isActive ? 'Deactivate' : 'Activate'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: OutlinedButton(
                  onPressed: () {
                    ref.read(providerRegistryProvider.notifier)
                        .removeProvider(provider.id);
                    Navigator.pop(context);
                  },
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.red,
                  ),
                  child: const Text('Delete'),
                ),
              ),
            ],
          ),
          
          const SizedBox(height: 16),
        ],
      ),
    );
  }
}
