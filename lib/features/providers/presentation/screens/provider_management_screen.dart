import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../translation/domain/entities/ai_provider.dart';
import '../../domain/entities/provider_registry.dart';
import '../../domain/services/provider_registry_service.dart';
import '../../data/sources/provider_registry_data_source.dart';
import '../providers/provider_registry_provider.dart';
import 'community_catalog_screen.dart';
import 'free_provider_discovery_screen.dart';
import 'model_discovery_screen.dart';
import 'provider_registry_screen.dart';

/// Main Provider Management Screen with 4 tabs
class ProviderManagementScreen extends ConsumerWidget {
  const ProviderManagementScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final registry = ref.watch(providerRegistryProvider);
    final stats = ref.watch(registryStatsProvider);

    return DefaultTabController(
      length: 4,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Provider Management'),
          bottom: TabBar(
            isScrollable: true,
            tabs: const [
              Tab(icon: Icon(Icons.storage), text: 'Registry'),
              Tab(icon: Icon(Icons.search), text: 'Discover'),
              Tab(icon: Icon(Icons.speed), text: 'Free'),
              Tab(icon: Icon(Icons.groups), text: 'Community'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            _RegistryTab(registry: registry, stats: stats),
            const ModelDiscoveryScreen(),
            const FreeProviderDiscoveryScreen(),
            const CommunityCatalogScreen(),
          ],
        ),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: () => _showAddProviderSheet(context, ref),
          icon: const Icon(Icons.add),
          label: const Text('Add Provider'),
        ),
      ),
    );
  }

  void _showAddProviderSheet(BuildContext context, WidgetRef ref) {
    final nameCtrl = TextEditingController();
    final urlCtrl = TextEditingController();
    final keyCtrl = TextEditingController();
    final modelCtrl = TextEditingController();

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(ctx).viewInsets.bottom,
            left: 16,
            right: 16,
            top: 16,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Add New Provider',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 16),
              
              TextField(
                controller: nameCtrl,
                decoration: const InputDecoration(
                  labelText: 'Provider Name',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              
              TextField(
                controller: urlCtrl,
                decoration: const InputDecoration(
                  labelText: 'Base URL',
                  border: OutlineInputBorder(),
                  hintText: 'https://api.example.com',
                ),
              ),
              const SizedBox(height: 12),
              
              TextField(
                controller: keyCtrl,
                decoration: const InputDecoration(
                  labelText: 'API Key (optional)',
                  border: OutlineInputBorder(),
                ),
                obscureText: true,
              ),
              const SizedBox(height: 12),
              
              TextField(
                controller: modelCtrl,
                decoration: const InputDecoration(
                  labelText: 'Default Model',
                  border: OutlineInputBorder(),
                  hintText: 'gpt-4o-mini',
                ),
              ),
              const SizedBox(height: 24),
              
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () {
                    final name = nameCtrl.text.trim();
                    final baseUrl = urlCtrl.text.trim();
                    
                    if (name.isEmpty || baseUrl.isEmpty) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Please fill in all required fields')),
                      );
                      return;
                    }
                    
                    final provider = AiProvider(
                      id: '',
                      name: name,
                      type: ProviderType.custom,
                      baseUrl: baseUrl,
                      apiKey: keyCtrl.text.trim(),
                      selectedModel: modelCtrl.text.trim(),
                      models: modelCtrl.text.trim().isNotEmpty 
                          ? [modelCtrl.text.trim()] 
                          : [],
                      isFreeTier: keyCtrl.text.trim().isEmpty,
                      supportsStreaming: true,
                    );
                    
                    ref.read(providerRegistryProvider.notifier).addProvider(provider);
                    Navigator.pop(ctx);
                  },
                  child: const Text('Add Provider'),
                ),
              ),
              
              const SizedBox(height: 16),
            ],
          ),
        ),
      ),
    );
  }
}

/// Registry Tab
class _RegistryTab extends ConsumerWidget {
  final dynamic registry;
  final Map<String, dynamic> stats;

  const _RegistryTab({required this.registry, required this.stats});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ListView(
      children: [
        // Stats
        Container(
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
        ),

        // Provider List
        ...registry.providers.map((provider) => _buildProviderCard(context, ref, provider)),
      ],
    );
  }

  Widget _buildStatItem(String label, int value) {
    return Column(
      children: [
        Text(
          value.toString(),
          style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
        ),
        Text(
          label,
          style: const TextStyle(fontSize: 12, color: Colors.grey),
        ),
      ],
    );
  }

  Widget _buildProviderCard(BuildContext context, WidgetRef ref, dynamic provider) {
    final isAvailable = provider.isActive && 
                       (provider.isFreeTier || provider.apiKey.isNotEmpty);
    
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: Theme.of(context).colorScheme.primaryContainer,
          child: Icon(
            _getProviderIcon(provider.type),
            color: Theme.of(context).colorScheme.primary,
          ),
        ),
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
        onTap: () => _showProviderActions(context, ref, provider),
      ),
    );
  }

  IconData _getProviderIcon(String type) {
    final icons = {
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
    return icons[type] ?? Icons.api;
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

  void _showProviderActions(BuildContext context, WidgetRef ref, dynamic provider) {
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
