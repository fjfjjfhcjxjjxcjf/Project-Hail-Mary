import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:file_picker/file_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../../../core/data/languages.dart';
import '../../../../core/widgets/language_picker.dart';
import '../../../translation/data/services/export_service.dart';
import '../../../translation/domain/entities/translation_job.dart';
import '../../../translation/domain/entities/ai_provider.dart';
import '../../../translation/presentation/providers/translation_job_provider.dart';
import '../../../translation/presentation/providers/ai_providers_provider.dart';
import '../../../settings/presentation/providers/settings_provider.dart';
import '../../../document_import/domain/entities/document_content.dart';
import '../../../document_import/domain/entities/document_parser.dart';
import '../../../document_import/domain/services/document_import_pipeline.dart';
import '../../../translation/data/services/manga_translator.dart';
import '../../../translation/data/services/image_editor.dart';
import '../../../manga/domain/services/manga_exporter.dart';

/// Dedicated screen for manga/comic/image translation.
/// Import images or CBZ files, OCR text, translate, and replace.
class MangaTranslationScreen extends ConsumerStatefulWidget {
  const MangaTranslationScreen({super.key});

  @override
  ConsumerState<MangaTranslationScreen> createState() =>
      _MangaTranslationScreenState();
}

class _MangaTranslationScreenState
    extends ConsumerState<MangaTranslationScreen> {
  late String _sourceLanguage;
  late String _targetLanguage;

  /// True when the target language is a right-to-left script (Persian, Arabic).
  bool get _isRtlTarget {
    const rtlCodes = {'fa', 'ar', 'he', 'ur', 'ps'};
    return rtlCodes.contains(_targetLanguage.toLowerCase());
  }

  TranslationProfile _selectedProfile = TranslationProfile.manga;
  String? _selectedProviderId;
  bool _initializedFromSettings = false;

  String? _importedFileName;
  DocumentContent? _importedContent;
  bool _importing = false;
  bool _processing = false;
  List<TextRegion> _regions = [];
  /// Maps page index -> detected text regions for that page's images.
  Map<int, List<TextRegion>> _pageRegionsMap = {};
  List<String> _processedImages = [];
  bool _jobComplete = false;
  List<Uint8List> _processedPageBytes = [];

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

  /// The dropdown value: the manually-selected provider if still active,
  /// otherwise the first active provider (Google Free by default).
  String? _providerDropdownValue(List<AiProvider> activeProviders) {
    if (activeProviders.isEmpty) return null;
    final selected = activeProviders
        .where((p) => p.id == _selectedProviderId)
        .firstOrNull;
    return selected?.id ?? activeProviders.first.id;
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
        ? job!.chunks
              .where((c) => c.isComplete)
              .map((c) => c.translatedText)
              .join('\n\n')
        : '';

    return Scaffold(
      appBar: AppBar(
        title: const Text('Manga Translation'),
        actions: [
          if (job != null && job.status == TranslationStatus.completed)
            PopupMenuButton<String>(
              icon: const Icon(Icons.download),
              tooltip: 'Export',
              itemBuilder: (ctx) => [
                const PopupMenuItem(value: 'cbz', child: Text('Export as CBZ')),
                const PopupMenuItem(value: 'pdf', child: Text('Export as PDF')),
                const PopupMenuItem(value: 'images', child: Text('Export Images')),
              ],
              onSelected: (format) => _exportManga(format),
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
                      final temp = _sourceLanguage;
                      _sourceLanguage = _targetLanguage;
                      _targetLanguage = temp;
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
          ),

          // Profile chips (manga-focused)
          SizedBox(
            height: 40,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: ChoiceChip(
                    label: const Text('Manga', style: TextStyle(fontSize: 12)),
                    selected: _selectedProfile == TranslationProfile.manga,
                    onSelected: (_) => setState(
                      () => _selectedProfile = TranslationProfile.manga,
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: ChoiceChip(
                    label: const Text(
                      'Balanced',
                      style: TextStyle(fontSize: 12),
                    ),
                    selected: _selectedProfile == TranslationProfile.balanced,
                    onSelected: (_) => setState(
                      () => _selectedProfile = TranslationProfile.balanced,
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: ChoiceChip(
                    label: const Text(
                      'Literal',
                      style: TextStyle(fontSize: 12),
                    ),
                    selected: _selectedProfile == TranslationProfile.literal,
                    onSelected: (_) => setState(
                      () => _selectedProfile = TranslationProfile.literal,
                    ),
                  ),
                ),
              ],
            ),
          ),

          // Provider selector — same registry as document translation:
          // Google Free (built-in) + every provider configured in Settings
          // (Gemini, OpenAI, OpenRouter, Claude, DeepSeek, custom...).
          if (activeProviders.isNotEmpty)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  Icon(
                    Icons.key,
                    size: 16,
                    color: colorScheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 8),
                  const Text('Engine: ', style: TextStyle(fontSize: 12)),
                  Expanded(
                    child: DropdownButton<String>(
                      isExpanded: true,
                      value: _providerDropdownValue(activeProviders),
                      underline: const SizedBox.shrink(),
                      items: [
                        for (final p in activeProviders)
                          DropdownMenuItem(
                            value: p.id,
                            child: Text(
                              p.type == ProviderType.googleFree
                                  ? 'Google Free (built-in)'
                                  : p.name,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 12),
                            ),
                          ),
                      ],
                      onChanged: (id) {
                        if (id != null) {
                          setState(() => _selectedProviderId = id);
                        }
                      },
                    ),
                  ),
                ],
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
                          Text(
                            'Importing manga...',
                            style: TextStyle(
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      )
                    : Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.auto_stories,
                            size: 64,
                            color: colorScheme.primary,
                          ),
                          const SizedBox(height: 16),
                          const Text(
                            'No manga imported',
                            style: TextStyle(fontSize: 16),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Supports: CBZ, ZIP, PDF, EPUB, images',
                            style: TextStyle(
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 24),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              FilledButton.icon(
                                onPressed: () => _importManga(),
                                icon: const Icon(Icons.file_open),
                                label: const Text('Import CBZ'),
                              ),
                              const SizedBox(width: 12),
                              OutlinedButton.icon(
                                onPressed: () => _importImages(),
                                icon: const Icon(Icons.photo_library),
                                label: const Text('Import Images'),
                              ),
                            ],
                          ),
                        ],
                      ),
              ),
            )
          else ...[
            // Manga info
            Container(
              margin: const EdgeInsets.symmetric(horizontal: 16),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: colorScheme.primaryContainer,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.auto_stories,
                    color: colorScheme.onPrimaryContainer,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _importedFileName ?? 'Manga',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            color: colorScheme.onPrimaryContainer,
                          ),
                        ),
                        Text(
                          '${_importedContent!.pages.length} pages • ${_regions.length} text regions detected',
                          style: TextStyle(
                            fontSize: 12,
                            color: colorScheme.onPrimaryContainer.withAlpha(
                              180,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => setState(() {
                      _importedContent = null;
                      _importedFileName = null;
                      _regions.clear();
                      _pageRegionsMap.clear();
                      _processedImages.clear();
                      _jobComplete = false;
                    }),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),

            // Process buttons
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _processing ? null : _detectTextRegions,
                      icon: const Icon(Icons.text_snippet),
                      label: const Text('Detect Text'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: isTranslating
                          ? () => ref
                                .read(translationJobProvider.notifier)
                                .cancel()
                          : _startTranslation,
                      icon: Icon(isTranslating ? Icons.stop : Icons.translate),
                      label: Text(isTranslating ? 'Cancel' : 'Translate'),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),

            // Result preview: show the translated page image (real output)
            Expanded(
              flex: 1,
              child: Container(
                margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                decoration: BoxDecoration(
                  color: colorScheme.surfaceContainerHigh,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: colorScheme.outlineVariant),
                ),
                child: _processedImages.isNotEmpty
                    ? _ProcessedImageGallery(images: _processedImages)
                    : Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.image_search,
                              size: 40,
                              color: colorScheme.onSurfaceVariant,
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'Translated pages will appear here',
                              style: TextStyle(
                                color: colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _importManga() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: [
          'cbz',
          'cbr',
          'zip',
          'rar',
          'pdf',
          'epub',
          'png',
          'jpg',
          'jpeg',
          'webp',
          'bmp',
          'tiff',
        ],
      );

      if (result == null || result.files.isEmpty) return;

      final file = result.files.first;
      if (file.path == null) return;

      setState(() {
        _importing = true;
        _importedFileName = file.name;
      });

      // Check if the file is an image — route to image import instead of text pipeline
      final ext =
          file.extension?.toLowerCase() ??
          file.name.split('.').last.toLowerCase();
      final imageExtensions = [
        'png',
        'jpg',
        'jpeg',
        'webp',
        'bmp',
        'tiff',
        'tif',
        'gif',
      ];

      if (imageExtensions.contains(ext)) {
        // Import as single image using _importImages logic
        final bytes = await File(file.path!).readAsBytes();
        final pages = <DocumentPage>[
          DocumentPage(
            pageNumber: 1,
            text: '',
            images: [DocumentImage(label: file.name, bytes: bytes)],
          ),
        ];
        setState(() {
          _importedFileName = file.name;
          _importedContent = DocumentContent(
            extractedText: '',
            pages: pages,
            metadata: DocumentMetadata(
              title: 'Imported Image',
              parserUsed: 'image_import',
              importedAt: DateTime.now(),
            ),
          );
          _importing = false;
        });
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Imported image: ${file.name}')),
          );
        }
        return;
      }

      final pipeline = DocumentImportPipeline();
      ParserResult? importResult;
      await for (final result in pipeline.importDocumentStream(file.path!)) {
        importResult = result;
      }

      if (!mounted) return;

      if (importResult == null ||
          importResult.isError ||
          importResult.content == null) {
        setState(() => _importing = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Import failed: ${importResult?.error?.message ?? "Unknown error"}',
            ),
          ),
        );
        return;
      }

      setState(() {
        _importedContent = importResult!.content;
        _importing = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() => _importing = false);
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Error: $e')));
      }
    }
  }

  Future<void> _importImages() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.image,
        allowMultiple: true,
      );

      if (result == null || result.files.isEmpty) return;

      // Create synthetic DocumentContent from images
      final pages = <DocumentPage>[];
      for (int i = 0; i < result.files.length; i++) {
        final file = result.files[i];
        if (file.path == null) continue;

        final bytes = await File(file.path!).readAsBytes();
        pages.add(
          DocumentPage(
            pageNumber: i + 1,
            text: '',
            images: [DocumentImage(label: file.name, bytes: bytes)],
          ),
        );
      }

      setState(() {
        _importedFileName = '${result.files.length} images';
        _importedContent = DocumentContent(
          extractedText: '',
          pages: pages,
          metadata: DocumentMetadata(
            title: 'Imported Images',
            parserUsed: 'image_import',
            importedAt: DateTime.now(),
          ),
        );
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Error: $e')));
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
        if (isSource) {
          _sourceLanguage = code;
        } else {
          _targetLanguage = code;
        }
      });
    }
  }

  Future<void> _detectTextRegions() async {
    if (_importedContent == null) return;

    setState(() {
      _processing = true;
      _regions.clear();
      _pageRegionsMap.clear();
      _processedImages.clear();
      _jobComplete = false;
    });

    try {
      final allRegions = <TextRegion>[];
      final tempDir = await getTemporaryDirectory();
      final Map<int, List<TextRegion>> pageRegionsMap = {};

      for (int pi = 0; pi < _importedContent!.pages.length; pi++) {
        final page = _importedContent!.pages[pi];
        final pageRegions = <TextRegion>[];

        for (int i = 0; i < page.images.length; i++) {
          final image = page.images[i];
          // Write image bytes to a temp file since analyzePage requires a file path
          final tempFile = File(
            '${tempDir.path}/manga_page_${page.pageNumber}_img_$i.png',
          );
          await tempFile.writeAsBytes(image.bytes);

          final analysis = await MangaTranslator.analyzePage(tempFile.path);
          // Tag each region with its source page number so we can route them correctly later
          for (final region in analysis.regions) {
            final tagged = TextRegion(
              left: region.left,
              top: region.top,
              right: region.right,
              bottom: region.bottom,
              detectedText: region.detectedText,
              regionType: region.regionType,
              direction: region.direction,
              estimatedFontSize: region.estimatedFontSize,
              fontFamily: region.fontFamily,
            );
            pageRegions.add(tagged);
            allRegions.add(tagged);
          }

          // Clean up temp file
          await tempFile.delete();
        }

        pageRegionsMap[pi] = pageRegions;
      }

      if (mounted) {
        setState(() {
          _regions = allRegions;
          _pageRegionsMap = pageRegionsMap;
          _processing = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Found ${allRegions.length} text regions across ${pageRegionsMap.length} pages')),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _processing = false);
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('OCR failed: $e')));
      }
    }
  }

  Future<void> _startTranslation() async {
    // Auto-detect regions if user pressed Translate without running OCR first
    if (_importedContent == null || _regions.isEmpty) {
      if (_regions.isEmpty) {
        await _detectTextRegions();
      }
      if (_regions.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('No text found. Run "Detect Text" first.'),
          ),
        );
        return;
      }
    }

    final activeProviders = ref.read(activeProvidersProvider);
    if (activeProviders.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No providers configured. Add one in Settings.')),
      );
      return;
    }
    final provider = activeProviders.firstWhere(
      (p) => p.id == _providerDropdownValue(activeProviders),
      orElse: () => activeProviders.first,
    );

    // Combine all text from regions for translation in original order
    final text = _regions.map((r) => r.detectedText ?? '').join('\n\n');

    _jobComplete = false;
    try {
      await ref.read(translationJobProvider.notifier).start(
        text: text,
        sourceLanguage: _sourceLanguage,
        targetLanguage: _targetLanguage,
        profile: _selectedProfile,
        providerId: provider.id,
        documentName: _importedFileName ?? 'Manga',
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Translation failed: $e')),
      );
      setState(() => _processing = false);
      return;
    }

    if (!mounted) return;

    // Poll until translation completes or fails
    TranslationJob? job = ref.read(translationJobProvider);
    while (job == null ||
        (job.status != TranslationStatus.completed &&
            job.status != TranslationStatus.failed &&
            job.status != TranslationStatus.cancelled)) {
      await Future.delayed(const Duration(milliseconds: 300));
      if (!mounted) return;
      job = ref.read(translationJobProvider);
    }

    // Check if translation succeeded
    if (!mounted) return;
    final finalJob = ref.read(translationJobProvider);
    if (finalJob?.status != TranslationStatus.completed) {
      final reason = finalJob?.status == TranslationStatus.failed
          ? finalJob?.errorMessage ?? 'Unknown error'
          : 'Cancelled';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Translation ${reason.toLowerCase()}')),
      );
      setState(() => _processing = false);
      return;
    }

    // Build ordered list of translations matching regions
    final translatedTexts = finalJob!.chunks
        .where((c) => c.isComplete)
        .map((c) => c.translatedText)
        .toList();

    await _processTranslatedImages(translatedTexts);
  }

  /// Process translated text back onto images using ImageEditor.
  /// Maps translated chunks back to their original page's regions in order.
  Future<void> _processTranslatedImages(List<String> translatedTexts) async {
    if (_importedContent == null || _regions.isEmpty) return;

    setState(() => _processing = true);

    try {
      final tempDir = await getTemporaryDirectory();
      final processedImages = <String>[];
      int globalChunkIndex = 0;

      for (int pi = 0; pi < _importedContent!.pages.length; pi++) {
        final page = _importedContent!.pages[pi];
        final pageRegions = _pageRegionsMap[pi] ?? [];

        for (int i = 0; i < page.images.length; i++) {
          final image = page.images[i];
          final inputPath =
              '${tempDir.path}/manga_original_${page.pageNumber}_img_$i.png';
          final outputPath =
              '${tempDir.path}/manga_translated_${page.pageNumber}_img_$i.png';

          await File(inputPath).writeAsBytes(image.bytes);

          // Take only the translations belonging to this page's regions
          final pageTexts = translatedTexts
              .skip(globalChunkIndex)
              .take(pageRegions.length)
              .toList();
          globalChunkIndex += pageRegions.length;

          if (pageRegions.isNotEmpty && pageTexts.isNotEmpty) {
            await ImageEditor.replaceTextInImage(
              imagePath: inputPath,
              textRegions: pageRegions,
              translatedTexts: pageTexts,
              outputPath: outputPath,
              rtl: _isRtlTarget,
            );
            processedImages.add(outputPath);
          } else {
            processedImages.add(inputPath);
          }
        }
      }

      if (mounted) {
        setState(() {
          _processedImages = processedImages;
          _processing = false;
          _jobComplete = true;
          // Collect raw bytes for CBZ/PDF export
          _processedPageBytes = processedImages.map((p) => File(p).readAsBytesSync()).toList();
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Processed ${processedImages.length} images')),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _processing = false);
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Image processing failed: $e')));
      }
    }
  }

  Future<void> _exportManga(String format) async {
    if (_processedPageBytes.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No translated images to export.')),
        );
      }
      return;
    }

    try {
      final exporter = MangaExporter();
      final dir = await getApplicationDocumentsDirectory();
      final baseName = (_importedFileName ?? 'manga')
          .replaceAll(RegExp(r'\.[^.]+$'), '');
      String outputPath;

      switch (format) {
        case 'cbz':
          outputPath = await exporter.exportManga(
            pages: _processedPageBytes,
            fileName: '${baseName}_translated',
            format: MangaExportFormat.cbz,
          );
          break;
        case 'pdf':
          outputPath = await exporter.exportManga(
            pages: _processedPageBytes,
            fileName: '${baseName}_translated',
            format: MangaExportFormat.pdf,
          );
          break;
        case 'images':
          outputPath = await exporter.exportManga(
            pages: _processedPageBytes,
            fileName: '${baseName}_translated_pages',
            format: MangaExportFormat.images,
          );
          break;
        default:
          throw Exception('Unknown format: $format');
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Saved to: $outputPath'),
            duration: const Duration(seconds: 5),
            action: SnackBarAction(
              label: 'Share',
              onPressed: () async {
                await Share.shareXFiles([XFile(outputPath)],
                    text: 'Translated manga: $baseName');
              },
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Export failed: $e'),
              backgroundColor: Theme.of(context).colorScheme.error),
        );
      }
    }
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
                        selected: selectedFormat == f,
                        onSelected: (_) =>
                            setDialogState(() => selectedFormat = f),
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
                    selected: selectedDirection == 'ltr',
                    onSelected: (_) =>
                        setDialogState(() => selectedDirection = 'ltr'),
                  ),
                  ChoiceChip(
                    label: const Text('RTL'),
                    selected: selectedDirection == 'rtl',
                    onSelected: (_) =>
                        setDialogState(() => selectedDirection = 'rtl'),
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
                  final path = await ExportService.exportFile(
                    job: job,
                    format: selectedFormat,
                    direction: selectedDirection,
                  );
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
                  await ExportService.exportAndShare(
                    job: job,
                    format: selectedFormat,
                    direction: selectedDirection,
                  );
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

/// Displays the translated manga pages as image thumbnails.
class _ProcessedImageGallery extends StatelessWidget {
  final List<String> images;

  const _ProcessedImageGallery({required this.images});

  @override
  Widget build(BuildContext context) {
    return GridView.builder(
      padding: const EdgeInsets.all(12),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        mainAxisSpacing: 8,
        crossAxisSpacing: 8,
        childAspectRatio: 0.7,
      ),
      itemCount: images.length,
      itemBuilder: (context, index) {
        return ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: Image.file(
            File(images[index]),
            fit: BoxFit.cover,
            errorBuilder: (_, __, ___) =>
                const Center(child: Icon(Icons.broken_image, size: 28)),
          ),
        );
      },
    );
  }
}
