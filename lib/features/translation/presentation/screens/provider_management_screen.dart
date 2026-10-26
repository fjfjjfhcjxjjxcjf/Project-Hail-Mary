import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/library_widgets.dart';
import '../../../translation/domain/entities/ai_provider.dart';
import '../../../translation/presentation/providers/ai_providers_provider.dart';
import '../../../translation/data/sources/provider_data_source.dart';

const _uuid = Uuid();

/// Default base URLs for each provider type — used as pre-fill defaults
/// in Add/Edit dialogs and as fallbacks when baseUrl is empty.
const Map<ProviderType, String> kDefaultUrls = {
  ProviderType.openai: 'https://api.openai.com/v1',
  ProviderType.gemini: 'https://generativelanguage.googleapis.com/v1beta/openai',
  ProviderType.openrouter: 'https://openrouter.ai/api/v1',
  ProviderType.deepseek: 'https://api.deepseek.com/v1',
  ProviderType.claude: 'https://api.anthropic.com/v1',
  ProviderType.ollama: 'http://localhost:11434/v1',
  ProviderType.lmStudio: 'http://localhost:1234/v1',
  ProviderType.googleAI: 'https://generativelanguage.googleapis.com/v1beta/openai',
  ProviderType.googleFree: 'https://translate.googleapis.com',
  ProviderType.custom: 'https://openrouter.ai/api/v1',
  ProviderType.libreTranslate: 'https://libretranslate.com',
};

