import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../domain/entities/ai_provider.dart';
import '../../data/sources/provider_data_source.dart';
import '../providers/ai_providers_provider.dart';

class ProviderManagementScreen extends ConsumerWidget {
  const ProviderManagementScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final customProviders = ref
        .watch(providersProvider)
        .toList()
        .where((p) => p.type == ProviderType.custom)
        .toList();
    final colorScheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Custom Providers'),
        actions: [
          IconButton(
            icon: const Icon(Icons.add),
            onPressed: () => _showAddProviderSheet(context, ref),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
              'Add or configure custom API providers',
              style: TextStyle(color: colorScheme.onSurfaceVariant),
            ),
          ),
          Expanded(
            child: customProviders.isEmpty
                ? Center(
                    child: Text(
                      'No custom providers added yet',
                      style: TextStyle(color: colorScheme.onSurfaceVariant),
                    ),
                  )
                : ListView.builder(
                    itemCount: customProviders.length,
                    itemBuilder: (ctx, idx) {
                      final provider = customProviders[idx];
                      return _ProviderCard(providerId: provider.id);
                    },
                  ),
          ),
        ],
      ),
    );
  }

  // ... (rest of the file, including _showAddProviderSheet and _ProviderCard)
}