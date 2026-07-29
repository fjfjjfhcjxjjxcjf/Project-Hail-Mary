import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:file_picker/file_picker.dart';
import '../../../../core/data/languages.dart';
import '../../../../core/widgets/language_picker.dart';
import '../../../translation/data/services/export_service.dart';
import '../../../translation/domain/entities/translation_job.dart';
import '../../../translation/domain/entities/ai_provider.dart';
import '../../../translation/presentation/providers/translation_job_provider.dart';
import '../../../translation/presentation/providers/ai_providers_provider.dart';
import '../../../settings/presentation/providers/settings_provider.dart';
import '../../../document_import/domain/entities/document_content.dart';
import '../../../document_import/domain/services/document_import_pipeline.dart';

/// Dedicated screen for document/book translation.
/// Import a file (PDF, EPUB, DOCX, TXT, CBZ), translate all text, export.
class DocumentTranslationScreen extends ConsumerStatefulWidget {
  const DocumentTranslationScreen({super.key});

  @override
  ConsumerState<DocumentTranslationScreen> createState() => _DocumentTranslationScreenState();
}

class _DocumentTranslationScreenState extends ConsumerState<DocumentTranslationScreen> {
  late String _sourceLanguage;
  late String _targetLanguage;
  TranslationProfile _selectedProfile = TranslationProfile.novel;
  String? _selectedProviderId;
  bool _initializedFromSettings = false;

  String? _importedFileName;
  DocumentContent? _importedContent;
  bool _importing = false;

  @override
  void dispose() {
    super.dispose();
  }

  void _initFromSettings() {
    if (_initializedFromSettings) return;
    _initializedFromSettings = true;
    final settings = ref.read(settingsProvider);
    _sourceLanguage = settings.sourceLanguage;
    _targetLanguage = settings.targetLanguage;
  }

