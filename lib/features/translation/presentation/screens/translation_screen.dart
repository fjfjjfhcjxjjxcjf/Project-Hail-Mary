import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/data/languages.dart';
import '../../data/services/export_service.dart';
import '../../../../core/widgets/language_picker.dart';
import '../../../settings/presentation/providers/settings_provider.dart';
import '../../../document_import/domain/entities/document_content.dart';
import '../../../document_import/domain/services/document_import_pipeline.dart';
import '../../domain/entities/translation_job.dart';
import '../../domain/entities/ai_provider.dart';
import '../providers/translation_job_provider.dart';
import '../providers/ai_providers_provider.dart';

class TranslationScreen extends ConsumerStatefulWidget {
  const TranslationScreen({super.key});

  @override
  ConsumerState<TranslationScreen> createState() => _TranslationScreenState();
}

class _TranslationScreenState extends ConsumerState<TranslationScreen> {
  late String _sourceLanguage;
  late String _targetLanguage;
  TranslationProfile _selectedProfile = TranslationProfile.balanced;
  String? _selectedProviderId;
  bool _initializedFromSettings = false;
  bool _loadingFile = false;
  String? _loadedFileName;

  final _sourceTextController = TextEditingController();

  @override
  void dispose() {
    _sourceTextController.dispose();
    super.dispose();
  }

  /// Initialize language selectors from persisted settings (once).
  void _initFromSettings() {
    if (_initializedFromSettings) return;
    final settings = ref.read(settingsProvider);
    _sourceLanguage = settings.sourceLanguage;
    _targetLanguage = settings.targetLanguage;
    _initializedFromSettings = true;
  }

  /// Persist current language selections.
  void _persistLanguages() {
    ref.read(settingsProvider.notifier).updateLanguages(
          _sourceLanguage,
          _targetLanguage,
        );
  }

  /// Handle incoming file from document picker (query params).
  /// Uses DocumentImportPipeline — never reads files directly.
  void _handleIncomingFile() {
    final state = GoRouterState.of(context);
    final filePath = state.uri.queryParameters['file'];
    final fileName = state.uri.queryParameters['name'];
    if (filePath == null || filePath.isEmpty) return;
    if (_loadedFileName == fileName) return; // Already handled

    _loadedFileName = fileName;

    final ext = filePath.split('.').last.toLowerCase();
    final imageExtensions = ['png', 'jpg', 'jpeg', 'webp', 'bmp', 'tiff'];

    if (imageExtensions.contains(ext)) {
      _extractTextFromImage(filePath);
    } else {
      _importDocument(filePath);
    }
  }

