import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import '../../../translation/domain/entities/ai_provider.dart';
import '../providers/provider_registry_provider.dart';

const _uuid = Uuid();

/// Provider Registry Screen
/// Shows all providers with their status and allows management
class ProviderRegistryScreen extends ConsumerWidget {
  const ProviderRegistryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final registry = ref.watch(providerRegistryProvider);
    final stats = ref.watch(registryStatsProvider);
    final availableProviders = ref.watch(availableProvidersProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Provider Registry'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: () => ref.read(providerRegistryProvider.notifier).load(),
          ),
          IconButton(
            icon: const Icon(Icons.add),
            onPressed: () => _showAddProviderSheet(context, ref),
          ),
        ],
      ),
      body: Column(
        children: [
          // Stats Summary
          _buildStatsCard(context, stats),
          
          const Divider(),
          
          // Provider List
          Expanded(
            child: registry.providers.isEmpty
                ? _buildEmptyState(context)
                : _buildProviderList(context, ref, registry),
          ),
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
          _buildStatItem('Available', stats['available'] ?? 0),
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

  Widget _buildEmptyState(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.storage, size: 64, color: Colors.grey),
          const SizedBox(height: 16),
          const Text(
            'No providers configured',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w500),
          ),
          const SizedBox(height: 8),
          const Text(
            'Add a provider to get started',
            style: TextStyle(color: Colors.grey),
          ),
          const SizedBox(height: 24),
          ElevatedButton.icon(
            onPressed: () => _showAddProviderSheet(context, null),
            icon: const Icon(Icons.add),
            label: const Text('Add Provider'),
          ),
        ],
      ),
    );
  }

  Widget _buildProviderList(
    BuildContext context,
    WidgetRef ref,
    dynamic registry,
  ) {
    return ListView.builder(
      padding: const EdgeInsets.symmetric(vertical: 8),
      itemCount: registry.providers.length,
      itemBuilder: (context, index) {
        final provider = registry.providers[index];
        final isAvailable = provider.isActive && 
                           (provider.isFreeTier || provider.apiKey.isNotEmpty);
        
        return _buildProviderCard(
          context,
          ref,
          provider,
          isAvailable,
        );
      },
    );
  }

  Widget _buildProviderCard(
    BuildContext context,
    WidgetRef ref,
    AiProvider provider,
    bool isAvailable,
  ) {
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
            Text(provider.baseUrl.isNotEmpty ? provider.baseUrl : 'No URL set'),
            if (provider.selectedModel.isNotEmpty)
              Text('Model: ${provider.selectedModel}'),
          ],
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (provider.isFreeTier)
              const Icon(Icons.free_breakfast, color: Colors.green, size: 20),
            const SizedBox(width: 8),
            _buildStatusChip(provider, isAvailable),
          ],
        ),
        onTap: () => _showProviderDetails(context, ref, provider),
      ),
    );
  }

  Widget _buildProviderIcon(AiProvider provider, BuildContext context) {
    final icons = {
      ProviderType.openai: Icons.auto_awesome,
      ProviderType.gemini: Icons.wb_sunny,
      ProviderType.openrouter: Icons.router,
      ProviderType.deepseek: Icons.psychology,
      ProviderType.claude: Icons.face,
      ProviderType.ollama: Icons.computer,
      ProviderType.lmStudio: Icons.laptop,
      ProviderType.googleAI: Icons.cloud,
      ProviderType.googleFree: Icons.translate,
      ProviderType.custom: Icons.build,
      ProviderType.libreTranslate: Icons.language,
    };
    
    final icon = icons[provider.type] ?? Icons.api;
    
    return CircleAvatar(
      backgroundColor: Theme.of(context).colorScheme.primaryContainer,
      child: Icon(icon, color: Theme.of(context).colorScheme.primary),
    );
  }

  Widget _buildStatusChip(AiProvider provider, bool isAvailable) {
    Color backgroundColor;
    Color textColor;
    String label;

    if (!provider.isActive) {
      backgroundColor = Colors.grey.shade300;
      textColor = Colors.grey.shade700;
      label = 'Inactive';
    } else if (provider.isFreeTier) {
      backgroundColor = Colors.green.shade100;
      textColor = Colors.green.shade800;
      label = 'Free';
    } else if (isAvailable) {
      backgroundColor = Colors.green.shade100;
      textColor = Colors.green.shade800;
      label = 'Available';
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

  void _showProviderDetails(
    BuildContext context,
    WidgetRef ref,
    AiProvider provider,
  ) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => _ProviderDetailSheet(provider: provider),
    );
  }

  void _showAddProviderSheet(
    BuildContext context,
    WidgetRef? ref,
  ) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => const _AddProviderSheet(),
    );
  }
}

/// Add Provider Sheet
class _AddProviderSheet extends ConsumerWidget {
  const _AddProviderSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final nameCtrl = TextEditingController();
    final urlCtrl = TextEditingController();
    final keyCtrl = TextEditingController();
    final modelCtrl = TextEditingController();

    return StatefulBuilder(
      builder: (ctx, setState) {
        return Padding(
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
                      id: _uuid.v4(),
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
        );
      },
    );
  }
}

/// Provider Detail Sheet
class _ProviderDetailSheet extends ConsumerWidget {
  final AiProvider provider;
  
  const _ProviderDetailSheet({required this.provider});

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
          
          // Model Field
          TextField(
            decoration: const InputDecoration(
              labelText: 'Default Model',
              border: OutlineInputBorder(),
            ),
            controller: TextEditingController(text: provider.selectedModel),
            onChanged: (value) {
              final updated = provider.copyWith(selectedModel: value);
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
