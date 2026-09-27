import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/library_widgets.dart';
import '../../../translation/domain/entities/ai_provider.dart';
import '../../../translation/presentation/providers/ai_providers_provider.dart';

const _uuid = Uuid();

/// Provider Registry Screen — uses the live providersProvider so added
/// providers immediately appear on the Translate screen too.
class ProviderRegistryScreen extends ConsumerWidget {
  const ProviderRegistryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final providers = ref.watch(providersProvider).toList();
    final active = providers.where((p) => p.isActive && p.apiKey.isNotEmpty).toList();
    final free = kFreeProviders;
    final total = providers.length + free.length;
    final activeCount = active.length + free.length; // free are always active

    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        backgroundColor: AppTheme.background,
        foregroundColor: AppTheme.textPrimary,
        title: Text('Provider Registry', style: AppTheme.titleStyle(size: 18)),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: () => ref.read(providersProvider.notifier).reload(),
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
          _buildStatsCard(context, {
            'total': total,
            'active': activeCount,
            'free': free.length,
            'available': active.length,
          }),

          const Divider(color: AppTheme.borderSubtle, height: 1),

          // Free Providers Section
          if (free.isNotEmpty) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
              child: Text('Built-in Providers', style: AppTheme.captionStyle(size: 11)),
            ),
            ...free.map((p) => _buildFreeProviderCard(context, p)),
          ],

          // User Providers Section
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Text('Configured Providers', style: AppTheme.captionStyle(size: 11)),
          ),

          if (providers.isEmpty)
            Expanded(
              child: _buildEmptyState(context, ref),
            )
          else
            Expanded(
              child: ListView.builder(
                padding: const EdgeInsets.symmetric(vertical: 8),
                itemCount: providers.length,
                itemBuilder: (context, index) {
                  final provider = providers[index];
                  final isAvailable = provider.isActive &&
                      (provider.isFreeTier || provider.apiKey.isNotEmpty);
                  return _buildProviderCard(context, ref, provider, isAvailable);
                },
              ),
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
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.border),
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
          style: AppTheme.titleStyle(size: 20, weight: FontWeight.w700, color: AppTheme.textPrimary),
        ),
        Text(label, style: AppTheme.captionStyle()),
      ],
    );
  }

  Widget _buildEmptyState(BuildContext context, WidgetRef ref) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.storage, size: 64, color: AppTheme.textMuted),
          const SizedBox(height: 16),
          Text(
            'No custom providers configured',
            style: AppTheme.titleStyle(color: AppTheme.textSecondary),
          ),
          const SizedBox(height: 8),
          Text(
            'Add a provider to get started',
            style: AppTheme.captionStyle(),
          ),
          const SizedBox(height: 24),
          ElevatedButton.icon(
            onPressed: () => _showAddProviderSheet(context, ref),
            icon: const Icon(Icons.add),
            label: const Text('Add Provider'),
          ),
        ],
      ),
    );
  }

  Widget _buildFreeProviderCard(BuildContext context, AiProvider provider) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Card(
        color: AppTheme.surface,
        child: ListTile(
          leading: CircleAvatar(
            backgroundColor: AppTheme.accentMuted,
            child: Icon(_getProviderIcon(provider.type), color: AppTheme.accent, size: 18),
          ),
          title: Text(provider.name, style: AppTheme.titleStyle(size: 14)),
          subtitle: Text('Built-in · ${provider.type.name}', style: AppTheme.captionStyle()),
          trailing: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: Colors.green.shade100,
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Text('Free', style: TextStyle(fontSize: 11, color: Colors.green, fontWeight: FontWeight.w500)),
          ),
        ),
      ),
    );
  }

  Widget _buildProviderCard(BuildContext context, WidgetRef ref, AiProvider provider, bool isAvailable) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Card(
        color: AppTheme.surface,
        child: ListTile(
          leading: CircleAvatar(
            backgroundColor: provider.isActive ? AppTheme.accentMuted : AppTheme.borderSubtle,
            child: Icon(_getProviderIcon(provider.type), color: provider.isActive ? AppTheme.accent : AppTheme.textMuted, size: 18),
          ),
          title: Text(provider.name, style: AppTheme.titleStyle(size: 14)),
          subtitle: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(provider.baseUrl.isNotEmpty ? provider.baseUrl : 'No URL set', style: AppTheme.captionStyle()),
              if (provider.selectedModel.isNotEmpty)
                Text('Model: ${provider.selectedModel}', style: AppTheme.captionStyle()),
            ],
          ),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (provider.isFreeTier)
                const Icon(Icons.free_breakfast, color: AppTheme.success, size: 18),
              const SizedBox(width: 8),
              _buildStatusChip(provider, isAvailable),
            ],
          ),
          onTap: () => _showProviderDetails(context, ref, provider),
        ),
      ),
    );
  }

  IconData _getProviderIcon(ProviderType type) {
    final icons = {
      ProviderType.openai: Icons.auto_awesome,
      ProviderType.gemini: Icons.diamond,
      ProviderType.openrouter: Icons.hub,
      ProviderType.deepseek: Icons.psychology,
      ProviderType.claude: Icons.smart_toy,
      ProviderType.ollama: Icons.computer,
      ProviderType.lmStudio: Icons.laptop,
      ProviderType.googleAI: Icons.cloud,
      ProviderType.googleFree: Icons.translate,
      ProviderType.custom: Icons.build,
      ProviderType.libreTranslate: Icons.language,
    };
    return icons[type] ?? Icons.api;
  }

  Widget _buildStatusChip(AiProvider provider, bool isAvailable) {
    Color bgColor;
    Color fgColor;
    String label;

    if (!provider.isActive) {
      bgColor = Colors.grey.shade300;
      fgColor = Colors.grey.shade700;
      label = 'Off';
    } else if (provider.isFreeTier) {
      bgColor = Colors.green.shade100;
      fgColor = Colors.green.shade800;
      label = 'Free';
    } else if (isAvailable) {
      bgColor = Colors.green.shade100;
      fgColor = Colors.green.shade800;
      label = 'Ready';
    } else {
      bgColor = Colors.orange.shade100;
      fgColor = Colors.orange.shade800;
      label = 'No Key';
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(color: bgColor, borderRadius: BorderRadius.circular(12)),
      child: Text(label, style: TextStyle(color: fgColor, fontSize: 11, fontWeight: FontWeight.w500)),
    );
  }

  void _showProviderDetails(BuildContext context, WidgetRef ref, AiProvider provider) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppTheme.surface,
      builder: (ctx) => _ProviderDetailSheet(provider: provider),
    );
  }

  void _showAddProviderSheet(BuildContext context, WidgetRef ref) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppTheme.surface,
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
              Text('Add New Provider', style: AppTheme.titleStyle(size: 18)),
              const SizedBox(height: 16),

              TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'Provider Name')),
              const SizedBox(height: 12),

              DropdownButtonFormField<ProviderType>(
                value: ProviderType.custom,
                items: ProviderType.values
                    .map((t) => DropdownMenuItem(value: t, child: Text(t.name)))
                    .toList(),
                onChanged: (v) => setState(() {}),
                decoration: const InputDecoration(labelText: 'Type'),
              ),
              const SizedBox(height: 12),

              TextField(
                controller: urlCtrl,
                decoration: const InputDecoration(labelText: 'Base URL', hintText: 'https://api.example.com/v1'),
              ),
              const SizedBox(height: 12),

              TextField(
                controller: keyCtrl,
                decoration: const InputDecoration(labelText: 'API Key (optional)'),
                obscureText: true,
              ),
              const SizedBox(height: 12),

              TextField(
                controller: modelCtrl,
                decoration: const InputDecoration(labelText: 'Default Model', hintText: 'gpt-4o-mini'),
              ),
              const SizedBox(height: 24),

              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () {
                    final name = nameCtrl.text.trim();
                    final baseUrl = urlCtrl.text.trim();
                    final apiKey = keyCtrl.text.trim();
                    final model = modelCtrl.text.trim();

                    if (name.isEmpty || baseUrl.isEmpty) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Please fill in name and base URL')),
                      );
                      return;
                    }

                    // Build via JSON round-trip (same pattern as ai_providers_provider)
                    final provider = AiProvider(
                      id: _uuid.v4(),
                      name: name,
                      type: ProviderType.custom,
                      baseUrl: baseUrl,
                      models: model.isNotEmpty ? [model] : [],
                      selectedModel: model,
                      apiKey: apiKey,
                      isActive: true,
                      isFreeTier: apiKey.isEmpty,
                      supportsStreaming: true,
                    );

                    ref.read(providersProvider.notifier).add(provider);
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
    final keyCtrl = TextEditingController(text: provider.apiKey);
    final modelCtrl = TextEditingController(text: provider.selectedModel);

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
          Text(provider.name, style: AppTheme.titleStyle(size: 18)),
          const SizedBox(height: 16),

          Text('API Key', style: AppTheme.captionStyle()),
          const SizedBox(height: 4),
          TextField(
            controller: keyCtrl,
            obscureText: true,
            decoration: const InputDecoration(
              hintText: 'Enter API key',
              isDense: true,
            ),
            onChanged: (value) {
              final updated = provider.copyWith(apiKey: value);
              ref.read(providersProvider.notifier).add(updated); // same method works for update
            },
          ),
          const SizedBox(height: 12),

          Text('Default Model', style: AppTheme.captionStyle()),
          const SizedBox(height: 4),
          if (provider.models.isNotEmpty)
            DropdownButtonFormField<String>(
              value: provider.selectedModel.isNotEmpty ? provider.selectedModel : null,
              decoration: const InputDecoration(isDense: true),
              items: provider.models.map((m) => DropdownMenuItem(value: m, child: Text(m))).toList(),
              onChanged: (value) {
                final updated = provider.copyWith(selectedModel: value ?? '');
                ref.read(providersProvider.notifier).add(updated);
              },
            )
          else
            TextField(
              controller: modelCtrl,
              decoration: const InputDecoration(hintText: 'Enter model name', isDense: true),
              onChanged: (value) {
                final updated = provider.copyWith(selectedModel: value, models: value.isNotEmpty ? [value] : []);
                ref.read(providersProvider.notifier).add(updated);
              },
            ),
          const SizedBox(height: 24),

          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () {
                    final updated = provider.copyWith(isActive: !provider.isActive);
                    ref.read(providersProvider.notifier).add(updated);
                    Navigator.pop(context);
                  },
                  child: Text(provider.isActive ? 'Deactivate' : 'Activate'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: OutlinedButton(
                  onPressed: () {
                    ref.read(providersProvider.notifier).remove(provider.id);
                    Navigator.pop(context);
                  },
                  style: OutlinedButton.styleFrom(foregroundColor: AppTheme.error),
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
