import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:file_picker/file_picker.dart';
import 'package:path_provider/path_provider.dart';

import '../../../../core/data/languages.dart';
import '../../../../core/widgets/language_picker.dart';
import '../../../translation/domain/entities/translation_job.dart';
import '../../../translation/domain/entities/ai_provider.dart';
import '../../../translation/data/sources/translation_data_source.dart';
import '../../../translation/presentation/providers/ai_providers_provider.dart';
import '../../../settings/presentation/providers/settings_provider.dart';
import '../../../document_import/domain/entities/document_element.dart';
import '../../../document_import/domain/entities/layout_parser.dart';
import '../../../document_import/data/parsers/pdf_layout_parser.dart';
import '../../../document_import/data/parsers/docx_layout_parser.dart';
import '../../../document_import/data/parsers/epub_layout_parser.dart';
import '../../../document_import/domain/services/layout_exporter.dart';
import '../../../document_import/domain/services/document_serializers.dart';
import '../../../document_import/domain/services/pipeline_stages.dart';

/// Layout-preserving document translation screen.
/// Imports file → parses layout → translates text in-place → exports with images.
class DocumentTranslationScreen extends ConsumerStatefulWidget {
  const DocumentTranslationScreen({super.key});
  @override
  ConsumerState<DocumentTranslationScreen> createState() =>
      _DocumentTranslationScreenState();
}