  /// Import a document file using the DocumentImportPipeline.
  Future<void> _importDocument(String filePath) async {
    setState(() => _loadingFile = true);
    try {
      final pipeline = DocumentImportPipeline();
      final result = await pipeline.importDocument(filePath);

      if (result.isError) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Import failed: ${result.error!.message}'),
              duration: const Duration(seconds: 4),
            ),
          );
        }
        return;
      }

      final content = result.content!;
      _sourceTextController.text = content.extractedText;

      if (mounted) {
        final pageInfo = content.hasPages
            ? ' (${content.pages.length} pages)'
            : '';
        final warnMsg = result.hasWarnings
            ? ' (${result.warnings.length} warnings)'
            : '';
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Loaded ${_loadedFileName ?? "file"}$pageInfo$warnMsg — '
              '${content.totalCharacters} chars '
              '(${result.elapsedTime.inMilliseconds}ms)',
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Import error: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _loadingFile = false);
    }
  }

  /// Extract text from an image using the vision API.
  Future<void> _extractTextFromImage(String imagePath) async {
    setState(() => _loadingFile = true);
    try {
      final file = File(imagePath);
      if (!await file.exists()) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Image file not found')),
          );
        }
        return;
      }

      final bytes = await file.readAsBytes();
      final base64Image = base64Encode(bytes);

      // Find a vision-capable provider
      final activeProviders = ref.read(activeProvidersProvider);
      AiProvider? visionProvider;
      for (final p in activeProviders) {
        if (p.supportsVision) {
          visionProvider = p;
          break;
        }
      }
      visionProvider ??= activeProviders.isNotEmpty ? activeProviders.first : null;

      if (visionProvider == null) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('No AI provider configured. Add an API key in Settings.')),
          );
        }
        return;
      }

      final repository = ref.read(translationRepositoryProvider);
      final extractedText = await repository.extractTextFromImage(
        base64Image: base64Image,
        provider: visionProvider,
      );

      if (extractedText.trim().isNotEmpty) {
        _sourceTextController.text = extractedText;
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Extracted text from ${_loadedFileName ?? "image"}')),
          );
        }
      } else {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('No text found in image')),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Image OCR failed: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _loadingFile = false);
    }
  }

  /// Start a new translation job.
  void _translate() {
    final text = _sourceTextController.text.trim();
    if (text.isEmpty) return;

    final activeProviders = ref.read(activeProvidersProvider);
    final providerId = _selectedProviderId ?? activeProviders.firstOrNull?.id;
    final provider = activeProviders.firstWhere((p) => p.id == providerId);

    ref.read(translationJobProvider.notifier).start(
      text: text,
      sourceLanguage: _sourceLanguage,
      targetLanguage: _targetLanguage,
      profile: _selectedProfile,
      providerId: provider.id,
    );
  }

  /// Show recent translation jobs in a bottom sheet.
  void _showRecentJobs(BuildContext context, List<TranslationJob> jobs) {
    if (jobs.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No recent translations')),
      );
      return;
    }

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => DraggableScrollableSheet(
        initialChildSize: 0.6,
        minChildSize: 0.3,
        maxChildSize: 0.9,
        expand: false,
        builder: (ctx, scrollController) => Column(
          children: [
            // Handle bar
            Container(
              margin: const EdgeInsets.only(top: 12),
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: Theme.of(ctx).colorScheme.onSurfaceVariant.withAlpha(100),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                'Recent Translations',
                style: Theme.of(ctx).textTheme.titleLarge,
              ),
            ),
            Expanded(
              child: ListView.builder(
                controller: scrollController,
                itemCount: jobs.length,
                itemBuilder: (ctx, i) {
                  final job = jobs[i];
                  final preview = job.chunks
                      .map((c) => c.originalText)
                      .join('\n')
                      .substring(0, (job.chunks.map((c) => c.originalText).join('\n').length).clamp(0, 60));
                  return ListTile(
                    leading: Icon(
                      job.status == TranslationStatus.completed
                          ? Icons.check_circle
                          : job.status == TranslationStatus.failed
                              ? Icons.error
                              : Icons.hourglass_empty,
                      color: job.status == TranslationStatus.completed
                          ? Colors.green
                          : job.status == TranslationStatus.failed
                              ? Colors.red
                              : Colors.grey,
                    ),
                    title: Text(preview, maxLines: 2, overflow: TextOverflow.ellipsis),
                    subtitle: Text('${job.sourceLanguage} → ${job.targetLanguage} • ${job.profile.displayName}'),
                    trailing: PopupMenuButton(
                      itemBuilder: (ctx) => [
                        if (job.status == TranslationStatus.completed)
                          const PopupMenuItem(value: 'view', child: Text('View Translation')),
                        const PopupMenuItem(value: 'resume', child: Text('Resume')),
                        const PopupMenuItem(value: 'startOver', child: Text('Start Over')),
                      ],
                      onSelected: (value) {
                        Navigator.pop(ctx);
                        switch (value) {
                          case 'view':
                            // Load the translation result
                            _sourceTextController.text = job.chunks
                                .where((c) => c.isComplete)
                                .map((c) => c.translatedText)
                                .join('\n\n');
                            setState(() {
                              _sourceLanguage = job.sourceLanguage;
                              _targetLanguage = job.targetLanguage;
                              _selectedProfile = job.profile;
                            });
                            break;
                          case 'resume':
                            // Load original text for re-translation
                            _sourceTextController.text = job.chunks
                                .map((c) => c.originalText)
                                .join('\n\n');
                            setState(() {
                              _sourceLanguage = job.sourceLanguage;
                              _targetLanguage = job.targetLanguage;
                              _selectedProfile = job.profile;
                            });
                            break;
                          case 'startOver':
                            _sourceTextController.clear();
                            break;
                        }
                      },
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// A chip for language selection.
  Widget _LanguageChip({required String language, required VoidCallback onTap, IconData? icon}) {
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
              if (icon != null) Icon(icon),
              if (icon != null) const SizedBox(width: 6),
              Text(
                language,
                style: TextStyle(
                  fontSize: 14,
                  color: Theme.of(context).colorScheme.onSurface,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Debug log panel widget (temporary diagnostic tool).

  /// Show export dialog with format and direction options.
  void _showExportDialog() {
    final job = ref.watch(translationJobProvider);
    if (job == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No translation to export')),
      );
      return;
    }

    String selectedFormat = 'txt';
    String selectedDirection = 'ltr';

    final translatedText = job.chunks
        .where((c) => c.isComplete)
        .map((c) => c.translatedText)
        .join('\n\n');

    if (translatedText.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No translated text available')),
      );
      return;
    }

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Export Translation'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Format:', style: TextStyle(fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: [
                  ChoiceChip(label: const Text('TXT'), selected: selectedFormat == 'txt', onSelected: (_) => setDialogState(() => selectedFormat = 'txt')),
                  ChoiceChip(label: const Text('PDF'), selected: selectedFormat == 'pdf', onSelected: (_) => setDialogState(() => selectedFormat = 'pdf')),
                  ChoiceChip(label: const Text('DOCX'), selected: selectedFormat == 'docx', onSelected: (_) => setDialogState(() => selectedFormat = 'docx')),
                  ChoiceChip(label: const Text('EPUB'), selected: selectedFormat == 'epub', onSelected: (_) => setDialogState(() => selectedFormat = 'epub')),
                ],
              ),
              const SizedBox(height: 16),
              const Text('Text Direction:', style: TextStyle(fontWeight: FontWeight.bold)),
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
              onPressed: () {
                Navigator.pop(ctx);
                _performExport(format: selectedFormat, direction: selectedDirection, share: false);
              },
              icon: const Icon(Icons.save_alt),
              label: const Text('Save'),
            ),
            FilledButton.icon(
              onPressed: () {
                Navigator.pop(ctx);
                _performExport(format: selectedFormat, direction: selectedDirection, share: true);
              },
              icon: const Icon(Icons.share),
              label: const Text('Share'),
            ),
          ],
        ),
      ),
    );
  }

  /// Perform the actual export.
  Future<void> _performExport({required String format, required String direction, required bool share}) async {
    final job = ref.watch(translationJobProvider);
    if (job == null) return;
    try {
      // Export file and get path
      final path = await ExportService.exportFile(job: job, format: format, direction: direction);

      if (!mounted) return;

      if (share) {
        // Share the file
        await ExportService.exportAndShare(job: job, format: format, direction: direction);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Shared as ${format.toUpperCase()}')));
      } else {
        // Show success with file path
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('Saved to: $path'),
          duration: const Duration(seconds: 4),
        ));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Export failed: $e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    _initFromSettings();

    final colorScheme = Theme.of(context).colorScheme;
    final job = ref.watch(translationJobProvider);
    final activeProviders = ref.watch(activeProvidersProvider);

    // Handle incoming file from document picker (deferred to after first build)
    WidgetsBinding.instance.addPostFrameCallback((_) => _handleIncomingFile());

    final sourceLang = Languages.findByCode(_sourceLanguage);
    final targetLang = Languages.findByCode(_targetLanguage);

    final isTranslating = job?.status == TranslationStatus.inProgress;
    final isFailed = job?.status == TranslationStatus.failed;
    final isCancelled = job?.status == TranslationStatus.cancelled;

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
        title: const Text('Translate'),
        actions: [
          IconButton(
            icon: const Icon(Icons.history),
            tooltip: 'Recent Translations',
            onPressed: () {
              final jobs = ref.read(pastJobsProvider);
              _showRecentJobs(context, jobs);
            },
          ),
          IconButton(
            icon: const Icon(Icons.download),
            tooltip: 'Export Translation',
            onPressed: _showExportDialog,
          ),
          ),
          PopupMenuButton(
            itemBuilder: (ctx) => [
              const PopupMenuItem(value: 'providers', child: Text('Manage Providers')),
              const PopupMenuItem(value: 'glossaries', child: Text('Glossaries')),
            ],
            onSelected: (v) {
              if (v == 'providers') context.push('/providers');
              if (v == 'glossaries') context.push('/glossaries');
            },
          ),
        ],
      ),
      body: Column(
        children: [
          // Language selector bar
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Row(
              children: [
                Expanded(
                  child: _LanguageChip(
                    language: sourceLang?.name ?? 'Auto Detect',
                    onTap: () async {
                      final code = await showLanguagePicker(
                        context,
                        currentCode: _sourceLanguage,
                        includeAutoDetect: true,
                      );
                      if (code != null) {
                        setState(() => _sourceLanguage = code);
                        _persistLanguages();
                      }
                    },
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: IconButton(
                    icon: const Icon(Icons.swap_horiz),
                    onPressed: _sourceLanguage == 'auto'
                        ? null
                        : () {
                            setState(() {
                              final temp = _sourceLanguage;
                              _sourceLanguage = _targetLanguage;
                              _targetLanguage = temp;
                            });
                            _persistLanguages();
                          },
                    style: IconButton.styleFrom(
                      backgroundColor: colorScheme.primaryContainer,
                    ),
                  ),
                ),
                Expanded(
                  child: _LanguageChip(
                    language: targetLang?.name ?? 'Select',
                    onTap: () async {
                      final code = await showLanguagePicker(
                        context,
                        currentCode: _targetLanguage,
                        includeAutoDetect: false,
                      );
                      if (code != null) {
                        setState(() => _targetLanguage = code);
                        _persistLanguages();
                      }
                    },
                  ),
                ),
              ],
            ),
          ),
          // Profile selector
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: SizedBox(
              height: 36,
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: TranslationProfile.values
                    .map((p) => Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ChoiceChip(
                            label: Text(p.displayName, style: const TextStyle(fontSize: 12)),
                            selected: _selectedProfile == p,
                            onSelected: (_) => setState(() => _selectedProfile = p),
                          ),
                        ))
                    .toList(),
              ),
            ),
          ),
          // Provider selector
          if (activeProviders.length > 1)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Row(
                children: [
                  Icon(Icons.smart_toy, size: 16, color: colorScheme.onSurfaceVariant),
                  const SizedBox(width: 8),
                  Expanded(
                    child: DropdownButton<String>(
                      isExpanded: true,
                      isDense: true,
                      value: _selectedProviderId ?? activeProviders.first.id,
                      underline: const SizedBox(),
                      items: activeProviders
                          .map((p) => DropdownMenuItem(value: p.id, child: Text(p.name, style: const TextStyle(fontSize: 13))))
                          .toList(),
                      onChanged: (v) => setState(() => _selectedProviderId = v),
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 8),
          // Loading indicator for file import
          if (_loadingFile)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                  SizedBox(width: 8),
                  Text('Loading file...'),
                ],
              ),
            ),
          // Source text
          Expanded(
            flex: 2,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: TextField(
                controller: _sourceTextController,
                maxLines: null,
                expands: true,
                textAlignVertical: TextAlignVertical.top,
                decoration: InputDecoration(
                  hintText: 'Enter or paste text to translate...',
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  contentPadding: const EdgeInsets.all(16),
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          // Translated text / error display
          Expanded(
            flex: 2,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: isFailed || isCancelled
                      ? colorScheme.errorContainer
                      : colorScheme.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: isFailed || isCancelled ? colorScheme.error : colorScheme.outlineVariant,
                  ),
                ),
                child: Stack(
                  children: [
                    SingleChildScrollView(
                      child: _buildResultContent(
                        translatedText: translatedText,
                        isTranslating: isTranslating,
                        isFailed: isFailed,
                        isCancelled: isCancelled,
                        errorMessage: job?.errorMessage,
                        colorScheme: colorScheme,
                      ),
                    ),
                    if (isTranslating)
                      Positioned(
                        top: 0,
                        right: 0,
                        child: SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            value: job?.progress,
                            strokeWidth: 2,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
          // Action buttons
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                // Progress bar during translation
                if (isTranslating)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Column(
                      children: [
                        LinearProgressIndicator(
                          value: job?.progress,
                          minHeight: 6,
                          borderRadius: BorderRadius.circular(3),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${((job?.progress ?? 0) * 100).toInt()}% • ${job?.chunks.where((c) => c.isComplete).length ?? 0}/${job?.chunks.length ?? 0} chunks',
                          style: TextStyle(
                            fontSize: 12,
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                // Error message display
                if (isFailed && job?.errorMessage != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: colorScheme.errorContainer,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.error_outline, color: colorScheme.error, size: 20),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              job!.errorMessage!,
                              style: TextStyle(color: colorScheme.onErrorContainer, fontSize: 13),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                // Button row
                Row(
                  children: [
                    Expanded(
                      child: isTranslating
                          ? FilledButton.icon(
                              onPressed: () {
                                debugPrint('Cancel button pressed');
                                ref.read(translationJobProvider.notifier).cancel();
                              },
                              icon: const Icon(Icons.stop),
                              label: const Text('Cancel'),
                              style: FilledButton.styleFrom(
                                backgroundColor: colorScheme.error,
                              ),
                            )
                          : isFailed
                              ? FilledButton.icon(
                                  onPressed: _translate,
                                  icon: const Icon(Icons.refresh),
                                  label: const Text('Retry'),
                                )
                              : FilledButton.icon(
                                  onPressed: _translate,
                                  icon: const Icon(Icons.translate),
                                  label: const Text('Translate'),
                                ),
                    ),
                    const SizedBox(width: 12),
                    IconButton.filledTonal(
                      icon: const Icon(Icons.copy),
                      tooltip: 'Copy translation',
                      onPressed: translatedText.isEmpty
                          ? null
                          : () {
                              Clipboard.setData(ClipboardData(text: translatedText));
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(content: Text('Copied to clipboard')),
                              );
                            },
                    ),
                    const SizedBox(width: 8),
                    IconButton.filledTonal(
                      icon: const Icon(Icons.delete_outline),
                      tooltip: 'Clear',
                      onPressed: () {
                        _sourceTextController.clear();
                      },
                    ),
                  ],
                ),
              ],
            ),
          ),
          // Debug log panel
        ],
      ),
    );
  }

  Widget _buildResultContent({
    required String translatedText,
    required bool isTranslating,
    required bool isFailed,
    required bool isCancelled,
    String? errorMessage,
    required ColorScheme colorScheme,
  }) {
    if (isFailed) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.error_outline, color: colorScheme.error, size: 18),
              const SizedBox(width: 8),
              Text(
                'Translation Failed',
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  color: colorScheme.onErrorContainer,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            errorMessage ?? 'An unknown error occurred',
            style: TextStyle(color: colorScheme.onErrorContainer),
          ),
        ],
      );
    }

    if (isCancelled) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.cancel_outlined, color: colorScheme.error, size: 18),
              const SizedBox(width: 8),
              Text(
                'Translation Cancelled',
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  color: colorScheme.onErrorContainer,
                ),
              ),
            ],
          ),
        ],
      );
    }

    if (isTranslating && translatedText.isEmpty) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2, color: colorScheme.primary),
              ),
              const SizedBox(width: 8),
              Text(
                'Translating...',
                style: TextStyle(color: colorScheme.onSurfaceVariant),
              ),
            ],
          ),
        ],
      );
    }

    return SelectableText(
      translatedText.isEmpty ? 'Translation will appear here' : translatedText,
      style: TextStyle(color: colorScheme.onSurface),
    );
  }
}