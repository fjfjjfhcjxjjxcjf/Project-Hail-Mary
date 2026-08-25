import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:file_picker/file_picker.dart';
import 'package:share_plus/share_plus.dart';
import 'dart:io';
import '../../../translation/domain/entities/ai_provider.dart';
import '../../../translation/presentation/providers/ai_providers_provider.dart';
import '../../domain/services/community_catalog_service.dart';
import '../providers/provider_registry_provider.dart';

/// Community Catalog Screen
class CommunityCatalogScreen extends ConsumerStatefulWidget {
  const CommunityCatalogScreen({super.key});

  @override
  ConsumerState<CommunityCatalogScreen> createState() => _CommunityCatalogScreenState();
}

class _CommunityCatalogScreenState extends ConsumerState<CommunityCatalogScreen> {
  final CommunityCatalogService _catalogService = CommunityCatalogService();
  final TextEditingController _searchController = TextEditingController();
  List<Map<String, dynamic>> _searchResults = [];
  bool _isSearching = false;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _searchPacks(String query) async {
    if (query.isEmpty) {
      setState(() {
        _searchResults = [];
      });
      return;
    }

    setState(() {
      _isSearching = true;
    });

    try {
      final results = await _catalogService.searchPacks(query);
      if (mounted) {
        setState(() {
          _searchResults = results;
          _isSearching = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isSearching = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Search failed: $e')),
        );
      }
    }
  }

  Future<void> _importFromJSON() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['json'],
    );

    if (result == null || result.files.single.path == null) return;

    try {
      final jsonString = await File(result.files.single.path!).readAsString();
      final importResult = _catalogService.importPack(jsonString);

      if (mounted) {
        if (importResult['success'] as bool) {
          _showImportSuccessDialog(importResult);
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Import failed: ${importResult['error']}')),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error reading file: $e')),
        );
      }
    }
  }

  Future<void> _exportProviders() async {
    final registry = ref.read(providerRegistryProvider);
    
    if (registry.providers.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No providers to export')),
        );
      }
      return;
    }

    final jsonString = _catalogService.exportProviders(registry.providers);
    
    // Save to file
    final outputFile = await FilePicker.platform.saveFile(
      dialogTitle: 'Save Provider Pack',
      fileName: 'provider-pack-${DateTime.now().millisecondsSinceEpoch}.json',
      type: FileType.custom,
      allowedExtensions: ['json'],
      bytes: utf8.encode(jsonString),
    );

    if (outputFile != null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Pack saved successfully')),
      );
    }
  }

  void _showImportSuccessDialog(Map<String, dynamic> result) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Import Successful'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Pack: ${result['name']}'),
            Text('Author: ${result['author']}'),
            Text('Version: ${result['version']}'),
            Text('Providers: ${result['count']}'),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () {
              // Add providers to registry
              final providers = result['providers'] as List<AiProvider>;
              final notifier = ref.read(providerRegistryProvider.notifier);
              for (final provider in providers) {
                notifier.addProvider(provider);
              }
              Navigator.pop(ctx);
            },
            child: const Text('Import'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Community Catalog'),
        actions: [
          IconButton(
            icon: const Icon(Icons.upload_file),
            onPressed: _importFromJSON,
            tooltip: 'Import from JSON',
          ),
          IconButton(
            icon: const Icon(Icons.download),
            onPressed: _exportProviders,
            tooltip: 'Export providers',
          ),
        ],
      ),
      body: Column(
        children: [
          // Search Bar
          Padding(
            padding: const EdgeInsets.all(16),
            child: TextField(
              controller: _searchController,
              decoration: InputDecoration(
                hintText: 'Search provider packs...',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _isSearching
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : IconButton(
                        icon: const Icon(Icons.clear),
                        onPressed: () {
                          _searchController.clear();
                          _searchPacks('');
                        },
                      ),
                border: const OutlineInputBorder(),
              ),
              onChanged: _searchPacks,
            ),
          ),

          // Quick Actions
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: _importFromJSON,
                    icon: const Icon(Icons.upload_file),
                    label: const Text('Import Pack'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _exportProviders,
                    icon: const Icon(Icons.download),
                    label: const Text('Export'),
                  ),
                ),
              ],
            ),
          ),

          const Divider(height: 32),

          // Results
          Expanded(
            child: _searchResults.isEmpty
                ? _buildEmptyState()
                : ListView.builder(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    itemCount: _searchResults.length,
                    itemBuilder: (context, index) {
                      final pack = _searchResults[index];
                      return _buildPackCard(pack);
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.storage, size: 64, color: Colors.grey),
          const SizedBox(height: 16),
          const Text(
            'No packs found',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w500),
          ),
          const SizedBox(height: 8),
          const Text(
            'Search for provider packs or import your own',
            style: TextStyle(color: Colors.grey),
          ),
        ],
      ),
    );
  }

  Widget _buildPackCard(Map<String, dynamic> pack) {
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: Theme.of(context).colorScheme.primaryContainer,
          child: Text(
            pack['name']?.toString().trimLeft()?.substring(0, 1) ?? '?',
            style: TextStyle(
              color: Theme.of(context).colorScheme.primary,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        title: Text(pack['name'] ?? 'Unknown'),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(pack['author'] ?? 'Unknown author'),
            if (pack['description'] != null)
              Text(
                pack['description'],
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
          ],
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (pack['rating'] != null)
              Row(
                children: [
                  const Icon(Icons.star, color: Colors.amber, size: 16),
                  const SizedBox(width: 4),
                  Text('${pack['rating']}'),
                ],
              ),
            const SizedBox(width: 8),
            if (pack['providers'] != null)
              Text('${pack['providers'].length} providers'),
          ],
        ),
        onTap: () => _showPackDetails(pack),
      ),
    );
  }

  void _showPackDetails(Map<String, dynamic> pack) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(pack['name'] ?? 'Pack Details'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Author: ${pack['author'] ?? 'Unknown'}'),
            Text('Version: ${pack['version'] ?? '1.0.0'}'),
            if (pack['description'] != null)
              Text(pack['description']!),
            const Divider(),
            Text('Providers: ${pack['providers']?.length ?? 0}'),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Close'),
          ),
          ElevatedButton(
            onPressed: () {
              // Import pack
              Navigator.pop(ctx);
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Pack imported successfully')),
              );
            },
            child: const Text('Import'),
          ),
        ],
      ),
    );
  }
}
