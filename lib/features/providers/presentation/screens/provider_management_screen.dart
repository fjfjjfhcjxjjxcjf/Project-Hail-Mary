import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/library_widgets.dart';
import '../../../translation/domain/entities/ai_provider.dart';
import '../../../translation/presentation/providers/ai_providers_provider.dart';

const _uuid = Uuid();

/// Helper to create provider with credential via JSON round-trip
AiProvider _createProviderWithCredential({
  required String id,
  required String name,
  required ProviderType type,
  required String baseUrl,
  required String credential,
  required List<String> models,
  required String selectedModel,
  required bool isActive,
  required bool isFreeTier,
  required bool supportsStreaming,
}) {
  final json = {
    'id': id,
    'name': name,
    'type': type.name,
    'baseUrl': baseUrl,
    'apiKey': credential,
    'models': models,
    'selectedModel': selectedModel,
    'isActive': isActive,
    'isFreeTier': isFreeTier,
    'supportsStreaming': supportsStreaming,
  };
  return AiProvider.fromJson(json);
}

class ProviderManagementScreen extends ConsumerWidget {
  const ProviderManagementScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final providers = ref.watch(providersProvider).toList();
    final active = providers.where((p) => p.isActive && p.apiKey.isNotEmpty).toList();

    return DefaultTabController(
      length: 4,
      child: Scaffold(
        backgroundColor: AppTheme.background,
        appBar: AppBar(
          backgroundColor: AppTheme.background,
          foregroundColor: AppTheme.textPrimary,
          title: Text('Provider Management', style: AppTheme.titleStyle(size: 18)),
          bottom: TabBar(
            isScrollable: true,
            indicatorColor: AppTheme.accent,
            labelColor: AppTheme.accent,
            unselectedLabelColor: AppTheme.textSecondary,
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
            _RegistryTab(providers: providers, activeCount: active.length, total: providers.length),
            const _DiscoverTab(),
            const _FreeTab(),
            const _CommunityTab(),
          ],
        ),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: () => _showAddProviderSheet(context, ref),
          icon: const Icon(Icons.add),
          label: const Text('Add Provider'),
          backgroundColor: AppTheme.accent,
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
      backgroundColor: AppTheme.surface,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(ctx).viewInsets.bottom + 16,
            left: 16,
            right: 16,
            top: 16,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Add New Provider', style: AppTheme.titleStyle(size: 18)),
                const SizedBox(height: 16),
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(labelText: 'Provider Name'),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: urlCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Base URL',
                    hintText: 'https://api.example.com',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: keyCtrl,
                  decoration: const InputDecoration(labelText: 'Secret Token (optional)'),
                  obscureText: true,
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: modelCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Default Model',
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
                      final token = keyCtrl.text.trim();
                      final model = modelCtrl.text.trim();

                      if (name.isEmpty || baseUrl.isEmpty) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Please fill in all required fields')),
                        );
                        return;
                      }

                      final provider = _createProviderWithCredential(
                        id: _uuid.v4(),
                        name: name,
                        type: ProviderType.custom,
                        baseUrl: baseUrl,
                        credential: token,
                        models: model.isNotEmpty ? [model] : [],
                        selectedModel: model,
                        isActive: true,
                        isFreeTier: token.isEmpty,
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
          ),
        ),
      ),
    );
  }
}

class _RegistryTab extends ConsumerWidget {
  final List<AiProvider> providers;
  final int activeCount;
  final int total;

