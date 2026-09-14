import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/entities/ai_provider.dart';
import '../../data/sources/provider_data_source.dart';
import '../providers/ai_providers_provider.dart';

/// Family provider: returns a single AiProvider by id, or null if removed.
/// Each card watches this instead of the full list, so only the changed
/// card rebuilds when the user edits a key or selects a model.
final providerByIdProvider = Provider.family<AiProvider?, String>((ref, id) {
  final all = ref.watch(providersProvider).toList();
  try {
    return all.firstWhere((p) => p.id == id);
  } catch (_) {
    return null;
  }
});

class ProviderManagementScreen extends ConsumerWidget {
  const ProviderManagementScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Watch the list only for structure changes (add/remove).
    // Individual card data is watched inside each _ProviderCard.
    ref.watch(
      providersProvider.select(
        (list) => list.toList().map((p) => p.id).toList(),
      ),
    );

    final officialProviders = ref.watch(
      providersProvider.select(
        (list) =>
            list.toList().where((p) => p.type != ProviderType.custom).toList(),
      ),
    );
    final customProviders = ref.watch(
      providersProvider.select(
        (list) =>
            list.toList().where((p) => p.type == ProviderType.custom).toList(),
      ),
    );

    return Scaffold(
      appBar: AppBar(
        title: const Text('AI Providers'),
        actions: [
          IconButton(
            icon: const Icon(Icons.add),
            onPressed: () => _showAddProviderSheet(context, ref),
          ),
        ],
      ),
      body: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: Text(
                'Official Providers',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
          ),
          SliverList(
            delegate: SliverChildBuilderDelegate((context, index) {
              final provider = officialProviders[index];
              return _ProviderCard(providerId: provider.id);
            }, childCount: officialProviders.length),
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 24, 16, 8),
              child: Text(
                'Custom Providers',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
          ),
          SliverList(
            delegate: SliverChildBuilderDelegate((context, index) {
              final provider = customProviders[index];
              return _ProviderCard(providerId: provider.id);
            }, childCount: customProviders.length),
          ),
        ],
      ),
    );
  }

  void _showAddProviderSheet(BuildContext context, WidgetRef ref) {
    final nameCtrl = TextEditingController();
    final urlCtrl = TextEditingController();
    final keyCtrl = TextEditingController();
    final modelCtrl = TextEditingController();
    final tempCtrl = TextEditingController(text: '0.7');
    final maxTokensCtrl = TextEditingController(text: '4096');
    final timeoutCtrl = TextEditingController(text: '60');
    final endpointCtrl = TextEditingController();
    final customModelCtrl = TextEditingController();
    final headersCtrl = TextEditingController(text: '{}');
    ProviderType selectedType = ProviderType.custom;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => Padding(
          padding: EdgeInsets.fromLTRB(
            24,
            24,
            24,
            MediaQuery.of(ctx).viewInsets.bottom + 24,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Add Custom Provider',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(labelText: 'Provider Name'),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<ProviderType>(
                  value: selectedType,
                  items: ProviderType.values
                      .map(
                        (t) => DropdownMenuItem(value: t, child: Text(t.name)),
                      )
                      .toList(),
                  onChanged: (v) =>
                      setSheetState(() => selectedType = v ?? selectedType),
                  decoration: const InputDecoration(labelText: 'Type'),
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
                  decoration: const InputDecoration(labelText: 'API Key'),
                  obscureText: true,
                ),
                const SizedBox(height: 12),
                // Model: dropdown OR custom
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: modelCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Model ID (dropdown)',
                          hintText: 'gpt-4o-mini',
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    TextButton(
                      onPressed: () => setSheetState(() {
                        modelCtrl.text = '';
                        customModelCtrl.text = '';
                      }),
                      child: const Text('OR'),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: customModelCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Custom Model Name',
                          hintText: 'anthropic/claude-sonnet-4',
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                // Advanced settings
                ExpansionTile(
                  title: const Text(
                    'Advanced Settings',
                    style: TextStyle(fontSize: 14),
                  ),
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 8,
                      ),
                      child: TextField(
                        controller: tempCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Temperature',
                          hintText: '0.0–2.0',
                        ),
                        keyboardType: TextInputType.number,
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 8,
                      ),
                      child: TextField(
                        controller: maxTokensCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Max Tokens',
                          hintText: '1–32768',
                        ),
                        keyboardType: TextInputType.number,
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 8,
                      ),
                      child: TextField(
                        controller: timeoutCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Timeout (seconds)',
                          hintText: '10–300',
                        ),
                        keyboardType: TextInputType.number,
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 8,
                      ),
                      child: TextField(
                        controller: endpointCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Endpoint Override',
                          hintText: 'https://my-gateway.example.com/v1',
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 8,
                      ),
                      child: TextField(
                        controller: headersCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Headers (JSON)',
                          hintText: '{"Authorization": "Bearer ..."}',
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: () {
                      if (nameCtrl.text.isEmpty || urlCtrl.text.isEmpty) return;
                      final selectedModel = customModelCtrl.text.isNotEmpty
                          ? customModelCtrl.text
                          : modelCtrl.text;
                      final newProvider = AiProvider(
                        id: '',
                        name: nameCtrl.text,
                        type: selectedType,
                        baseUrl: urlCtrl.text,
                        models: modelCtrl.text.isNotEmpty
                            ? [modelCtrl.text]
                            : [],
                        selectedModel: selectedModel,
                        temperature: double.tryParse(tempCtrl.text) ?? 0.7,
                        maxTokens: int.tryParse(maxTokensCtrl.text) ?? 4096,
                        timeoutSeconds: int.tryParse(timeoutCtrl.text) ?? 60,
                        headers: _parseHeaders(headersCtrl.text),
                        endpointOverride: endpointCtrl.text,
                        customModelName: customModelCtrl.text,
                      );
                      // Apply credential via JSON round-trip
                      final json = newProvider.toJson();
                      json['apiKey'] = keyCtrl.text;
                      ref
                          .read(providersProvider.notifier)
                          .add(AiProvider.fromJson(json));
                      Navigator.pop(ctx);
                    },
                    child: const Text('Add Provider'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Map<String, String> _parseHeaders(String text) {
    try {
      final map = jsonDecode(text) as Map<String, dynamic>? ?? {};
      return map.map((k, v) => MapEntry(k, v.toString()));
    } catch (_) {
      return {};
    }
  }
}

/// Individual provider card — only rebuilds when THIS provider changes.
class _ProviderCard extends ConsumerStatefulWidget {
  final String providerId;

  const _ProviderCard({required this.providerId});

  @override
  ConsumerState<_ProviderCard> createState() => _ProviderCardState();
}

class _ProviderCardState extends ConsumerState<_ProviderCard> {
  late TextEditingController _tempCtrl;
  late TextEditingController _maxTokensCtrl;
  late TextEditingController _timeoutCtrl;
  late TextEditingController _endpointCtrl;
  late TextEditingController _headersCtrl;
  late TextEditingController _customModelCtrl;

  @override
  void initState() {
    super.initState();
    final provider = ref.read(providerByIdProvider(widget.providerId));
    _tempCtrl = TextEditingController(
      text: provider?.temperature.toString() ?? '0.7',
    );
    _maxTokensCtrl = TextEditingController(
      text: provider?.maxTokens.toString() ?? '4096',
    );
    _timeoutCtrl = TextEditingController(
      text: provider?.timeoutSeconds.toString() ?? '60',
    );
    _endpointCtrl = TextEditingController(
      text: provider?.endpointOverride ?? '',
    );
    _headersCtrl = TextEditingController(text: '{}');
    _customModelCtrl = TextEditingController(
      text: provider?.customModelName ?? '',
    );
  }

  @override
  void dispose() {
    _tempCtrl.dispose();
    _maxTokensCtrl.dispose();
    _timeoutCtrl.dispose();
    _endpointCtrl.dispose();
    _headersCtrl.dispose();
    _customModelCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final provider = ref.watch(providerByIdProvider(widget.providerId));
    if (provider == null) return const SizedBox.shrink();

    final colorScheme = Theme.of(context).colorScheme;
    final hasKey = provider.apiKey.isNotEmpty;

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  _iconForType(provider.type),
                  color: hasKey ? colorScheme.primary : colorScheme.outline,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        provider.name,
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 16,
                        ),
                      ),
                      Text(
                        provider.type.name.toUpperCase(),
                        style: TextStyle(
                          fontSize: 11,
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                // Status indicator
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: hasKey
                        ? colorScheme.primaryContainer
                        : colorScheme.errorContainer,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    hasKey ? 'Active' : 'No API Key',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w500,
                      color: hasKey
                          ? colorScheme.onPrimaryContainer
                          : colorScheme.onErrorContainer,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            // Model selector: dropdown OR custom
            if (provider.models.isNotEmpty ||
                provider.customModelName.isNotEmpty) ...[
              Text(
                'Model',
                style: TextStyle(
                  fontSize: 12,
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 4),
              if (provider.customModelName.isNotEmpty)
                TextFormField(
                  initialValue: provider.customModelName,
                  decoration: const InputDecoration(
                    isDense: true,
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    border: OutlineInputBorder(),
                    labelText: 'Custom Model',
                  ),
                  onFieldSubmitted: (v) => ref
                      .read(providersProvider.notifier)
                      .update(
                        provider.copyWith(customModelName: v, selectedModel: v),
                      ),
                )
              else
                DropdownButtonFormField<String>(
                  value: provider.selectedModel.isNotEmpty
                      ? provider.selectedModel
                      : null,
                  items: provider.models
                      .map(
                        (m) => DropdownMenuItem(
                          value: m,
                          child: Text(m, style: const TextStyle(fontSize: 13)),
                        ),
                      )
                      .toList(),
                  onChanged: (v) {
                    if (v != null) {
                      ref
                          .read(providersProvider.notifier)
                          .setSelectedModel(provider.id, v);
                    }
                  },
                  decoration: const InputDecoration(
                    isDense: true,
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                  ),
                ),
              const SizedBox(height: 12),
            ],
            // API Key field
            Text(
              'API Key',
              style: TextStyle(
                fontSize: 12,
                color: colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 4),
            _ApiKeyField(
              providerId: provider.id,
              initialValue: provider.apiKey,
              providerType: provider.type,
              onChanged: (key) {
                ref
                    .read(providersProvider.notifier)
                    .setApiKey(provider.id, key);
              },
            ),
            const SizedBox(height: 12),
            // Advanced settings
            ExpansionTile(
              title: const Text(
                'Advanced Settings',
                style: TextStyle(fontSize: 14),
              ),
              children: [
                _buildAdvancedField(
                  context: context,
                  label: 'Temperature',
                  controller: _tempCtrl,
                  onChanged: (v) => ref
                      .read(providersProvider.notifier)
                      .update(
                        provider.copyWith(
                          temperature: double.tryParse(v) ?? 0.7,
                        ),
                      ),
                ),
                _buildAdvancedField(
                  context: context,
                  label: 'Max Tokens',
                  controller: _maxTokensCtrl,
                  onChanged: (v) => ref
                      .read(providersProvider.notifier)
                      .update(
                        provider.copyWith(maxTokens: int.tryParse(v) ?? 4096),
                      ),
                ),
                _buildAdvancedField(
                  context: context,
                  label: 'Timeout (seconds)',
                  controller: _timeoutCtrl,
                  onChanged: (v) => ref
                      .read(providersProvider.notifier)
                      .update(
                        provider.copyWith(
                          timeoutSeconds: int.tryParse(v) ?? 60,
                        ),
                      ),
                ),
                _buildAdvancedField(
                  context: context,
                  label: 'Endpoint Override',
                  controller: _endpointCtrl,
                  onChanged: (v) => ref
                      .read(providersProvider.notifier)
                      .update(provider.copyWith(endpointOverride: v)),
                ),
                _buildAdvancedField(
                  context: context,
                  label: 'Custom Model Name',
                  controller: _customModelCtrl,
                  onChanged: (v) => ref
                      .read(providersProvider.notifier)
                      .update(
                        provider.copyWith(customModelName: v, selectedModel: v),
                      ),
                ),
                _buildAdvancedField(
                  context: context,
                  label: 'Headers (JSON)',
                  controller: _headersCtrl,
                  onChanged: (v) => ref
                      .read(providersProvider.notifier)
                      .update(provider.copyWith(headers: _parseHeaders(v))),
                ),
              ],
            ),
            const SizedBox(height: 12),
            // Actions
            Row(
              children: [
                TextButton.icon(
                  icon: const Icon(Icons.vpn_key, size: 16),
                  label: const Text('Test Key'),
                  onPressed: hasKey
                      ? () => _testApiKey(context, ref, provider)
                      : null,
                ),
                const Spacer(),
                if (provider.type == ProviderType.custom)
                  TextButton.icon(
                    icon: const Icon(Icons.delete_outline, size: 16),
                    label: const Text('Remove'),
                    style: TextButton.styleFrom(
                      foregroundColor: colorScheme.error,
                    ),
                    onPressed: () => _confirmDelete(context, ref, provider),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAdvancedField({
    required BuildContext context,
    required String label,
    required TextEditingController controller,
    required ValueChanged<String> onChanged,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: TextField(
        controller: controller,
        decoration: InputDecoration(
          labelText: label,
          border: const OutlineInputBorder(),
          isDense: true,
        ),
        onChanged: onChanged,
      ),
    );
  }

  Map<String, String> _parseHeaders(String text) {
    try {
      final map = jsonDecode(text) as Map<String, dynamic>? ?? {};
      return map.map((k, v) => MapEntry(k, v.toString()));
    } catch (_) {
      return {};
    }
  }

  IconData _iconForType(ProviderType type) {
    switch (type) {
      case ProviderType.openai:
        return Icons.auto_awesome;
      case ProviderType.gemini:
        return Icons.diamond;
      case ProviderType.openrouter:
        return Icons.hub;
      case ProviderType.googleAI:
        return Icons.cloud;
      case ProviderType.googleFree:
        return Icons.translate;
      case ProviderType.deepseek:
        return Icons.psychology;
      case ProviderType.claude:
        return Icons.smart_toy;
      case ProviderType.ollama:
      case ProviderType.lmStudio:
        return Icons.computer;
      case ProviderType.libreTranslate:
      case ProviderType.custom:
        return Icons.extension;
    }
  }

  void _testApiKey(
    BuildContext context,
    WidgetRef ref,
    AiProvider provider,
  ) async {
    final scaffold = ScaffoldMessenger.of(context);
    scaffold.showSnackBar(
      SnackBar(content: Text('Testing ${provider.name}...')),
    );

    final dataSource = ProviderDataSourceImpl();
    final result = await dataSource.testConnection(provider);

    scaffold.clearSnackBars();
    scaffold.showSnackBar(
      SnackBar(
        content: Text(
          result.success
              ? '${provider.name} is working! (${result.responseTime}ms, ${result.statusCode})'
              : '${provider.name} failed: ${result.errorMessage}',
        ),
        backgroundColor: result.success ? Colors.green : Colors.red,
      ),
    );
  }

  void _confirmDelete(
    BuildContext context,
    WidgetRef ref,
    AiProvider provider,
  ) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Remove Provider'),
        content: Text('Remove ${provider.name}?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              ref.read(providersProvider.notifier).remove(provider.id);
              Navigator.pop(ctx);
            },
            child: const Text('Remove'),
          ),
        ],
      ),
    );
  }
}

class _ApiKeyField extends StatefulWidget {
  final String providerId;
  final String initialValue;
  final ProviderType providerType;
  final ValueChanged<String> onChanged;

  const _ApiKeyField({
    required this.providerId,
    required this.initialValue,
    required this.providerType,
    required this.onChanged,
  });

  @override
  State<_ApiKeyField> createState() => _ApiKeyFieldState();
}

class _ApiKeyFieldState extends State<_ApiKeyField> {
  late final TextEditingController _ctrl;
  bool _obscured = true;

  @override
  void initState() {
    super.initState();
    _ctrl = TextEditingController(text: widget.initialValue);
  }

  @override
  void didUpdateWidget(_ApiKeyField oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Sync controller if the key was changed externally (e.g. loaded from storage).
    if (oldWidget.providerId != widget.providerId ||
        (oldWidget.initialValue != widget.initialValue &&
            _ctrl.text != widget.initialValue)) {
      _ctrl.text = widget.initialValue;
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: _ctrl,
      obscureText: _obscured,
      decoration: InputDecoration(
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 12,
          vertical: 10,
        ),
        hintText: _hintForType(widget.providerType),
        suffixIcon: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              icon: Icon(
                _obscured ? Icons.visibility_off : Icons.visibility,
                size: 18,
              ),
              onPressed: () => setState(() => _obscured = !_obscured),
            ),
            IconButton(
              icon: const Icon(Icons.check, size: 18),
              onPressed: () => widget.onChanged(_ctrl.text),
            ),
          ],
        ),
      ),
      onSubmitted: (v) => widget.onChanged(v),
    );
  }

  String _hintForType(ProviderType type) {
    switch (type) {
      case ProviderType.openai:
        return 'sk-...';
      case ProviderType.claude:
        return 'sk-ant-...';
      case ProviderType.gemini:
      case ProviderType.googleAI:
        return 'AIza...';
      default:
        return 'Enter API key';
    }
  }
}
