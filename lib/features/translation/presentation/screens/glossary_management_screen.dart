import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/entities/glossary.dart';
import '../providers/glossary_provider.dart';

class GlossaryManagementScreen extends ConsumerWidget {
  const GlossaryManagementScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final glossaries = ref.watch(glossariesProvider);
    final colorScheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Translation Glossaries',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.add_box),
            tooltip: 'Create Glossary',
            onPressed: () => _showCreateGlossaryDialog(context, ref),
          ),
        ],
      ),
      body: glossaries.isEmpty
          ? _buildEmptyState(colorScheme, context, ref)
          : ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: glossaries.length,
              itemBuilder: (context, index) {
                final glossary = glossaries[index];
                return Card(
                  margin: const EdgeInsets.only(bottom: 16),
                  elevation: 2,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: () =>
                        _showEditGlossaryScreen(context, ref, glossary),
                    child: Padding(
                      padding: const EdgeInsets.all(16.0),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: colorScheme.primaryContainer,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Icon(
                              Icons.menu_book,
                              color: colorScheme.onPrimaryContainer,
                            ),
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  glossary.name,
                                  style: const TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  '${glossary.sourceLanguage} → ${glossary.targetLanguage}  •  ${glossary.entries.length} terms',
                                  style: TextStyle(
                                    color: colorScheme.onSurfaceVariant,
                                    fontSize: 13,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            icon: const Icon(
                              Icons.delete_outline,
                              color: Colors.redAccent,
                            ),
                            onPressed: () =>
                                _confirmDelete(context, ref, glossary),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
    );
  }

  Widget _buildEmptyState(
    ColorScheme colorScheme,
    BuildContext context,
    WidgetRef ref,
  ) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.book_outlined, size: 64, color: colorScheme.outline),
          const SizedBox(height: 16),
          const Text(
            'No glossaries yet',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          Text(
            'Create a glossary to ensure consistent term translation across your documents.',
            textAlign: TextAlign.center,
            style: TextStyle(color: colorScheme.onSurfaceVariant),
          ),
          const SizedBox(height: 24),
          FilledButton.icon(
            icon: const Icon(Icons.add),
            label: const Text('Create Glossary'),
            onPressed: () => _showCreateGlossaryDialog(context, ref),
          ),
        ],
      ),
    );
  }

  void _showCreateGlossaryDialog(BuildContext context, WidgetRef ref) {
    final nameCtrl = TextEditingController();
    final srcCtrl = TextEditingController(text: 'English');
    final tgtCtrl = TextEditingController();

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('New Glossary'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameCtrl,
              decoration: const InputDecoration(labelText: 'Glossary Name'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: srcCtrl,
              decoration: const InputDecoration(labelText: 'Source Language'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: tgtCtrl,
              decoration: const InputDecoration(labelText: 'Target Language'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              if (nameCtrl.text.isEmpty) return;
              ref
                  .read(glossariesProvider.notifier)
                  .add(
                    Glossary(
                      id: '',
                      name: nameCtrl.text,
                      sourceLanguage: srcCtrl.text,
                      targetLanguage: tgtCtrl.text,
                      createdAt: DateTime.now(),
                    ),
                  );
              Navigator.pop(ctx);
            },
            child: const Text('Create'),
          ),
        ],
      ),
    );
  }

  void _showEditGlossaryScreen(
    BuildContext context,
    WidgetRef ref,
    Glossary glossary,
  ) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => _GlossaryDetailScreen(glossaryId: glossary.id),
      ),
    );
  }

  void _confirmDelete(BuildContext context, WidgetRef ref, Glossary glossary) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Glossary'),
        content: Text(
          'Are you sure you want to delete "${glossary.name}"? This will affect AI translations relying on it.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () {
              ref.read(glossariesProvider.notifier).remove(glossary.id);
              Navigator.pop(ctx);
            },
            child: const Text('Delete'),
          ),
        ],
      ),
    );
  }
}

class _GlossaryDetailScreen extends ConsumerStatefulWidget {
  final String glossaryId;
  const _GlossaryDetailScreen({required this.glossaryId});

  @override
  ConsumerState<_GlossaryDetailScreen> createState() =>
      _GlossaryDetailScreenState();
}

class _GlossaryDetailScreenState extends ConsumerState<_GlossaryDetailScreen> {
  String _searchQuery = '';