  const _RegistryTab({required this.providers, required this.activeCount, required this.total});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ListView(
      children: [
        Container(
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
              _buildStatItem('Total', total),
              _buildStatItem('Active', activeCount),
              _buildStatItem('Free', providers.where((p) => p.isFreeTier).length),
            ],
          ),
        ),
        ...providers.map((provider) => _buildProviderCard(context, ref, provider)),
      ],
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

  Widget _buildProviderCard(BuildContext context, WidgetRef ref, AiProvider provider) {
    final isAvailable = provider.isActive &&
        (provider.isFreeTier || provider.apiKey.isNotEmpty);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Card(
        color: AppTheme.surface,
        child: ListTile(
          leading: CircleAvatar(
            backgroundColor: provider.isActive ? AppTheme.accentMuted : AppTheme.borderSubtle,
            child: Icon(_getProviderIcon(provider.type), color: provider.isActive ? AppTheme.accent : AppTheme.textMuted, size: 18),
          ),
          title: Text(provider.name, style: const TextStyle(fontWeight: FontWeight.w600)),
          subtitle: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (provider.selectedModel.isNotEmpty)
                Text('Model: ${provider.selectedModel}', style: const TextStyle(fontSize: 12, color: AppTheme.textSecondary)),
              Text(provider.baseUrl.isNotEmpty ? provider.baseUrl : 'No URL', style: const TextStyle(fontSize: 12, color: AppTheme.textSecondary)),
            ],
          ),
          trailing: _buildStatusChip(provider, isAvailable),
          onTap: () => _showProviderActions(context, ref, provider),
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

  void _showProviderActions(BuildContext context, WidgetRef ref, AiProvider provider) {
    final keyCtrl = TextEditingController(text: provider.apiKey);
    final modelCtrl = TextEditingController(text: provider.selectedModel);
    final systemPromptCtrl = TextEditingController(text: provider.customSystemPrompt);

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppTheme.surface,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(ctx).viewInsets.bottom + 16,
            left: 16,
            right: 16,
            top: 16,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(provider.name, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                const SizedBox(height: 16),
                TextField(
                  controller: keyCtrl,
                  obscureText: true,
                  decoration: const InputDecoration(labelText: 'Secret Token'),
                  onChanged: (_) {},
                ),
                const SizedBox(height: 12),
                if (provider.models.isNotEmpty)
                  DropdownButtonFormField<String>(
                    value: provider.selectedModel.isNotEmpty ? provider.selectedModel : null,
                    decoration: const InputDecoration(labelText: 'Model'),
                    items: provider.models.map((m) => DropdownMenuItem(value: m, child: Text(m))).toList(),
                    onChanged: (value) {
                      setState(() {});
                    },
                  )
                else
                  TextField(
                    controller: modelCtrl,
                    decoration: const InputDecoration(labelText: 'Model'),
                    onChanged: (_) {},
                  ),
                const SizedBox(height: 12),
                const Text(
                  'Custom System Prompt (Optional)',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
                const Text(
                  'Instructions that will be prepended to the base prompt',
                  style: TextStyle(fontSize: 12, color: Colors.grey),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: systemPromptCtrl,
                  maxLines: 5,
                  decoration: const InputDecoration(
                    hintText: 'e.g., You are a professional literary translator...',
                    alignLabelWithHint: true,
                  ),
                  onChanged: (_) {},
                ),
                const SizedBox(height: 24),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () {
                          final newToken = keyCtrl.text.trim();
                          final updatedModel = modelCtrl.text.trim().isNotEmpty
                              ? modelCtrl.text.trim()
                              : provider.selectedModel;
                          final newActive = !provider.isActive;
                          final customPrompt = systemPromptCtrl.text.trim();

                          // Update credential via notifier method
                          if (newToken.isNotEmpty) {
                            ref.read(providersProvider.notifier).setApiKey(
                              provider.id,
                              newToken,
                            );
                          }
                          // Toggle active status and save custom system prompt
                          ref.read(providersProvider.notifier).update(
                            provider.copyWith(
                              selectedModel: updatedModel,
                              isActive: newActive,
                              customSystemPrompt: customPrompt,
                            ),
                          );
                          Navigator.pop(ctx);
                        },
                        child: Text(provider.isActive ? 'Deactivate' : 'Activate'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () {
                          Navigator.pop(ctx);
                        },
                        style: OutlinedButton.styleFrom(foregroundColor: Colors.red),
                        child: const Text('Delete'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DiscoverTab extends StatelessWidget {
  const _DiscoverTab();
  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.search, size: 48, color: AppTheme.textMuted),
          const SizedBox(height: 16),
          Text('Discover Providers', style: AppTheme.titleStyle(color: AppTheme.textSecondary)),
          const SizedBox(height: 8),
          Text('Coming soon', style: AppTheme.captionStyle()),
        ],
      ),
    );
  }
}

class _FreeTab extends StatelessWidget {
  const _FreeTab();
  @override
  Widget build(BuildContext context) {
    return const Center(child: Text('Free providers listed in Registry tab'));
  }
}

class _CommunityTab extends StatelessWidget {
  const _CommunityTab();
  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.groups, size: 48, color: AppTheme.textMuted),
          const SizedBox(height: 16),
          Text('Community Catalog', style: AppTheme.titleStyle(color: AppTheme.textSecondary)),
          const SizedBox(height: 8),
          Text('Coming soon', style: AppTheme.captionStyle()),
        ],
      ),
    );
  }
}
