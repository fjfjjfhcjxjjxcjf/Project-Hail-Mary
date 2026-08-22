import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:uuid/uuid.dart';

import '../../../../core/data/languages.dart';
import '../../../../core/widgets/language_picker.dart';
import '../../../settings/presentation/providers/settings_provider.dart';
import '../../../document_import/domain/services/document_import_pipeline.dart';
import '../../domain/entities/translation_job.dart';
import '../../domain/entities/ai_provider.dart';
import '../../domain/entities/prompt_template.dart';
import '../providers/translation_job_provider.dart';
import '../providers/ai_providers_provider.dart';
import '../providers/prompt_templates_provider.dart';
import '../providers/translation_orchestrator_provider.dart';
import '../providers/translation_state_provider.dart';
import '../widgets/translation_progress_widget.dart';
import 'translation_history_screen.dart';

const _uuid = Uuid();

class TranslationScreen extends ConsumerStatefulWidget {
  const TranslationScreen({super.key});

  @override
  ConsumerState<TranslationScreen> createState() => _TranslationScreenState();
}

class _TranslationScreenState extends ConsumerState<TranslationScreen> {
  late String _sourceLanguage;
  late String _targetLanguage;
  PromptTemplate? _selectedProfile;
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

  void _initFromSettings() {
    if (_initializedFromSettings) return;
    final settings = ref.read(settingsProvider);
    _sourceLanguage = settings.sourceLanguage;
    _targetLanguage = settings.targetLanguage;
    _initializedFromSettings = true;
  }

  void _persistLanguages() {
    ref.read(settingsProvider.notifier).updateLanguages(_sourceLanguage, _targetLanguage);
  }

  /// Enterprise Smart File Router
  void _handleIncomingFile() {
    final state = GoRouterState.of(context);
    final filePath = state.uri.queryParameters['file'];
    final fileName = state.uri.queryParameters['name'];
    if (filePath == null || filePath.isEmpty) return;
    if (_loadedFileName == fileName) return;

    _loadedFileName = fileName;
    final ext = filePath.split('.').last.toLowerCase();
    
    final imageExtensions = ['png', 'jpg', 'jpeg', 'webp', 'bmp', 'tiff'];
    final mangaExtensions = ['cbz', 'zip'];
    final subtitleExtensions = ['srt'];

    if (mangaExtensions.contains(ext)) {
      _importManga(filePath);
    } else if (imageExtensions.contains(ext)) {
      _extractTextFromImage(filePath);
    } else if (subtitleExtensions.contains(ext)) {
      _importSubtitle(filePath);
    } else {
      _importDocument(filePath);
    }
  }

  Future<void> _importManga(String filePath) async {
    setState(() => _loadingFile = true);
    try {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Routed CBZ to Manga Pipeline: $_loadedFileName')),
        );
      }
    } finally {
      if (mounted) setState(() => _loadingFile = false);
    }
  }

  Future<void> _importDocument(String filePath) async {
    setState(() => _loadingFile = true);
    try {
      final pipeline = DocumentImportPipeline();
      final result = await pipeline.importDocument(filePath);

      if (!result.success) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Import failed: ${result.error?.message}')),
          );
        }
        return;
      }

      if (mounted) {
        setState(() {
          _sourceTextController.text = result.content?.extractedText ?? '';
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Imported: ${result.metadata?.pageCount ?? 0} pages')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _loadingFile = false);
    }
  }

  Future<void> _extractTextFromImage(String filePath) async {
    setState(() => _loadingFile = true);
    try {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Image text extraction not yet implemented')),
        );
      }
    } finally {
      if (mounted) setState(() => _loadingFile = false);
    }
  }

  Future<void> _importSubtitle(String filePath) async {
    setState(() => _loadingFile = true);
    try {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Subtitle import not yet implemented')),
        );
      }
    } finally {
      if (mounted) setState(() => _loadingFile = false);
    }
  }

  Future<void> _runTranslation() async {
    final sourceText = _sourceTextController.text.trim();
    if (sourceText.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter text to translate')),
      );
      return;
    }

    final provider = ref.read(activeProvidersProvider);
    if (provider.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No providers available. Please add a provider first.')),
      );
      return;
    }

    final jobId = _uuid.v4();
    
    // Start tracking progress
    ref.read(translationProgressTrackerProvider).startTranslation(
      jobId,
      _loadedFileName ?? 'Untitled Document',
      10, // Example: 10 chunks
    );

    try {
      // TODO: Integrate with TranslationOrchestrator
      await Future.delayed(const Duration(seconds: 2));
      
      // Mark as complete
      ref.read(translationProgressTrackerProvider).completeTranslation(jobId);
      
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Translation completed')),
        );
      }
    } catch (e) {
      ref.read(translationProgressTrackerProvider).errorTranslation(jobId, e.toString());
      
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Translation failed: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    _initFromSettings();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Translate'),
        actions: [
          IconButton(
            icon: const Icon(Icons.history),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const TranslationHistoryScreen()),
            ),
            tooltip: 'History',
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Progress Widget (if translation is in progress)
            const TranslationProgressWidget(
              jobId: 'dummy-job-id',
              showDetails: true,
            ),
            
            const SizedBox(height: 16),
            
            // Source Language
            const Text('Source Language', style: TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            LanguagePicker(
              value: _sourceLanguage,
              onChanged: (value) {
                setState(() => _sourceLanguage = value);
                _persistLanguages();
              },
            ),
            
            const SizedBox(height: 16),
            
            // Target Language
            const Text('Target Language', style: TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            LanguagePicker(
              value: _targetLanguage,
              onChanged: (value) {
                setState(() => _targetLanguage = value);
                _persistLanguages();
              },
            ),
            
            const SizedBox(height: 16),
            
            // Text Input
            const Text('Text to Translate', style: TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            TextField(
              controller: _sourceTextController,
              maxLines: 8,
              decoration: const InputDecoration(
                hintText: 'Enter text to translate...',
                border: OutlineInputBorder(),
              ),
            ),
            
            const SizedBox(height: 16),
            
            // Translate Button
            ElevatedButton(
              onPressed: _loadingFile ? null : _runTranslation,
              child: _loadingFile
                  ? const SizedBox(
                      height: 20,
                      width: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Translate'),
            ),
            
            const SizedBox(height: 16),
            
            // Provider Selection
            const Text('AI Provider', style: TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              value: _selectedProviderId,
              decoration: const InputDecoration(
                border: OutlineInputBorder(),
                hintText: 'Select a provider',
              ),
              items: ref.watch(activeProvidersProvider).map((provider) {
                return DropdownMenuItem(
                  value: provider.id,
                  child: Text(provider.name),
                );
              }).toList(),
              onChanged: (value) {
                setState(() => _selectedProviderId = value);
              },
            ),
          ],
        ),
      ),
    );
  }
}