  @override
  Widget build(BuildContext context) {
    final glossaries = ref.watch(glossariesProvider);
    final glossary = glossaries
        .where((g) => g.id == widget.glossaryId)
        .firstOrNull;
    final colorScheme = Theme.of(context).colorScheme;

    if (glossary == null)
      return Scaffold(
        appBar: AppBar(title: const Text('Error')),
        body: const Center(child: Text('Glossary not found')),
      );

    final filteredEntries = glossary.entries
        .where(
          (e) =>
              e.sourceTerm.toLowerCase().contains(_searchQuery.toLowerCase()) ||
              e.targetTerm.toLowerCase().contains(_searchQuery.toLowerCase()),
        )
        .toList();

    return Scaffold(
      appBar: AppBar(
        title: Text(glossary.name),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(60),
          child: Padding(
            padding: const EdgeInsets.all(8.0),
            child: TextField(
              decoration: InputDecoration(
                hintText: 'Search terms...',
                prefixIcon: const Icon(Icons.search),
                filled: true,
                fillColor: colorScheme.surfaceContainerHighest,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none,
                ),
              ),
              onChanged: (val) => setState(() => _searchQuery = val),
            ),
          ),
        ),
      ),
      body: filteredEntries.isEmpty
          ? const Center(child: Text('No terms found.'))
          : ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: filteredEntries.length,
              itemBuilder: (context, index) {
                final entry = filteredEntries[index];
                return Card(
                  margin: const EdgeInsets.only(bottom: 8),
                  child: ListTile(
                    title: Row(
                      children: [
                        Expanded(
                          child: Text(
                            entry.sourceTerm,
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                        ),
                        Icon(
                          Icons.arrow_forward_ios,
                          size: 14,
                          color: colorScheme.primary,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            entry.targetTerm,
                            style: TextStyle(
                              color: colorScheme.primary,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                    ),
                    subtitle: entry.context.isNotEmpty
                        ? Text(
                            entry.context,
                            style: const TextStyle(fontSize: 12),
                          )
                        : null,
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Tooltip(
                          message: 'Strictly Enforced',
                          child: Icon(
                            Icons.security,
                            size: 16,
                            color: colorScheme.tertiary,
                          ),
                        ),
                        IconButton(
                          icon: const Icon(
                            Icons.delete,
                            color: Colors.redAccent,
                          ),
                          onPressed: () => ref
                              .read(glossariesProvider.notifier)
                              .removeEntry(glossary.id, entry.id),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _addEntryDialog(glossary),
        icon: const Icon(Icons.add),
        label: const Text('Add Term'),
      ),
    );
  }

  void _addEntryDialog(Glossary glossary) {
    final srcCtrl = TextEditingController();
    final tgtCtrl = TextEditingController();
    final ctxCtrl = TextEditingController();
    bool enforceStrictly = true;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Add Terminology Rule'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: srcCtrl,
                decoration: InputDecoration(
                  labelText: 'Source (${glossary.sourceLanguage})',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: tgtCtrl,
                decoration: InputDecoration(
                  labelText: 'Target (${glossary.targetLanguage})',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: ctxCtrl,
                decoration: const InputDecoration(
                  labelText: 'Context (e.g. Character Name)',
                ),
              ),
              const SizedBox(height: 12),
              SwitchListTile(
                title: const Text(
                  'Enforce Strictly',
                  style: TextStyle(fontSize: 14),
                ),
                subtitle: const Text(
                  'AI must never alter this name.',
                  style: TextStyle(fontSize: 12),
                ),
                value: enforceStrictly,
                onChanged: (v) => setDialogState(() => enforceStrictly = v),
                contentPadding: EdgeInsets.zero,
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                if (srcCtrl.text.isEmpty || tgtCtrl.text.isEmpty) return;
                ref
                    .read(glossariesProvider.notifier)
                    .addEntry(
                      glossary.id,
                      GlossaryEntry(
                        id: '',
                        sourceTerm: srcCtrl.text,
                        targetTerm: tgtCtrl.text,
                        context: ctxCtrl.text,
                        createdAt: DateTime.now(),
                      ),
                    );
                Navigator.pop(ctx);
              },
              child: const Text('Save Rule'),
            ),
          ],
        ),
      ),
    );
  }
}
