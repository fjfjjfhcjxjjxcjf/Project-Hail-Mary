import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../../translation/domain/entities/ai_provider.dart';
import '../../../translation/presentation/providers/ai_providers_provider.dart';
import '../../domain/services/model_discovery_service.dart';

import 'package:dio/dio.dart';

import '../../../translation/data/sources/provider_data_source.dart';
import '../providers/provider_registry_provider.dart';

const _uuid = Uuid();

/// Model Discovery Screen
/// Allows users to discover and configure AI models from various providers
class ModelDiscoveryScreen extends ConsumerStatefulWidget {
  const ModelDiscoveryScreen({super.key});

  @override
  ConsumerState<ModelDiscoveryScreen> createState() =>
      _ModelDiscoveryScreenState();
}

class _ModelDiscoveryScreenState extends ConsumerState<ModelDiscoveryScreen> {
  bool _isDiscovering = false;
  Map<String, List<String>> _discoveredModels = {};
  Map<String, String?> _errors = {};

  /// Discover models for all providers
  Future<void> _discoverAllModels() async {
    setState(() {
      _isDiscovering = true;
      _errors.clear();
    });

    final registry = ref.read(providerRegistryProvider);
    final service = ModelDiscoveryService(ProviderDataSourceImpl());

    for (final provider in registry.providers) {
      if (!mounted) return;

      try {
        final models = await service.discoverModels(provider);
        if (mounted) {
          setState(() {
            _discoveredModels[provider.id] = models;
          });
        }
      } catch (e) {
        if (mounted) {
          setState(() {
            _errors[provider.id] = e.toString();
          });
        }
      }
    }

    if (mounted) {
      setState(() {
        _isDiscovering = false;
      });
    }
  }

  /// Discover models for a single provider
  Future<void> _discoverProviderModels(AiProvider provider) async {
    final dataSource = ProviderDataSourceImpl();

    try {
      final models = await dataSource.fetchModels(provider);

      // Update provider with discovered models
      final updated = provider.copyWith(
        models: models,
        selectedModel: models.isNotEmpty ? models.first : '',
      );

      ref.read(providerRegistryProvider.notifier).updateProvider(updated);

      if (mounted) {
        setState(() {
          _discoveredModels[provider.id] = models;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errors[provider.id] = e.toString();
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final registry = ref.watch(providerRegistryProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Model Discovery'),
        actions: [
          if (_isDiscovering)
            const Padding(
              padding: EdgeInsets.only(right: 16),
              child: SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            )
          else
            IconButton(
              icon: const Icon(Icons.refresh),
              onPressed: _discoverAllModels,
            ),
        ],
      ),
      body: Column(
        children: [
          // Info Banner
          Container(
            margin: const EdgeInsets.all(16),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.primaryContainer,
              borderRadius: BorderRadius.circular(8),
            ),
            child: const Row(
              children: [
                Icon(Icons.info_outline, size: 20),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Discover models from your configured providers. This will make API calls to fetch available models.',
                    style: TextStyle(fontSize: 13),
                  ),
                ),
              ],
            ),
          ),

          // Discover All Button
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: _isDiscovering ? null : _discoverAllModels,
                icon: const Icon(Icons.sync),
                label: Text(
                  _isDiscovering ? 'Discovering...' : 'Discover All Models',
                ),
              ),
            ),
          ),

          const Divider(height: 32),

          // Provider List
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              itemCount: registry.providers.length,
              itemBuilder: (context, index) {
                final provider = registry.providers[index];
                final discoveredModels = _discoveredModels[provider.id];
                final error = _errors[provider.id];
                final hasModels =
                    discoveredModels != null && discoveredModels.isNotEmpty;
                final hasError = error != null;

                return _buildProviderCard(
                  context,
                  provider,
                  discoveredModels ?? [],
                  hasModels,
                  hasError,
                  error,
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildProviderCard(
    BuildContext context,
    AiProvider provider,
    List<String> models,
    bool hasModels,
    bool hasError,
    String? error,
  ) {
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ExpansionTile(
        leading: _buildProviderIcon(provider),
        title: Text(
          provider.name,
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        subtitle: Text(
          provider.type.name,
          style: TextStyle(color: Theme.of(context).textTheme.bodySmall?.color),
        ),
        trailing: _buildStatusChip(hasModels, hasError),
        children: [
          // Discovery Button
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: () => _discoverProviderModels(provider),
                icon: const Icon(Icons.search),
                label: const Text('Discover Models'),
              ),
            ),
          ),

          // Discovered Models
          if (models.isNotEmpty)
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Discovered Models:',
                    style: TextStyle(fontWeight: FontWeight.w500),
                  ),
                  const SizedBox(height: 8),
                  ...models.map((model) => _buildModelChip(model, provider)),
                ],
              ),
            ),

          // Error Display
          if (hasError)
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                'Error: $error',
                style: const TextStyle(color: Colors.red),
              ),
            ),

          // Selected Model Display
          if (provider.selectedModel.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: Row(
                children: [
                  const Icon(Icons.check_circle, color: Colors.green, size: 16),
                  const SizedBox(width: 8),
                  Text(
                    'Selected: ${provider.selectedModel}',
                    style: const TextStyle(color: Colors.green),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildStatusChip(bool hasModels, bool hasError) {
    Color backgroundColor;
    Color textColor;
    String label;

    if (hasError) {
      backgroundColor = Colors.red.shade100;
      textColor = Colors.red.shade800;
      label = 'Error';
    } else if (hasModels) {
      backgroundColor = Colors.green.shade100;
      textColor = Colors.green.shade800;
      label = 'Found';
    } else {
      backgroundColor = Colors.grey.shade200;
      textColor = Colors.grey.shade700;
      label = 'Pending';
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

  Widget _buildProviderIcon(AiProvider provider) {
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
      child: Icon(icon, color: Theme.of(context).colorScheme.primary, size: 20),
    );
  }

  Widget _buildModelChip(String model, AiProvider provider) {
    final isSelected = model == provider.selectedModel;

    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Chip(
        label: Text(model),
        backgroundColor: isSelected
            ? Theme.of(context).colorScheme.primaryContainer
            : null,
        labelStyle: TextStyle(
          color: isSelected
              ? Theme.of(context).colorScheme.onPrimaryContainer
              : null,
          fontWeight: isSelected ? FontWeight.bold : null,
        ),
        onDeleted: isSelected
            ? null
            : () {
                // Could add option to select model here
              },
      ),
    );
  }
}
