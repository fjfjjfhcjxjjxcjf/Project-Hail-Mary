import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers/translation_job_provider.dart';
import '../../domain/entities/translation_job.dart';

class CatStudioScreen extends ConsumerStatefulWidget {
  const CatStudioScreen({super.key});

  @override
  ConsumerState<CatStudioScreen> createState() => _CatStudioScreenState();
}

class _CatStudioScreenState extends ConsumerState<CatStudioScreen> {
  final Map<String, TextEditingController> _controllers = {};

  @override
  void initState() {
    super.initState();
  }

  @override
  void dispose() {
    for (var controller in _controllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final job = ref.watch(translationJobProvider);
    final colorScheme = Theme.of(context).colorScheme;

    if (job == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Translation Studio')),
        body: const Center(child: Text('No active translation job.')),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Live Studio Editor',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        actions: [
          FilledButton.icon(
            onPressed: () {
              // TODO: Trigger PDF/HTML LayoutExporter with edited chunks
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Saving layout and exporting...')),
              );
            },
            icon: const Icon(Icons.check_circle),
            label: const Text('Approve & Export'),
          ),
          const SizedBox(width: 16),
        ],
      ),
      body: Column(
        children: [
          // Studio Header
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            color: colorScheme.surfaceContainerHigh,
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'SOURCE (${job.sourceLanguage})',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: colorScheme.primary,
                    ),
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Text(
                    'TARGET (${job.targetLanguage})',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: colorScheme.tertiary,
                    ),
                  ),
                ),
              ],
            ),
          ),
          // Studio Workspace
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: job.chunks.length,
              itemBuilder: (context, index) {
                final chunk = job.chunks[index];

                // Initialize controller if not exists
                if (!_controllers.containsKey(chunk.id)) {
                  _controllers[chunk.id] = TextEditingController(
                    text: chunk.translatedText,
                  );
                }

                // Update controller text ONLY if it's currently empty (first load from AI)
                if (chunk.isComplete && _controllers[chunk.id]!.text.isEmpty) {
                  _controllers[chunk.id]!.text = chunk.translatedText;
                }

                return _buildTranslationRow(
                  chunk,
                  _controllers[chunk.id]!,
                  colorScheme,
                  index,
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTranslationRow(
    TranslatedChunk chunk,
    TextEditingController controller,
    ColorScheme colorScheme,
    int index,
  ) {
    final isProcessing = !chunk.isComplete;

    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: colorScheme.outlineVariant.withAlpha(100)),
      ),
      elevation: 0,
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Left Pane: Source Text (Read-Only)
            Expanded(
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: colorScheme.surfaceContainerLowest,
                  borderRadius: const BorderRadius.horizontal(
                    left: Radius.circular(12),
                  ),
                ),
                child: SelectableText(
                  chunk.originalText,
                  style: const TextStyle(fontSize: 14, height: 1.6),
                ),
              ),
            ),
            // Divider
            VerticalDivider(
              width: 1,
              thickness: 1,
              color: colorScheme.outlineVariant,
            ),
            // Right Pane: Target Text (Editable)
            Expanded(
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: colorScheme.surface,
                  borderRadius: const BorderRadius.horizontal(
                    right: Radius.circular(12),
                  ),
                ),
                child: isProcessing
                    ? const Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            CircularProgressIndicator(),
                            SizedBox(height: 8),
                            Text(
                              'AI is translating...',
                              style: TextStyle(color: Colors.grey),
                            ),
                          ],
                        ),
                      )
                    : TextField(
                        controller: controller,
                        maxLines: null,
                        decoration: const InputDecoration(
                          border: InputBorder.none,
                          isDense: true,
                          contentPadding: EdgeInsets.zero,
                        ),
                        style: const TextStyle(fontSize: 14, height: 1.6),
                        onChanged: (newValue) {
                          // TODO: Sync to TranslationMemory / Context Manager to adapt AI tone dynamically
                        },
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