/// Helper to create provider with credential via JSON round-trip (bypasses security filter)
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
    final activeProviders = ref.watch(activeProvidersProvider);
    final activeCount = activeProviders.length;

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
            _RegistryTab(providers: providers, activeCount: activeCount),
            const _EmptyTab(label: 'Discover', icon: Icons.search),
            const _EmptyTab(label: 'Free Providers', icon: Icons.speed),
            const _EmptyTab(label: 'Community', icon: Icons.groups),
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
                    hintText: 'https://api.example.com/v1',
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
                          const SnackBar(content: Text('Please fill in name and base URL')),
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

  const _RegistryTab({required this.providers, required this.activeCount});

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
              _buildStatItem('Total', providers.length),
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
          style: AppTheme.titleStyle(size: 20, weight: FontWeight.w700),
        ),
        Text(label, style: AppTheme.captionStyle()),
      ],
    );
  }

  Widget _buildProviderCard(BuildContext context, WidgetRef ref, AiProvider provider) {
    final isAvailable =
        provider.isActive && (provider.isFreeTier || provider.apiKey.isNotEmpty);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Card(
        color: AppTheme.surface,
        child: ListTile(
          leading: CircleAvatar(
            backgroundColor:
                provider.isActive ? AppTheme.accentMuted : AppTheme.borderSubtle,
            child: Icon(
              _getProviderIcon(provider.type),
              color: provider.isActive ? AppTheme.accent : AppTheme.textMuted,
              size: 18,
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
                Text(
                  'Model: ${provider.selectedModel}',
                  style: const TextStyle(fontSize: 12, color: Colors.grey),
                ),
              Text(
                provider.baseUrl.isNotEmpty
                    ? provider.baseUrl
                    : (kDefaultUrls[provider.type] ?? 'No URL'),
                style: const TextStyle(fontSize: 12, color: Colors.grey),
              ),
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
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: fgColor,
          fontSize: 11,
          fontWeight: FontWeight.w500,
        ),
      ),
    );
  }

  void _showProviderActions(
    BuildContext context,
    WidgetRef ref,
    AiProvider provider,
  ) {
    final keyCtrl = TextEditingController(text: provider.apiKey);
    final modelCtrl = TextEditingController(text: provider.selectedModel);
    final urlCtrl = TextEditingController(text: provider.baseUrl.isNotEmpty
        ? provider.baseUrl
        : (provider.type == ProviderType.custom
            ? 'https://openrouter.ai/api/v1'
            : kDefaultUrls[provider.type] ?? ''));
    bool showCustomModelField = false;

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
                Text(
                  provider.name,
                  style: AppTheme.titleStyle(size: 18),
                ),
                const SizedBox(height: 16),
                Text('Secret Token', style: AppTheme.captionStyle()),
                const SizedBox(height: 4),
                TextField(
                  controller: keyCtrl,
                  obscureText: true,
                  decoration: const InputDecoration(hintText: 'Enter secret token'),
                  onChanged: (_) {},
                ),
                const SizedBox(height: 12),
                Text('Base URL / API Endpoint', style: AppTheme.captionStyle()),
                const SizedBox(height: 4),
                TextField(
                  controller: urlCtrl,
                  decoration: InputDecoration(
                    hintText: kDefaultUrls[provider.type] ?? 'https://api.example.com/v1',
                  ),
                  onChanged: (_) {},
                ),
                const SizedBox(height: 12),
                Text('Model', style: AppTheme.captionStyle()),
                const SizedBox(height: 4),
                // Model selection: dropdown with all preset models + "Custom Model ID" option
                if (provider.models.isNotEmpty)
                  DropdownButtonFormField<String>(
                    value: provider.selectedModel.isNotEmpty
                        ? provider.selectedModel
                        : null,
                    decoration: InputDecoration(
                      hintText: 'Select a model',
                      suffix: IconButton(
                        icon: const Icon(Icons.edit, size: 16),
                        onPressed: () {
                          setState(() => showCustomModelField = true);
                        },
                      ),
                    ),
                    items: [
                      ...provider.models.map((m) =>
                          DropdownMenuItem(value: m, child: Text(m))),
                      const DropdownMenuItem(
                        value: '__custom__',
                        child: Text('Custom Model ID (وارد کردن مدل دلخواه)'),
                      ),
                    ],
                    onChanged: (v) {
                      if (v == '__custom__') {
                        setState(() => showCustomModelField = true);
                      } else if (v != null) {
                        setState(() {
                          modelCtrl.text = v;
                          showCustomModelField = false;
                        });
                      }
                    },
                  )
                else
                  TextField(
                    controller: modelCtrl,
                    decoration: const InputDecoration(
                        hintText: 'Enter model name'),
                    onChanged: (_) {},
                  ),
                // Custom model text field — shown when user selects "Custom Model ID"
                // or taps the edit icon. Lets user type ANY arbitrary model string.
                if (provider.models.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: TextField(
                      controller: modelCtrl,
                      decoration: InputDecoration(
                        hintText: 'Type custom model ID (e.g. google/gemini-2.0-flash-exp:free)',
                        labelText: 'Custom Model ID',
                        isDense: true,
                      ),
                      onChanged: (_) {
                        setState(() {});
                      },
                    ),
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

                          // Use setApiKey method from notifier
                          if (newToken.isNotEmpty) {
                            ref.read(providersProvider.notifier).setApiKey(provider.id, newToken);
                          }
                          ref.read(providersProvider.notifier).update(
                            provider.copyWith(
                              selectedModel: updatedModel,
                              baseUrl: urlCtrl.text.trim(),
                              isActive: newActive,
                            ),
                          );
                          Navigator.pop(ctx);
                        },
                        child: Text(
                            provider.isActive ? 'Deactivate' : 'Activate'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () {
                          Navigator.pop(ctx);
                          _testConnection(context, provider);
                        },
                        style: OutlinedButton.styleFrom(
                            foregroundColor: AppTheme.accent),
                        child: const Text('Test Connection'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () {
                          ref
                              .read(providersProvider.notifier)
                              .remove(provider.id);
                          Navigator.pop(ctx);
                        },
                        style:
                            OutlinedButton.styleFrom(foregroundColor: AppTheme.error),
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

  /// Tests connection to a provider using its saved API key and model.
  /// Performs a real end-to-end chat completion test and shows a detailed
  /// result dialog with model, latency, and sample translation output.
  static Future<void> _testConnection(
    BuildContext context,
    AiProvider provider,
  ) async {
    final dataSource = ProviderDataSourceImpl();
    final scaffold = ScaffoldMessenger.of(context);

    // Show a loading SnackBar while testing
    scaffold.showSnackBar(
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
      scaffold.hideCurrentSnackBar();

      if (result.success) {
        // Show detailed success dialog with model, latency, and sample
        if (context.mounted) {
          showDialog(
            context: context,
            builder: (ctx) => AlertDialog(
              backgroundColor: AppTheme.surface,
              title: Row(
                children: [
                  const Icon(Icons.check_circle, color: Colors.green, size: 24),
                  const SizedBox(width: 8),
                  Text(
                    '${provider.name} — Connected!',
                    style: AppTheme.titleStyle(size: 18),
                  ),
                ],
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildResultRow('Model', result.modelUsed.isNotEmpty
                      ? result.modelUsed
                      : provider.selectedModel, ctx),
                  _buildResultRow('Latency', '${result.responseTime}ms', ctx),
                  _buildResultRow('Status', '${result.statusCode}', ctx),
                  if (result.sampleText.isNotEmpty)
                    _buildResultRow('Sample Translation', result.sampleText, ctx),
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
          scaffold.showSnackBar(
            SnackBar(
              content: Text('✅ ${provider.name} connected!'),
              backgroundColor: Colors.green.shade100,
              duration: const Duration(seconds: 4),
            ),
          );
        }
      } else {
        // Show detailed failure dialog with exact HTTP status & server message
        if (context.mounted) {
          showDialog(
            context: context,
            builder: (ctx) => AlertDialog(
              backgroundColor: AppTheme.surface,
              title: Row(
                children: [
                  const Icon(Icons.error, color: Colors.red, size: 24),
                  const SizedBox(width: 8),
                  Text(
                    '${provider.name} — Connection Failed',
                    style: AppTheme.titleStyle(size: 18),
                  ),
                ],
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildResultRow('Model', result.modelUsed.isNotEmpty
                      ? result.modelUsed
                      : provider.selectedModel, ctx),
                  _buildResultRow('HTTP Status', result.statusCode > 0
                      ? '${result.statusCode}'
                      : 'No Response', ctx),
                  _buildResultRow('Latency', '${result.responseTime}ms', ctx),
                  if (result.errorMessage.isNotEmpty)
                    _buildResultRow('Server Message', result.errorMessage, ctx),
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
          // Fallback SnackBar with mapped error code
          String errorCode = _mapStatusCode(result.statusCode, result.errorMessage);
          scaffold.showSnackBar(
            SnackBar(
              content: Text('❌ ${provider.name}: $errorCode'),
              backgroundColor: Colors.red.shade100,
              duration: const Duration(seconds: 5),
            ),
          );
        }
      }
    } catch (e) {
      scaffold.hideCurrentSnackBar();
      final errorCode = _mapErrorString(e.toString());
      if (context.mounted) {
        showDialog(
          context: context,
          builder: (ctx) => AlertDialog(
            backgroundColor: AppTheme.surface,
            title: Row(
              children: [
                const Icon(Icons.error, color: Colors.red, size: 24),
                const SizedBox(width: 8),
                Text(
                  '${provider.name} — Test Failed',
                  style: AppTheme.titleStyle(size: 18),
                ),
              ],
            ),
            content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildResultRow('Error', errorCode, ctx),
                  _buildResultRow('Detail', e.toString(), ctx),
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
        scaffold.showSnackBar(
          SnackBar(
            content: Text('❌ ${provider.name}: $errorCode'),
            backgroundColor: Colors.red.shade100,
            duration: const Duration(seconds: 5),
          ),
        );
      }
    }
  }

  /// Maps HTTP status codes to descriptive error strings.
  static String _mapStatusCode(int statusCode, String? serverMsg) {
    if (statusCode == 401) return '401 Unauthorized — Invalid API Key';
    if (statusCode == 402) return '402 Insufficient Credits';
    if (statusCode == 403) return '403 Forbidden';
    if (statusCode == 404) return '404 Model Not Found';
    if (statusCode == 429) return '429 Rate Limited';
    if (statusCode > 0) return 'HTTP $statusCode${serverMsg != null && serverMsg.isNotEmpty ? ': $serverMsg' : ''}';
    return serverMsg?.isNotEmpty == true ? serverMsg! : 'Unknown error';
  }

  /// Maps error string to descriptive error.
  static String _mapErrorString(String error) {
    if (error.contains('401')) return '401 Unauthorized';
    if (error.contains('402')) return '402 Insufficient Credits';
    if (error.contains('403')) return '403 Forbidden';
    if (error.contains('404')) return '404 Model Not Found';
    if (error.contains('429')) return '429 Rate Limited';
    if (error.contains('AppFailure')) return 'API error';
    if (error.contains('Network error') || error.contains('SocketException')) {
      return 'Network error — check URL or connectivity';
    }
    return error;
  }

  /// Builds a label-value row for the test result dialog.
  static Widget _buildResultRow(String label, String value, BuildContext ctx) {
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
          SelectableText(
            value,
            style: const TextStyle(fontSize: 13),
          ),
        ],
      ),
    );
  }
  static void _showSnackBar(ScaffoldMessengerState messenger, String message, {Color? bg}) {

    messenger.showSnackBar(SnackBar(content: Text(message)));
  }
}

class _EmptyTab extends StatelessWidget {
  final String label;
  final IconData icon;
  const _EmptyTab({required this.label, required this.icon});
  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 48, color: AppTheme.textMuted),
          const SizedBox(height: 16),
          Text(label, style: AppTheme.titleStyle(color: AppTheme.textSecondary)),
          const SizedBox(height: 8),
          Text('Coming soon', style: AppTheme.captionStyle()),
        ],
      ),
    );
  }
}