class _DocumentTranslationScreenState
    extends ConsumerState<DocumentTranslationScreen> {
  late String _sourceLanguage;
  late String _targetLanguage;
  TranslationProfile _selectedProfile = TranslationProfile.novel;
  String? _selectedProviderId;
  bool _initializedFromSettings = false;

  // Layout state
  String? _importedFilePath;
  String? _importedFileName;
  DocumentLayout? _originalLayout;
  DocumentLayout? _translatedLayout;
  bool _importing = false;
  bool _translating = false;
  double _progress = 0;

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
    final hasDocument = _originalLayout != null;
    final hasTranslation = _translatedLayout != null;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Document Translation'),
        actions: [
          if (hasTranslation)
            IconButton(
              icon: const Icon(Icons.download),
              tooltip: 'Export',
              onPressed: _showExportDialog,
            ),
        ],
      ),
      body: Column(
        children: [
          // Language selector
          _buildLanguageBar(colorScheme),
          // Profile chips
          _buildProfileChips(),
          // Provider selector
          _buildProviderSelector(),
          const SizedBox(height: 8),
          // Main content area
          Expanded(
            child: !hasDocument
                ? _buildImportView(colorScheme)
                : _buildDocumentView(colorScheme, hasTranslation),
          ),
        ],
      ),
    );
  }

  Widget _buildLanguageBar(ColorScheme colorScheme) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        children: [
          Expanded(
            child: _LanguageChip(
              language:
                  Languages.findByCode(_sourceLanguage)?.name ??
                  _sourceLanguage,
              onTap: () => _pickLanguage(isSource: true),
              icon: Icons.language,
            ),
          ),
          IconButton(
            icon: const Icon(Icons.swap_horiz),
            onPressed: () {
              setState(() {
                final t = _sourceLanguage;
                _sourceLanguage = _targetLanguage;
                _targetLanguage = t;
              });
            },
          ),
          Expanded(
            child: _LanguageChip(
              language:
                  Languages.findByCode(_targetLanguage)?.name ??
                  _targetLanguage,
              onTap: () => _pickLanguage(isSource: false),
              icon: Icons.translate,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildProfileChips() {
    return SizedBox(
      height: 40,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        children: TranslationProfile.values
            .map(
              (p) => Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: ChoiceChip(
                  label: Text(
                    p.displayName,
                    style: const TextStyle(fontSize: 12),
                  ),
                  selected: p == _selectedProfile,
                  onSelected: (_) => setState(() => _selectedProfile = p),
                ),
              ),
            )
            .toList(),
      ),
    );
  }

  Widget _buildProviderSelector() {
    final providers = ref.watch(activeProvidersProvider);
    if (providers.isEmpty) return const SizedBox.shrink();

    return SizedBox(
      height: 40,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        children: providers
            .map(
              (p) => Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: ChoiceChip(
                  avatar: Icon(
                    p.isFreeTier ? Icons.free_breakfast : Icons.star,
                    size: 14,
                  ),
                  label: Text(p.name, style: const TextStyle(fontSize: 11)),
                  selected: _selectedProviderId == p.id,
                  onSelected: (_) => setState(() => _selectedProviderId = p.id),
                ),
              ),
            )
            .toList(),
      ),
    );
  }

  Widget _buildImportView(ColorScheme colorScheme) {
    return Center(
      child: _importing
          ? Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const CircularProgressIndicator(),
                const SizedBox(height: 16),
                Text(
                  'Importing with layout preservation...',
                  style: TextStyle(color: colorScheme.onSurfaceVariant),
                ),
              ],
            )
          : Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.auto_stories, size: 64, color: colorScheme.primary),
                const SizedBox(height: 16),
                const Text('Import a document', style: TextStyle(fontSize: 16)),
                const SizedBox(height: 8),
                Text(
                  'Layout, images, and formatting will be preserved',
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
    );
  }

  Widget _buildDocumentView(ColorScheme colorScheme, bool hasTranslation) {
    final layout = hasTranslation ? _translatedLayout! : _originalLayout!;
    final textCount = layout.pages
        .expand((p) => p.elements)
        .whereType<TextBlock>()
        .length;
    final imgCount = layout.pages
        .expand((p) => p.elements)
        .whereType<ImageBlock>()
        .length;

    return Column(
      children: [
        // Document info card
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
                    Text(
                      _importedFileName ?? 'Document',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: colorScheme.onPrimaryContainer,
                      ),
                    ),
                    Text(
                      '${layout.pages.length} pages • $textCount text blocks • $imgCount images',
                      style: TextStyle(
                        fontSize: 12,
                        color: colorScheme.onPrimaryContainer.withAlpha(180),
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                icon: const Icon(Icons.close),
                onPressed: () => setState(() {
                  _originalLayout = null;
                  _translatedLayout = null;
                  _importedFilePath = null;
                  _importedFileName = null;
                }),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        // Progress or translate button
        if (_translating)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(
              children: [
                LinearProgressIndicator(value: _progress),
                const SizedBox(height: 8),
                Text('Translating... ${(_progress * 100).toInt()}%'),
              ],
            ),
          )
        else
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: _startLayoutTranslation,
                icon: Icon(hasTranslation ? Icons.refresh : Icons.translate),
                label: Text(
                  hasTranslation ? 'Re-translate' : 'Translate Document',
                ),
              ),
            ),
          ),
        const SizedBox(height: 8),
        // Preview
        Expanded(
          child: Container(
            margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: colorScheme.surfaceContainerHigh,
              borderRadius: BorderRadius.circular(12),
            ),
            child: _buildPreview(layout, colorScheme),
          ),
        ),
      ],
    );
  }

  Widget _buildPreview(DocumentLayout layout, ColorScheme colorScheme) {
    return ListView.builder(
      itemCount: layout.pages.length,
      itemBuilder: (ctx, i) {
        final page = layout.pages[i];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Page ${page.pageNumber}',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                color: colorScheme.primary,
              ),
            ),
            const SizedBox(height: 4),
            ...page.elements.map((el) {
              if (el is TextBlock)
                return Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Text(
                    el.text,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                );
              if (el is ImageBlock)
                return Container(
                  height: 40,
                  margin: const EdgeInsets.only(bottom: 4),
                  decoration: BoxDecoration(
                    color: colorScheme.secondaryContainer,
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: const Center(child: Icon(Icons.image, size: 20)),
                );
              return const SizedBox.shrink();
            }),
            const Divider(height: 20),
          ],
        );
      },
    );
  }

  LayoutParser? _getParser(String path) {
    final ext = path.toLowerCase().split('.').last;
    switch (ext) {
      case 'pdf':
        return PdfLayoutParser();
      case 'docx':
        return DocxLayoutParser();
      case 'epub':
        return EpubLayoutParser();
      default:
        return null;
    }
  }

  Future<void> _importDocument() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['pdf', 'epub', 'docx'],
      );
      if (result == null || result.files.isEmpty) return;
      final file = result.files.first;
      if (file.path == null) return;

      final parser = _getParser(file.path!);
      if (parser == null) {
        if (mounted)
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Unsupported format. Use PDF, DOCX, or EPUB.'),
            ),
          );
        return;
      }

      setState(() {
        _importing = true;
        _importedFileName = file.name;
        _importedFilePath = file.path;
      });

      final layout = await parser.parseLayout(file.path!);
      if (!mounted) return;
      setState(() {
        _originalLayout = layout;
        _importing = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() => _importing = false);
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Import failed: $e')));
      }
    }
  }

  void _pickLanguage({required bool isSource}) async {
    final code = await showLanguagePicker(
      context,
      currentCode: isSource ? _sourceLanguage : _targetLanguage,
    );
    if (code != null) {
      setState(() {
        if (isSource)
          _sourceLanguage = code;
        else
          _targetLanguage = code;
      });
    }
  }

  Future<void> _startLayoutTranslation() async {
    if (_originalLayout == null) return;

    // Get selected provider from settings, fallback to Google Free
    final settings = ref.read(settingsProvider);
    final providers = ref.read(activeProvidersProvider);
    AiProvider provider;

    if (_selectedProviderId != null) {
      provider = providers.firstWhere(
        (p) => p.id == _selectedProviderId,
        orElse: () => providers.isNotEmpty
            ? providers.first
            : AiProvider(
                id: 'google-free',
                name: 'Google Translate Free',
                type: ProviderType.googleFree,
                baseUrl: '',
                isFreeTier: true,
              ),
      );
    } else if (providers.isNotEmpty) {
      provider = providers.first;
    } else {
      provider = AiProvider(
        id: 'google-free',
        name: 'Google Translate Free',
        type: ProviderType.googleFree,
        baseUrl: '',
        isFreeTier: true,
      );
    }

    // Run pipeline: preprocess + classify + order + OCR + footnotes
    final pipeline = createDefaultPipeline();
    _originalLayout = await pipeline.process(_originalLayout!);

    setState(() {
      _translating = true;
      _progress = 0;
    });

    final dataSource = TranslationDataSourceImpl();
    final translatedPages = <PageLayout>[];

    try {
      for (int pi = 0; pi < _originalLayout!.pages.length; pi++) {
        final page = _originalLayout!.pages[pi];
        final newElements = <DocumentElement>[];

        for (final element in page.elements) {
          if (element is TextBlock && element.text.trim().isNotEmpty) {
            try {
              final translated = await dataSource.translateChunk(
                text: element.text,
                sourceLanguage: _sourceLanguage,
                targetLanguage: _targetLanguage,
                profile: _selectedProfile,
                provider: provider,
              );
              newElements.add(
                DocumentElement.textBlock(
                  text: translated,
                  orig: element.text,
                  x: element.x,
                  y: element.y,
                  width: element.width,
                  height: element.height,
                  fontSize: element.fontSize,
                  fontWeight: element.fontWeight,
                  fontStyle: element.fontStyle,
                  fontFamily: element.fontFamily,
                  color: element.color,
                  language: _targetLanguage,
                ),
              );
            } catch (_) {
              newElements.add(element); // Keep original on failure
            }
          } else {
            newElements.add(element); // Keep images/tables unchanged
          }
        }

        translatedPages.add(
          PageLayout(
            pageNumber: page.pageNumber,
            elements: newElements,
            pageWidth: page.pageWidth,
            pageHeight: page.pageHeight,
          ),
        );

        setState(() => _progress = (pi + 1) / _originalLayout!.pages.length);
      }

      final isRtl = ['ar', 'fa', 'he', 'ur'].contains(_targetLanguage);
      setState(() {
        _translatedLayout = DocumentLayout(
          pages: translatedPages,
          defaultDirection: isRtl ? 'rtl' : 'ltr',
          title: _originalLayout!.title,
        );
        _translating = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() => _translating = false);
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Translation failed: $e')));
      }
    }
  }

  void _showExportDialog() {
    if (_translatedLayout == null) return;
    String fmt = 'pdf';
    String dir = 'ltr';
    final name = (_importedFileName ?? 'document').replaceAll(
      RegExp(r'\.[^.]+$'),
      '',
    );

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: const Text('Export Translation'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Format:',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: ['txt', 'pdf', 'docx', 'epub', 'json', 'html', 'md']
                    .map(
                      (f) => ChoiceChip(
                        label: Text(f.toUpperCase()),
                        selected: fmt == f,
                        onSelected: (_) => setDlg(() => fmt = f),
                      ),
                    )
                    .toList(),
              ),
              const SizedBox(height: 16),
              const Text(
                'Direction:',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: [
                  ChoiceChip(
                    label: const Text('LTR'),
                    selected: dir == 'ltr',
                    onSelected: (_) => setDlg(() => dir = 'ltr'),
                  ),
                  ChoiceChip(
                    label: const Text('RTL'),
                    selected: dir == 'rtl',
                    onSelected: (_) => setDlg(() => dir = 'rtl'),
                  ),
                ],
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            OutlinedButton.icon(
              onPressed: () async {
                Navigator.pop(ctx);
                try {
                  final path = await _exportFile(fmt, dir, name);
                  if (mounted)
                    ScaffoldMessenger.of(context)
                        .showSnackBar(SnackBar(content: Text('Saved: $path')));
                } catch (e) {
                  if (mounted)
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('Export failed: $e')),
                    );
                }
              },
              icon: const Icon(Icons.save_alt),
              label: const Text('Save'),
            ),
            FilledButton.icon(
              onPressed: () async {
                Navigator.pop(ctx);
                try {
                  final path = await _exportFile(fmt, dir, name);
                  await LayoutExporter.shareFile(path, name);
                } catch (e) {
                  if (mounted)
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('Export failed: $e')),
                    );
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

  Future<String> _exportFile(String fmt, String dir, String name) async {
    switch (fmt) {
      case 'pdf':
        return LayoutExporter.exportToPdf(
          layout: _translatedLayout!,
          fileName: '${name}_translated.pdf',
          direction: dir,
        );
      case 'docx':
        return LayoutExporter.exportToDocx(
          layout: _translatedLayout!,
          fileName: '${name}_translated.docx',
        );
      case 'epub':
        return LayoutExporter.exportToEpub(
          layout: _translatedLayout!,
          fileName: '${name}_translated.epub',
        );
      case 'json':
        return LayoutExporter.exportToJson(
          layout: _translatedLayout!,
          fileName: '${name}_translated',
        );
      case 'html':
        return LayoutExporter.toHtml(_translatedLayout!);
      case 'md':
        return LayoutExporter.toMarkdown(_translatedLayout!);
      case 'txt':
        final text = _translatedLayout!.pages
            .expand((p) => p.elements)
            .whereType<TextBlock>()
            .map((e) => e.text)
            .join('\\n\\n');
        final file = File(
          '${(await getApplicationDocumentsDirectory()).path}/$name-translated.txt',
        );
        await file.writeAsString(dir == 'rtl' ? '\\u200F$text' : text);
        return file.path;
      default:
        throw Exception('Unsupported: $fmt');
    }
  }
}

class _LanguageChip extends StatelessWidget {
  final String language;
  final VoidCallback onTap;
  final IconData icon;
  const _LanguageChip({
    required this.language,
    required this.onTap,
    required this.icon,
  });
  @override
  Widget build(BuildContext context) => Material(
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
