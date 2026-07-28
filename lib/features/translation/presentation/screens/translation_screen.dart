import 'dart:convert';

import 'dart:io';

import 'package:flutter/material.dart';

import 'package:flutter/services.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:go_router/go_router.dart';

import '../../../../core/data/languages.dart';

// Debug log removed

import '../../../../core/widgets/language_picker.dart';

import '../../../settings/presentation/providers/settings_provider.dart';

import '../../../document_import/domain/entities/document_content.dart';

import '../../../document_import/domain/services/document_import_pipeline.dart';

import '../../domain/entities/translation_job.dart';

import '../../domain/entities/ai_provider.dart';

import '../providers/translation_job_provider.dart';

import '../providers/ai_providers_provider.dart';

import '../../data/services/export_service.dart';
import '../../data/services/footnote_service.dart';



class TranslationScreen extends ConsumerStatefulWidget {


  TranslationJob? get currentJob {
    try {
      return ref.read(translationJobProvider.notifier).currentJob;
    } catch (e) {
      print('Error getting current job: $e');
      return null;
    }
  }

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

  // bool _showDebugLog removed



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

    showModalBottomSheet(

      context: context,

      isScrollControlled: true,

      builder: (ctx) => DraggableScrollableSheet(

        initialChildSize: 0.7,

        minChildSize: 0.3,

        maxChildSize: 0.95,

        expand: false,

        builder: (ctx, scrollController) => Column(

          children: [

            // Header

            Container(

              padding: const EdgeInsets.all(16),

              child: Row(

                children: [

                  const Icon(Icons.history, size: 20),

                  const SizedBox(width: 8),

                  Text('Recent Translations (${jobs.length})',

                    style: Theme.of(context).textTheme.titleMedium),

                  const Spacer(),

                  IconButton(

                    icon: const Icon(Icons.close),

                    onPressed: () => Navigator.pop(ctx),

                  ),

                ],

              ),

            ),

            const Divider(height: 1),

            // Jobs list

            Expanded(

              child: ListView.builder(

                controller: scrollController,

                itemCount: jobs.length,

                itemBuilder: (ctx, i) {

                  final job = jobs[i];

                  final preview = job.chunks

                      .map((c) => c.originalText)

                      .join('\n')

                      .substring(0, (job.chunks.map((c) => c.originalText).join('\n').length).clamp(0, 50));

                  final completedChunks = job.chunks.where((c) => c.isComplete).length;

                  final totalChunks = job.chunks.length;

                  final hasTranslation = job.chunks.any((c) => c.translatedText.isNotEmpty);



                  return Card(

                    margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),

                    child: ListTile(

                      leading: Icon(

                        job.status == TranslationStatus.completed

                            ? Icons.check_circle

                            : job.status == TranslationStatus.failed

                                ? Icons.error_outline

                                : job.status == TranslationStatus.inProgress

                                    ? Icons.hourglass_top

                                    : Icons.pending,

                        color: job.status == TranslationStatus.completed

                            ? Colors.green

                            : job.status == TranslationStatus.failed

                                ? Colors.red

                                : Colors.grey,

                        size: 28,

                      ),

                      title: Text(

                        preview.isEmpty ? 'Untitled' : '$preview...',

                        maxLines: 1,

                        overflow: TextOverflow.ellipsis,

                        style: const TextStyle(fontSize: 13),

                      ),

                      subtitle: Column(

                        crossAxisAlignment: CrossAxisAlignment.start,

                        children: [

                          Text(

                            '${job.sourceLanguage} → ${job.targetLanguage} • ${job.profile.name}',

                            style: const TextStyle(fontSize: 11),

                          ),

                          if (totalChunks > 0)

                            Text(

                              job.status == TranslationStatus.completed

                                  ? 'Completed • $totalChunks chunks'

                                  : job.status == TranslationStatus.failed

                                      ? 'Failed at chunk $completedChunks/$totalChunks'

                                      : '$completedChunks/$totalChunks chunks translated',

                              style: TextStyle(

                                fontSize: 10,

                                color: job.status == TranslationStatus.completed

                                    ? Colors.green

                                    : job.status == TranslationStatus.failed

                                        ? Colors.red

                                        : Colors.orange,

                              ),

                            ),

                        ],

                      ),

                      isThreeLine: true,

                      trailing: PopupMenuButton<String>(

                        onSelected: (value) {

                          Navigator.pop(ctx);

                          if (value == 'resume') {

                            _resumeJob(job);

                          } else if (value == 'view') {

                            _viewTranslation(job);

                          } else if (value == 'retry') {

                            _retryJob(job);

                          }

                        },

                        itemBuilder: (ctx) => [

                          if (job.status != TranslationStatus.completed)

                            const PopupMenuItem(

                              value: 'resume',

                              child: ListTile(

                                leading: Icon(Icons.play_arrow, color: Colors.blue),

                                title: Text('Resume Translation'),

                                dense: true,

                              ),

                            ),

                          if (hasTranslation)

                            const PopupMenuItem(

                              value: 'view',

                              child: ListTile(

                                leading: Icon(Icons.visibility, color: Colors.green),

                                title: Text('View Translation'),

                                dense: true,

                              ),

                            ),

                          const PopupMenuItem(

                            value: 'retry',

                            child: ListTile(

                              leading: Icon(Icons.refresh, color: Colors.orange),

                              title: Text('Start Over'),

                              dense: true,

                            ),

                          ),

                        ],

                      ),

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



  /// Resume a failed/incomplete translation job.

  void _resumeJob(TranslationJob job) {

    // Find the first incomplete chunk

    final incompleteChunks = job.chunks.where((c) => !c.isComplete).toList();

    if (incompleteChunks.isEmpty) {

      ScaffoldMessenger.of(context).showSnackBar(

        const SnackBar(content: Text('Translation is already complete')),

      );

      return;

    }



    // Load the original text and settings

    _sourceTextController.text = job.chunks.map((c) => c.originalText).join('\n\n');

    setState(() {

      _sourceLanguage = job.sourceLanguage;

      _targetLanguage = job.targetLanguage;

      _selectedProfile = job.profile;

      _selectedProviderId = job.providerId;

    });



    // Start translation

    _translate();



    ScaffoldMessenger.of(context).showSnackBar(

      SnackBar(

        content: Text('Resuming from chunk ${job.chunks.where((c) => c.isComplete).length + 1}/${job.chunks.length}'),

        duration: const Duration(seconds: 2),

      ),

    );

  }



  /// View the translation result of a completed job.

  void _viewTranslation(TranslationJob job) {

    final translatedText = job.chunks

        .where((c) => c.isComplete)

        .map((c) => c.translatedText)

        .join('\n\n');



    if (translatedText.isEmpty) {

      ScaffoldMessenger.of(context).showSnackBar(

        const SnackBar(content: Text('No translation available')),

      );

      return;

    }



    _sourceTextController.text = translatedText;

    setState(() {

      _sourceLanguage = job.sourceLanguage;

      _targetLanguage = job.targetLanguage;

      _selectedProfile = job.profile;

    });



    ScaffoldMessenger.of(context).showSnackBar(

      SnackBar(content: Text('Loaded translation (${translatedText.length} chars)')),

    );

  }



  /// Retry a translation job from scratch.

  void _retryJob(TranslationJob job) {

    _sourceTextController.text = job.chunks.map((c) => c.originalText).join('\n\n');

    setState(() {

      _sourceLanguage = job.sourceLanguage;

      _targetLanguage = job.targetLanguage;

      _selectedProfile = job.profile;

      _selectedProviderId = job.providerId;

    });



    // Start fresh translation

    _translate();

  }





  /// Show export dialog with format and direction options.

  void _showExportDialog() {

    final job = currentJob;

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

              // Format selection

              const Text('Format:', style: TextStyle(fontWeight: FontWeight.bold)),

              const SizedBox(height: 8),

              Wrap(

                spacing: 8,

                children: [

                  ChoiceChip(

                    label: const Text('TXT'),

                    selected: selectedFormat == 'txt',

                    onSelected: (_) => setDialogState(() => selectedFormat = 'txt'),

                  ),

                  ChoiceChip(

                    label: const Text('PDF'),

                    selected: selectedFormat == 'pdf',

                    onSelected: (_) => setDialogState(() => selectedFormat = 'pdf'),

                  ),

                  ChoiceChip(

                    label: const Text('DOCX'),

                    selected: selectedFormat == 'docx',

                    onSelected: (_) => setDialogState(() => selectedFormat = 'docx'),

                  ),

                  ChoiceChip(

                    label: const Text('EPUB'),

                    selected: selectedFormat == 'epub',

                    onSelected: (_) => setDialogState(() => selectedFormat = 'epub'),

                  ),

                ],

              ),

              const SizedBox(height: 16),

              // Direction selection

              const Text('Text Direction:', style: TextStyle(fontWeight: FontWeight.bold)),

              const SizedBox(height: 8),

              Wrap(

                spacing: 8,

                children: [

                  ChoiceChip(

                    avatar: const Icon(Icons.format_textdirection_l_to_r, size: 18),

                    label: const Text('LTR'),

                    selected: selectedDirection == 'ltr',

                    onSelected: (_) => setDialogState(() => selectedDirection = 'ltr'),

                  ),

                  ChoiceChip(

                    avatar: const Icon(Icons.format_textdirection_r_to_l, size: 18),

                    label: const Text('RTL'),

                    selected: selectedDirection == 'rtl',

                    onSelected: (_) => setDialogState(() => selectedDirection = 'rtl'),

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

            ElevatedButton(

              onPressed: () {

                Navigator.pop(ctx);

                _exportTranslation(

                  text: translatedText,

                  format: selectedFormat,

                  direction: selectedDirection,

                  fileName: job.documentName,

                );

              },

              child: const Text('Export'),

            ),

          ],

        ),

      ),

    );

  }



  /// Export translation to a file using ExportService.

  Future<void> _exportTranslation({

    required String text,

    required String format,

    required String direction,

    required String fileName,

  }) async {

    try {

      final job = currentJob;

      if (job == null) {

        if (mounted) {

          ScaffoldMessenger.of(context).showSnackBar(

            const SnackBar(content: Text('No translation available')),

          );

        }

        return;

      }



      switch (format) {

        case 'txt':

          await ExportService.exportToTxt(job: job, direction: direction);

          break;

        case 'pdf':

          await ExportService.exportToPdf(job: job, direction: direction);

          break;

        case 'docx':

          await ExportService.exportToDocx(job: job, direction: direction);

          break;

        case 'epub':

          await ExportService.exportToEpub(job: job, direction: direction);

          break;

        default:

          await ExportService.exportToTxt(job: job, direction: direction);

      }



      if (mounted) {

        ScaffoldMessenger.of(context).showSnackBar(

          SnackBar(content: Text('Exported $fileName.$format')),

        );

      }

    } catch (e) {

      if (mounted) {

        ScaffoldMessenger.of(context).showSnackBar(

          SnackBar(content: Text('Export failed: $e')),

        );

      }

    }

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



,

                    child: const Text('Clear', 

                        style: TextStyle(fontSize: 10, color: Colors.white54)),

                  ),

                ]),

              ),

              // Log lines

              Expanded(

                child: ListView.builder(

                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),

                  itemCount: lines.length,

                  itemBuilder: (ctx, i) {

                    final line = lines[i];

                    Color textColor = Colors.white70;

                    if (line.contains('ERROR') || line.contains('FAIL') || line.contains('!!!'))

                      textColor = Colors.redAccent;

                    else if (line.contains('SUCCESS') || line.contains('COMPLETED'))

                      textColor = Colors.greenAccent;

                    else if (line.contains('>>>') || line.contains('<<<') || line.contains('HTTP'))

                      textColor = Colors.cyanAccent;

                    return Text(line, style: TextStyle(

                        fontSize: 9, fontFamily: 'monospace', color: textColor),

                        maxLines: 2, overflow: TextOverflow.ellipsis);

                  },

                ),

              ),

            ],

          ),

        );

      },

    );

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

            onPressed: () => _showExportDialog(),

          ),

        ],
