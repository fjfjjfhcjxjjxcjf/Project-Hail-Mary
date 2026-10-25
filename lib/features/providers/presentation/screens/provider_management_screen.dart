import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/library_widgets.dart';
import '../../../translation/domain/entities/ai_provider.dart';
import '../../../translation/presentation/providers/ai_providers_provider.dart';
import '../../../translation/data/sources/provider_data_source.dart';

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
                const SizedBox(height: 16),
                // Test button — runs before saving
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: () async {
                      final name = nameCtrl.text.trim();
                      final baseUrl = urlCtrl.text.trim();
                      final token = keyCtrl.text.trim();
                      final model = modelCtrl.text.trim();
                      if (name.isEmpty || baseUrl.isEmpty) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Please fill in name and base URL')),
                        );
                        return;
                      }
                      final testProvider = _createProviderWithCredential(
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
                      await _testProviderConnection(context, testProvider);
                    },
                    icon: const Icon(Icons.wifi_tethering),
                    label: const Text('Test Connection'),
                  ),
                ),
                const SizedBox(height: 8),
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
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                icon: const Icon(Icons.wifi_tethering, size: 18),
                tooltip: 'Test Connection',
                color: AppTheme.accent,
                onPressed: () => _testProviderConnection(context, provider),
              ),
              _buildStatusChip(provider, isAvailable),
            ],
          ),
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
                const SizedBox(height: 16),
                // Test button inside the edit dialog
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: () async {
                      final testProvider = provider.copyWith(
                        apiKey: keyCtrl.text.trim().isNotEmpty ? keyCtrl.text.trim() : provider.apiKey,
                        selectedModel: modelCtrl.text.trim().isNotEmpty ? modelCtrl.text.trim() : provider.selectedModel,
                      );
                      await _testProviderConnection(context, testProvider);
                    },
                    icon: const Icon(Icons.wifi_tethering),
                    label: const Text('Test Key'),
                  ),
                ),
                const SizedBox(height: 12),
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

                          final updatedProvider = provider.copyWith(
                            apiKey: newToken.isNotEmpty ? newToken : provider.apiKey,
                            selectedModel: updatedModel,
                            isActive: newActive,
                          );
                          ref.read(providersProvider.notifier).update(updatedProvider);
                          Navigator.pop(ctx);
                        },
                        child: Text(provider.isActive ? 'Deactivate' : 'Activate'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () {
                          ref.read(providersProvider.notifier).remove(provider.id);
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

/// Tests a provider connection by running testConnection() and showing result as SnackBar.
Future<void> _testProviderConnection(BuildContext context, AiProvider provider) async {
  final messenger = ScaffoldMessenger.of(context);
  final dataSource = ProviderDataSourceImpl();

  messenger.showSnackBar(
    SnackBar(
      content: Row(
        children: [
          const SizedBox(
            width: 16,
            height: 16,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
          const SizedBox(width: 8),
          Text('Testing ${provider.name}...'),
        ],
      ),
      duration: const Duration(seconds: 30),
    ),
  );

  try {
    final result = await dataSource.testConnection(provider);
    messenger.hideCurrentSnackBar();
    if (result.success) {
      if (context.mounted) {
        showDialog(
          context: context,
          builder: (ctx) => AlertDialog(
            backgroundColor: Colors.white,
            title: Row(
              children: [
                const Icon(Icons.check_circle, color: Colors.green, size: 24),
                const SizedBox(width: 8),
                Text('${provider.name} — Connected!',
                    style: const TextStyle(fontSize: 16)),
              ],
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildResultRow('Model', result.modelUsed.isNotEmpty
                    ? result.modelUsed
                    : provider.selectedModel),
                _buildResultRow('Latency', '${result.responseTime}ms'),
                _buildResultRow('Status', '${result.statusCode}'),
                if (result.sampleText.isNotEmpty)
                  _buildResultRow('Sample Translation', result.sampleText),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('OK'),
              ),
            ],
          ),
        );
      } else {
        messenger.showSnackBar(
          SnackBar(
            content: Text('✅ ${provider.name} OK — ${result.statusCode} ${result.responseTime}ms'),
            backgroundColor: Colors.green.shade100,
            duration: const Duration(seconds: 4),
          ),
        );
      }
    } else {
      if (context.mounted) {
        showDialog(
          context: context,
          builder: (ctx) => AlertDialog(
            backgroundColor: Colors.white,
            title: Row(
              children: [
                const Icon(Icons.error, color: Colors.red, size: 24),
                const SizedBox(width: 8),
                Text('${provider.name} — Connection Failed',
                    style: const TextStyle(fontSize: 16)),
              ],
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildResultRow('Model', result.modelUsed.isNotEmpty
                    ? result.modelUsed
                    : provider.selectedModel),
                _buildResultRow('HTTP Status', result.statusCode > 0
                    ? '${result.statusCode}'
                    : 'No Response'),
                _buildResultRow('Latency', '${result.responseTime}ms'),
                if (result.errorMessage.isNotEmpty)
                  _buildResultRow('Server Message', result.errorMessage),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('OK'),
              ),
            ],
          ),
        );
      } else {
        String errorCode = _mapStatusCode(result.statusCode, result.errorMessage);
        messenger.showSnackBar(
          SnackBar(
            content: Text('❌ ${provider.name}: $errorCode'),
            backgroundColor: Colors.red.shade100,
            duration: const Duration(seconds: 5),
          ),
        );
      }
    }
  } catch (e) {
    messenger.hideCurrentSnackBar();
    String errorCode = e.toString();
    if (errorCode.contains('401')) errorCode = '401 Unauthorized';
    else if (errorCode.contains('402')) errorCode = '402 Insufficient Credits';
    else if (errorCode.contains('403')) errorCode = '403 Forbidden';
    else if (errorCode.contains('404')) errorCode = '404 Model Not Found';
    else if (errorCode.contains('429')) errorCode = '429 Rate Limited';
    else if (errorCode.contains('Network error') || errorCode.contains('SocketException')) {
      errorCode = 'Network error — check URL or connectivity';
    }
    if (context.mounted) {
      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: Colors.white,
          title: Row(
            children: [
              const Icon(Icons.error, color: Colors.red, size: 24),
              const SizedBox(width: 8),
              Text('${provider.name} — Test Failed',
                  style: const TextStyle(fontSize: 16)),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildResultRow('Error', errorCode),
              _buildResultRow('Detail', e.toString()),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('OK'),
            ),
          ],
        ),
      );
    } else {
      messenger.showSnackBar(
        SnackBar(
          content: Text('❌ ${provider.name}: $errorCode'),
          backgroundColor: Colors.red.shade100,
          duration: const Duration(seconds: 5),
        ),
      );
    }
  }
}

static String _mapStatusCode(int statusCode, String? serverMsg) {
  if (statusCode == 401) return '401 Unauthorized — Invalid API Key';
  if (statusCode == 402) return '402 Insufficient Credits';
  if (statusCode == 403) return '403 Forbidden';
  if (statusCode == 404) return '404 Model Not Found';
  if (statusCode == 429) return '429 Rate Limited';
  if (statusCode > 0) return 'HTTP $statusCode${serverMsg != null && serverMsg.isNotEmpty ? ': $serverMsg' : ''}';
  return serverMsg?.isNotEmpty == true ? serverMsg! : 'Unknown error';
}

static Widget _buildResultRow(String label, String value) {
  return Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 11,
            color: Colors.grey,
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: 2),
        Text(value, style: const TextStyle(fontSize: 13)),
      ],
    ),
  );
}
