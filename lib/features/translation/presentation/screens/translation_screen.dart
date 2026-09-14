import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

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
import '../../data/services/export_service.dart';
import '../../../subtitles/domain/services/subtitle_pipeline.dart';
import '../providers/translation_orchestrator_provider.dart';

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
    ref
        .read(settingsProvider.notifier)
        .updateLanguages(_sourceLanguage, _targetLanguage);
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
    final subtitleExtensions = ['srt']; // NEW: Subtitle support

    if (mangaExtensions.contains(ext)) {
      _importManga(filePath);
    } else if (imageExtensions.contains(ext)) {
      _extractTextFromImage(filePath);
    } else if (subtitleExtensions.contains(ext)) {
      _importSubtitle(filePath); // NEW: Route to subtitle pipeline
    } else {
      _importDocument(filePath);
    }
  }

  Future<void> _importManga(String filePath) async {
    setState(() => _loadingFile = true);
    try {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Routed CBZ to Manga Pipeline: $_loadedFileName'),
          ),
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
      // Use the stream-based import and collect first result
      final stream = pipeline.importDocumentStream(filePath);
      final result = await stream.first;

      if (result.isError) {
        if (mounted)
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Import failed: ${result.error!.message}')),
          );
        return;
      }
      _sourceTextController.text = result.content!.extractedText;
    } catch (e) {
      if (mounted)
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Import error: $e')));
    } finally {
      if (mounted) setState(() => _loadingFile = false);
    }
  }

  Future<void> _extractTextFromImage(String imagePath) async {
    setState(() => _loadingFile = true);
    await Future.delayed(const Duration(milliseconds: 500));
    if (mounted) setState(() => _loadingFile = false);
  }

  // NEW: Subtitle Import Handler
  Future<void> _importSubtitle(String filePath) async {
    setState(() => _loadingFile = true);
    try {
      if (_selectedProfile == null || _selectedProviderId == null) {
        throw Exception(
          'Please select a Translation Profile and AI Engine first.',
        );
      }

      final activeProviders = ref.read(activeProvidersProvider);
      final provider = activeProviders.firstWhere(
        (p) => p.id == _selectedProviderId,
      );
      final orchestrator = ref.read(translationOrchestratorProvider);

      final pipeline = SubtitlePipeline(orchestrator);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Processing Subtitle: $_loadedFileName...')),
        );
      }

      final newPath = await pipeline.processSrtFile(
        filePath: filePath,
        sourceLang: _sourceLanguage,
        targetLang: _targetLanguage,
        aiProvider: provider,
        profileId: _selectedProfile!.id,
      );

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Subtitle translated successfully! Saved to: $newPath',
            ),
            duration: const Duration(seconds: 5),
            action: SnackBarAction(label: 'OK', onPressed: () {}),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Subtitle translation failed: $e'),
            backgroundColor: Theme.of(context).colorScheme.error,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _loadingFile = false);
    }
  }

  void _translate() {
    final text = _sourceTextController.text.trim();
    if (text.isEmpty || _selectedProfile == null) return;

    final activeProviders = ref.read(activeProvidersProvider);
    final providerId = _selectedProviderId ?? activeProviders.firstOrNull?.id;
    if (providerId == null) return;

    // Parse profile name to enum
    final profileName = _selectedProfile!.profileId;
    final profile = TranslationProfile.values.firstWhere(
      (p) => p.name == profileName,
      orElse: () => TranslationProfile.balanced,
    );

    ref
        .read(translationJobProvider.notifier)
        .start(
          text: text,
          sourceLanguage: _sourceLanguage,
          targetLanguage: _targetLanguage,
          profile: profile,
          providerId: providerId,
          documentName: _loadedFileName ?? 'Text Input',
        );
  }

  @override
  Widget build(BuildContext context) {
    _initFromSettings();
    final colorScheme = Theme.of(context).colorScheme;
    final activeProviders = ref.watch(activeProvidersProvider);
    final templates = ref.watch(promptTemplatesProvider);

    if (_selectedProfile == null && templates.isNotEmpty) {
      _selectedProfile = templates.first;
    }

    final job = ref.watch(translationJobProvider);
    final isTranslating = job?.status == TranslationStatus.inProgress;
    final isFailed = job?.status == TranslationStatus.failed;

    WidgetsBinding.instance.addPostFrameCallback((_) => _handleIncomingFile());

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Holkimanyus Translator',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        actions: [
          IconButton(icon: const Icon(Icons.history), onPressed: () {}),
          PopupMenuButton(
            itemBuilder: (ctx) => [
              const PopupMenuItem(
                value: 'profiles',
                child: Text('Edit Profiles'),
              ),
              const PopupMenuItem(
                value: 'glossaries',
                child: Text('Manage Glossaries'),
              ),
            ],
            onSelected: (v) {
              if (v == 'profiles') context.push('/prompts');
              if (v == 'glossaries') context.push('/glossaries');
            },
          ),
        ],
      ),
      body: Column(
        children: [
          // 1. Language & Router Header
          Padding(
            padding: const EdgeInsets.all(16.0),
            child: Row(
              children: [
                Expanded(
                  child: _buildLanguageSelector(
                    Languages.findByCode(_sourceLanguage)?.name ?? 'Auto',
                    true,
                  ),
                ),
                IconButton.filledTonal(
                  icon: const Icon(Icons.swap_horiz),
                  onPressed: () {
                    setState(() {
                      final t = _sourceLanguage;
                      _sourceLanguage = _targetLanguage;
                      _targetLanguage = t;
                    });
                    _persistLanguages();
                  },
                ),
                Expanded(
                  child: _buildLanguageSelector(
                    Languages.findByCode(_targetLanguage)?.name ?? 'Select',
                    false,
                  ),
                ),
              ],
            ),
          ),

          // 2. Profile & Provider Selection
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16.0),
            child: Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<PromptTemplate>(
                    decoration: const InputDecoration(
                      labelText: 'Translation Profile',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                    value: _selectedProfile,
                    items: templates
                        .map(
                          (t) =>
                              DropdownMenuItem(value: t, child: Text(t.name)),
                        )
                        .toList(),
                    onChanged: (v) => setState(() => _selectedProfile = v),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: DropdownButtonFormField<String>(
                    decoration: const InputDecoration(
                      labelText: 'AI Engine',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                    value:
                        _selectedProviderId ?? activeProviders.firstOrNull?.id,
                    items: activeProviders
                        .map(
                          (p) => DropdownMenuItem(
                            value: p.id,
                            child: Text(p.name),
                          ),
                        )
                        .toList(),
                    onChanged: (v) => setState(() => _selectedProviderId = v),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // 3. Text Input Area
          Expanded(
            flex: 3,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: TextField(
                controller: _sourceTextController,
                maxLines: null,
                expands: true,
                textAlignVertical: TextAlignVertical.top,
                decoration: InputDecoration(
                  hintText:
                      'Enter text, drop a file, or open a Document/Manga...',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  filled: true,
                  fillColor: colorScheme.surfaceContainerLowest,
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),

          // 4. Live Queue Terminal (Enterprise Progress Monitor)
          if (isTranslating)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16.0),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.black87,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.greenAccent.withAlpha(100)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'ORCHESTRATOR QUEUE',
                          style: TextStyle(
                            color: Colors.greenAccent,
                            fontFamily: 'monospace',
                            fontWeight: FontWeight.bold,
                            fontSize: 12,
                          ),
                        ),
                        Text(
                          'Status: ${isTranslating ? "RUNNING" : "IDLE"}',
                          style: const TextStyle(
                            color: Colors.white70,
                            fontFamily: 'monospace',
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Text(
                      '[████████░░░░░░░░░░] ${((job?.progress ?? 0) * 100).toInt()}%',
                      style: const TextStyle(
                        color: Colors.greenAccent,
                        fontFamily: 'monospace',
                        fontSize: 16,
                        letterSpacing: 2,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '> Translating chunk ${job?.chunks.where((c) => c.isComplete).length ?? 0} of ${job?.chunks.length ?? 0}..',
                      style: const TextStyle(
                        color: Colors.white54,
                        fontFamily: 'monospace',
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
            ),

          // 5. Action Controls
          Padding(
            padding: const EdgeInsets.all(16.0),
            child: Row(
              children: [
                Expanded(
                  child: isTranslating
                      ? FilledButton.icon(
                          onPressed: () => ref
                              .read(translationJobProvider.notifier)
                              .cancel(),
                          icon: const Icon(Icons.stop),
                          label: const Text('Abort Process'),
                          style: FilledButton.styleFrom(
                            backgroundColor: colorScheme.error,
                          ),
                        )
                      : FilledButton.icon(
                          onPressed: _translate,
                          icon: const Icon(Icons.auto_awesome),
                          label: const Text('Start Pipeline'),
                          style: FilledButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 16),
                          ),
                        ),
                ),
                const SizedBox(width: 12),
                OutlinedButton.icon(
                  onPressed: () {},
                  icon: const Icon(Icons.save_alt),
                  label: const Text('Export'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLanguageSelector(String label, bool isSource) {
    return InkWell(
      onTap: () {},
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(8),
        ),
        alignment: Alignment.center,
        child: Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
      ),
    );
  }
}