  @override
  Widget build(BuildContext context) {
    _initFromSettings();
    final colorScheme = Theme.of(context).colorScheme;
    final job = ref.watch(translationJobProvider);
    final activeProviders = ref.watch(activeProvidersProvider);

    final isTranslating = job?.status == TranslationStatus.inProgress;
    final translatedText = job?.status == TranslationStatus.completed
        ? ref.read(translationJobProvider.notifier).getTranslatedText()
        : job?.status == TranslationStatus.inProgress
            ? job!.chunks.where((c) => c.isComplete).map((c) => c.translatedText).join('\n\n')
            : '';

    return Scaffold(
      appBar: AppBar(
        title: const Text('Document Translation'),
        actions: [
          if (job != null && job.status == TranslationStatus.completed)
            IconButton(
              icon: const Icon(Icons.download),
              tooltip: 'Export',
              onPressed: () => _showExportDialog(job),
            ),
        ],
      ),
      body: Column(
        children: [
          // Language selector
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Row(
              children: [
                Expanded(
                  child: _LanguageChip(
                    language: Languages.findByCode(_sourceLanguage)?.name ?? _sourceLanguage,
                    onTap: () => _pickLanguage(isSource: true),
                    icon: Icons.language,
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.swap_horiz),
                  onPressed: () {
                    setState(() {
                      final temp = _sourceLanguage;
                      _sourceLanguage = _targetLanguage;
                      _targetLanguage = temp;
                    });
                  },
                ),
                Expanded(
                  child: _LanguageChip(
                    language: Languages.findByCode(_targetLanguage)?.name ?? _targetLanguage,
                    onTap: () => _pickLanguage(isSource: false),
                    icon: Icons.translate,
                  ),
                ),
              ],
            ),
          ),

          // Profile chips
          SizedBox(
            height: 40,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              children: TranslationProfile.values.map((p) {
                final selected = p == _selectedProfile;
                return Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: ChoiceChip(
                    label: Text(p.displayName, style: const TextStyle(fontSize: 12)),
                    selected: selected,
                    onSelected: (_) => setState(() => _selectedProfile = p),
                  ),
                );
              }).toList(),
            ),
          ),
          const SizedBox(height: 8),

          // Import area
          if (_importedContent == null)
            Expanded(
              child: Center(
                child: _importing
                    ? Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const CircularProgressIndicator(),
                          const SizedBox(height: 16),
                          Text('Importing document...', style: TextStyle(color: colorScheme.onSurfaceVariant)),
                        ],
                      )
                    : Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.upload_file, size: 64, color: colorScheme.primary),
                          const SizedBox(height: 16),
                          const Text('No document imported', style: TextStyle(fontSize: 16)),
                          const SizedBox(height: 8),
                          Text(
                            'Supports: PDF, EPUB, DOCX, TXT, CBZ',
                            style: TextStyle(color: colorScheme.onSurfaceVariant),
                          ),
                          const SizedBox(height: 24),
                          FilledButton.icon(
                            onPressed: _importDocument,
                            icon: const Icon(Icons.file_open),
                            label: const Text('Import Document'),
                          ),
                        ],
                      ),
              ),
            )
          else ...[
            // Document info
            Container(
              margin: const EdgeInsets.symmetric(horizontal: 16),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: colorScheme.primaryContainer,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  Icon(Icons.description, color: colorScheme.onPrimaryContainer),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(_importedFileName ?? 'Document',
                            style: TextStyle(fontWeight: FontWeight.bold, color: colorScheme.onPrimaryContainer)),
                        Text(
                          '${_importedContent!.pages.length} pages • ${_importedContent!.extractedText.length} chars',
                          style: TextStyle(fontSize: 12, color: colorScheme.onPrimaryContainer.withAlpha(180)),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => setState(() {
                      _importedContent = null;
                      _importedFileName = null;
                    }),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),

            // Translate button
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: isTranslating
                      ? () => ref.read(translationJobProvider.notifier).cancel()
                      : _startTranslation,
                  icon: Icon(isTranslating ? Icons.stop : Icons.translate),
                  label: Text(isTranslating ? 'Cancel' : 'Translate Document'),
                ),
              ),
            ),
            const SizedBox(height: 8),

            // Result preview
            Expanded(
              flex: 1,
              child: Container(
                margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: colorScheme.surfaceContainerHigh,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: translatedText.isNotEmpty
                    ? SelectableText(translatedText)
                    : Center(
                        child: Text(
                          'Translation will appear here',
                          style: TextStyle(color: colorScheme.onSurfaceVariant),
                        ),
                      ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _importDocument() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['pdf', 'epub', 'docx', 'txt', 'cbz', 'md'],
      );

      if (result == null || result.files.isEmpty) return;

      final file = result.files.first;
      if (file.path == null) return;

      setState(() {
        _importing = true;
        _importedFileName = file.name;
      });

      final pipeline = DocumentImportPipeline();
      final importResult = await pipeline.importDocument(file.path!);

      if (!mounted) return;

      if (importResult.isError) {
        setState(() => _importing = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Import failed: ${importResult.error!.message}')),
        );
        return;
      }

      setState(() {
        _importedContent = importResult.content!;
        _importing = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() => _importing = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e')),
        );
      }
    }
  }

  void _pickLanguage({required bool isSource}) {
    showModalBottomSheet(
      context: context,
      builder: (ctx) => LanguagePicker(
        onSelected: (lang) {
          setState(() {
            if (isSource) {
              _sourceLanguage = lang.code;
            } else {
              _targetLanguage = lang.code;
            }
          });
          Navigator.pop(ctx);
        },
      ),
    );
  }

  Future<void> _startTranslation() async {
    if (_importedContent == null) return;

    final text = _importedContent!.extractedText;
    if (text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No text found in document')),
      );
      return;
    }

    final activeProviders = ref.read(activeProvidersProvider);
    final provider = activeProviders.firstWhere(
      (p) => p.id == _selectedProviderId,
      orElse: () => activeProviders.first,
    );

    ref.read(translationJobProvider.notifier).startTranslation(
      text: text,
      sourceLanguage: _sourceLanguage,
      targetLanguage: _targetLanguage,
      profile: _selectedProfile,
      provider: provider,
      documentName: _importedFileName ?? 'Document',
    );
  }

  void _showExportDialog(TranslationJob job) {
    String selectedFormat = 'pdf';
    String selectedDirection = 'ltr';

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Export Translation'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Format:', style: TextStyle(fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: ['txt', 'pdf', 'docx', 'epub'].map((f) => ChoiceChip(
                  label: Text(f.toUpperCase()),
                  selected: selectedFormat == f,
                  onSelected: (_) => setDialogState(() => selectedFormat = f),
                )).toList(),
              ),
              const SizedBox(height: 16),
              const Text('Direction:', style: TextStyle(fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: [
                  ChoiceChip(label: const Text('LTR'), selected: selectedDirection == 'ltr', onSelected: (_) => setDialogState(() => selectedDirection = 'ltr')),
                  ChoiceChip(label: const Text('RTL'), selected: selectedDirection == 'rtl', onSelected: (_) => setDialogState(() => selectedDirection = 'rtl')),
                ],
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            OutlinedButton.icon(
              onPressed: () async {
                Navigator.pop(ctx);
                try {
                  final path = await ExportService.exportFile(job: job, format: selectedFormat, direction: selectedDirection);
                  if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Saved: $path')));
                } catch (e) {
                  if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Export failed: $e')));
                }
              },
              icon: const Icon(Icons.save_alt),
              label: const Text('Save'),
            ),
            FilledButton.icon(
              onPressed: () async {
                Navigator.pop(ctx);
                try {
                  await ExportService.exportAndShare(job: job, format: selectedFormat, direction: selectedDirection);
                } catch (e) {
                  if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Export failed: $e')));
                }
              },
              icon: const Icon(Icons.share),
              label: const Text('Share'),
            ),
          ],
        ),
      ),
    );
  }
}

class _LanguageChip extends StatelessWidget {
  final String language;
  final VoidCallback onTap;
  final IconData icon;

  const _LanguageChip({required this.language, required this.onTap, required this.icon});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Theme.of(context).colorScheme.surfaceContainerHigh,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 16),
              const SizedBox(width: 6),
              Text(language, style: const TextStyle(fontSize: 13)),
            ],
          ),
        ),
      ),
    );
  }
}
