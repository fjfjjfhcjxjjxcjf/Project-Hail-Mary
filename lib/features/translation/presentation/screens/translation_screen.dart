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

const _uuid = Uuid();

class TranslationScreen extends ConsumerStatefulWidget {
  const TranslationScreen({super.key});

  @override
  ConsumerState<TranslationScreen> createState() => _TranslationScreenState();
}

class _TranslationScreenState extends ConsumerState<TranslationScreen> {
  final _sourceTextController = TextEditingController();
  final _targetTextController = TextEditingController();
  String _sourceLanguage = 'en';
  String _targetLanguage = 'es';
  bool _isTranslating = false;
  bool _loadingFile = false;
  String? _loadedFileName;

  @override
  void initState() {
    super.initState();
    _initFromSettings();
  }

  @override
  void dispose() {
    _sourceTextController.dispose();
    _targetTextController.dispose();
    super.dispose();
  }

  void _initFromSettings() {
    final settings = ref.read(settingsProvider);
    setState(() {
      _sourceLanguage = settings.defaultSourceLanguage;
      _targetLanguage = settings.defaultTargetLanguage;
    });
  }

  Future<void> _translate() async {
    if (_sourceTextController.text.isEmpty) return;

    final providers = ref.read(aiProvidersProvider);
    final activeProviders = providers.where((p) => p.isActive).toList();

    if (activeProviders.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No providers available. Please add a provider first.')),
      );
      return;
    }

    setState(() => _isTranslating = true);

    try {
      // TODO: Integrate with TranslationOrchestrator
      await Future.delayed(const Duration(seconds: 1));
      
      if (mounted) {
        setState(() {
          _targetTextController.text = 'Translated text would appear here';
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Translation completed')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e')),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isTranslating = false);
      }
    }
  }

  Future<void> _importDocument(String filePath) async {
    setState(() => _loadingFile = true);
    try {
      final pipeline = DocumentImportPipeline();
      final result = await pipeline.parseDocument(filePath);

      if (result.success && result.content != null) {
        if (mounted) {
          setState(() {
            _sourceTextController.text = result.content!.extractedText;
            _loadedFileName = filePath.split('/').last;
          });
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Imported: ${result.metadata?.pageCount ?? 0} pages')),
          );
        }
      } else {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Import failed: ${result.error?.message ?? "Unknown error"}')),
          );
        }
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

  Future<void> _pickAndImportFile() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.any,
      );

      if (result == null || result.files.isEmpty) return;

      final filePath = result.files.single.path;
      if (filePath == null) return;

      await _importDocument(filePath);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e')),
        );
      }
    }
  }

  Future<void> _pickImages() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.image,
        allowMultiple: true,
      );

      if (result == null || result.files.isEmpty) return;

      for (final file in result.files) {
        if (file.path != null) {
          await _extractTextFromImage(file.path!);
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e')),
        );
      }
    }
  }

  Future<void> _persistLanguages() async {
    final settings = ref.read(settingsProvider.notifier);
    await settings.updateSettings(
      defaultSourceLanguage: _sourceLanguage,
      defaultTargetLanguage: _targetLanguage,
    );
  }

  @override
  Widget build(BuildContext context) {
    _initFromSettings();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Translate'),
        actions: [
          IconButton(
            icon: const Icon(Icons.file_download),
            onPressed: _isTranslating ? null : _pickAndImportFile,
            tooltip: 'Import Document',
          ),
          IconButton(
            icon: const Icon(Icons.image),
            onPressed: _isTranslating ? null : _pickImages,
            tooltip: 'Import Images',
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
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
            const Text('Source Text', style: TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            TextField(
              controller: _sourceTextController,
              maxLines: 5,
              decoration: const InputDecoration(
                hintText: 'Enter text to translate...',
                border: OutlineInputBorder(),
              ),
            ),
            
            const SizedBox(height: 16),
            
            // Translate Button
            ElevatedButton(
              onPressed: _isTranslating ? null : _translate,
              child: _isTranslating
                  ? const SizedBox(
                      height: 20,
                      width: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Translate'),
            ),
            
            const SizedBox(height: 16),
            
            // Output
            const Text('Translation', style: TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            TextField(
              controller: _targetTextController,
              maxLines: 5,
              readOnly: true,
              decoration: const InputDecoration(
                hintText: 'Translation will appear here...',
                border: OutlineInputBorder(),
              ),
            ),
            
            const SizedBox(height: 16),
            
            // Action Buttons
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: _targetTextController.text));
                      if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Copied to clipboard')),
                        );
                      }
                    },
                    child: const Text('Copy'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton(
                    onPressed: () {
                      // TODO: Share functionality
                      if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Share not implemented')),
                        );
                      }
                    },
                    child: const Text('Share'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
