import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:path_provider/path_provider.dart';
import 'package:file_picker/file_picker.dart';

import '../../../../core/data/languages.dart';
import '../../../../core/widgets/language_picker.dart';
import '../../../settings/presentation/providers/settings_provider.dart';
import '../../../document_import/domain/services/document_import_pipeline.dart';
import '../../../document_import/domain/entities/document_element.dart';
import '../../../document_import/domain/services/layout_exporter.dart';
import '../../domain/entities/translation_job.dart';
import '../../domain/entities/ai_provider.dart';
import '../../domain/entities/prompt_template.dart';
import '../providers/translation_job_provider.dart';
import '../providers/ai_providers_provider.dart';
import '../providers/prompt_templates_provider.dart';
import '../providers/translation_orchestrator_provider.dart';
import '../../../subtitles/domain/services/subtitle_pipeline.dart';
import 'export_format_dialog.dart';

/// Lightweight export action button for the sticky completion bar
class _ExportQuickAction extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  const _ExportQuickAction({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return OutlinedButton.icon(
      onPressed: onTap,
      icon: Icon(icon, size: 18),
      label: Text(label),
      style: OutlinedButton.styleFrom(
        foregroundColor: color,
        side: BorderSide(color: color.withOpacity(0.5)),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      ),
    );
  }
}

class TranslationScreen extends ConsumerStatefulWidget {
  const TranslationScreen({super.key});

  @override
  ConsumerState<TranslationScreen> createState() => _TranslationScreenState();
}

class _TranslationScreenState extends ConsumerState<TranslationScreen>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;
  late String _sourceLanguage;
  late String _targetLanguage;
  PromptTemplate? _selectedProfile;
  String? _selectedProviderId;
  bool _initializedFromSettings = false;
  bool _loadingFile = false;
  String? _loadedFileName;
  int _loadedPageCount = 0;
  String? _loadedFileType;

  final _sourceTextController = TextEditingController();
  final _customPromptController = TextEditingController();

  @override
  void dispose() {
    _sourceTextController.dispose();
    _customPromptController.dispose();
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
    setState(() {
      _loadingFile = true;
      _loadedFileType = filePath.split('.').last.toLowerCase();
    });
    try {
      final pipeline = DocumentImportPipeline();
      final stream = pipeline.importDocumentStream(filePath);
      final result = await stream.first;

      if (result.isError) {
        if (mounted)
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Import failed: ${result.error!.message}')),
          );
        return;
      }
      // DocumentContent.totalPages counts the pages array
      final pageCount = result.content!.totalPages;
      if (mounted) {
        setState(() {
          _loadedPageCount = pageCount;
          _sourceTextController.text = result.content!.extractedText;
        });
      }
    } catch (e) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Import error: $e')));
    } finally {
      if (mounted) setState(() => _loadingFile = false);
    }
  }

  Future<void> _extractTextFromImage(String imagePath) async {
    setState(() => _loadingFile = true);
    await Future.delayed(const Duration(milliseconds: 500));
    if (mounted) setState(() => _loadingFile = false);
  }

  /// Subtitle Import Handler
  Future<void> _importSubtitle(String filePath) async {
    setState(() => _loadingFile = true);
    try {
      if (_selectedProfile == null || _selectedProviderId == null) {
        throw Exception('Please select a Translation Profile and AI Engine first.');
      }
      final activeProviders = ref.read(activeProvidersProvider);
      final provider = activeProviders.firstWhere((p) => p.id == _selectedProviderId);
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
            content: Text('Subtitle translated successfully! Saved to: $newPath'),
            duration: const Duration(seconds: 5),
            action: SnackBarAction(label: 'OK', onPressed: () {}),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Subtitle translation failed: $e'), backgroundColor: Theme.of(context).colorScheme.error),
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
    final profileName = _selectedProfile!.profileId;
    final profile = TranslationProfile.values.firstWhere(
      (p) => p.name == profileName,
      orElse: () => TranslationProfile.balanced,
    );
    // Combine profile prompt with global system prompt from settings
    final settings = ref.read(settingsProvider);
    final String customPrompt = settings.globalSystemPrompt.isNotEmpty
        ? settings.globalSystemPrompt
        : _customPromptController.text.trim();
    ref.read(translationJobProvider.notifier).start(
      text: text,
      sourceLanguage: _sourceLanguage,
      targetLanguage: _targetLanguage,
      profile: profile,
      customPrompt: customPrompt,
      providerId: providerId,
      documentName: _loadedFileName ?? 'Text Input',
    );
  }

  Future<void> _showExportDialog() async {
    final job = ref.read(translationJobProvider);
    if (job == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('No translation job to export')));
      return;
    }

    final text = _sourceTextController.text.trim();
    if (text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('No translated content to export')));
      return;
    }

    // Build chunks map from job
    final chunks = <String, String>{};
    for (var i = 0; i < job.chunks.length; i++) {
      chunks['chunk_$i'] = job.chunks[i].translatedText;
    }

    await showExportFormatDialog(
      context: context,
      documentName: _loadedFileName ?? job.documentName,
      sourceLanguage: job.sourceLanguage,
      targetLanguage: job.targetLanguage,
      chunks: chunks,
      onClose: () {},
    );
  }

  /// Quick export helper for the sticky action bar
  Future<void> _exportAs(ExportFormat format) async {
    await showExportFormatDialog(
      context: context,
      documentName: _loadedFileName ?? 'Translation',
      sourceLanguage: _sourceLanguage,
      targetLanguage: _targetLanguage,
      chunks: _buildChunksMap(),
      onClose: () {},
    );
  }

  Map<String, String> _buildChunksMap() {
    final job = ref.read(translationJobProvider);
    final chunks = <String, String>{};
    if (job != null) {
      for (var i = 0; i < job.chunks.length; i++) {
        chunks['chunk_$i'] = job.chunks[i].translatedText;
      }
    }
    return chunks;
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    _initFromSettings();
    final colorScheme = Theme.of(context).colorScheme;
    final activeProviders = ref.watch(activeProvidersProvider);
    final templates = ref.watch(promptTemplatesProvider);

    if (_selectedProfile == null && templates.isNotEmpty) {
      _selectedProfile = templates.first;
    }

    final job = ref.watch(translationJobProvider);
    final isTranslating = job?.status == TranslationStatus.inProgress;

    WidgetsBinding.instance.addPostFrameCallback((_) => _handleIncomingFile());

    return Scaffold(
      appBar: AppBar(
        title: const Text('Holkimanyus Translator', style: TextStyle(fontWeight: FontWeight.bold)),
        actions: [
          IconButton(icon: const Icon(Icons.history), onPressed: () {}),
          PopupMenuButton(
            itemBuilder: (ctx) => [
              const PopupMenuItem(value: 'profiles', child: Text('Edit Profiles')),
              const PopupMenuItem(value: 'glossaries', child: Text('Manage Glossaries')),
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
                    () => _pickLanguage(true),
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
                    () => _pickLanguage(false),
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
                    decoration: const InputDecoration(labelText: 'Translation Profile', border: OutlineInputBorder(), isDense: true),
                    value: _selectedProfile,
                    items: templates.map((t) => DropdownMenuItem(value: t, child: Text(t.name))).toList(),
                    onChanged: (v) => setState(() => _selectedProfile = v),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: DropdownButtonFormField<String>(
                    decoration: const InputDecoration(labelText: 'AI Engine', border: OutlineInputBorder(), isDense: true),
                    value: _selectedProviderId ?? activeProviders.firstOrNull?.id,
                    items: activeProviders.map((p) => DropdownMenuItem(value: p.id, child: Text(p.name))).toList(),
                    onChanged: (v) => setState(() => _selectedProviderId = v),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // 2.5. Custom Prompt Box (expandable)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16.0),
            child: ExpansionTile(
              title: const Text(
                'Custom Instructions / Prompt (راهنمایی‌های سفارشی)',
                style: TextStyle(fontSize: 14),
              ),
              children: [
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: TextField(
                    controller: _customPromptController,
                    maxLines: 4,
                    decoration: InputDecoration(
                      hintText: 'Enter custom instructions for the AI model...'
                          '\n(e.g. "Preserve chapter titles in Persian script")',
                      border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12)),
                      hintMaxLines: 3,
                    ),
                    onChanged: (_) {},
                  ),
                ),
              ],
            ),
          ),

          // 3. File status + Text Input Area
          Expanded(
            flex: 3,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Column(
                children: [
                  // File status indicator
                  if (_loadedFileName != null || _loadingFile)
                    Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        color: colorScheme.primaryContainer,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(_loadingFile ? Icons.sync : Icons.insert_drive_file, size: 16, color: colorScheme.onPrimaryContainer),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              _loadingFile
                                  ? 'Loading $_loadedFileName...'
                                  : '$_loadedFileName${_loadedFileType != null ? ' ($_loadedFileType)' : ''}${_loadedPageCount > 0 ? '  ·  $_loadedPageCount pages' : ''}',
                              style: TextStyle(color: colorScheme.onPrimaryContainer, fontSize: 12),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (!_loadingFile) ...[
                            const SizedBox(width: 8),
                            IconButton(
                              icon: const Icon(Icons.close, size: 14),
                              onPressed: () {
                                setState(() {
                                  _loadedFileName = null;
                                  _loadedPageCount = 0;
                                  _loadedFileType = null;
                                  _sourceTextController.clear();
                                });
                              },
                            ),
                          ],
                        ],
                      ),
                    ),
                  // Import button when no file loaded
                  if (_loadedFileName == null && !_loadingFile)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: OutlinedButton.icon(
                        onPressed: _pickDocument,
                        icon: const Icon(Icons.upload_file, size: 16),
                        label: const Text('Choose File'),
                        style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8)),
                      ),
                    ),
                  // Text field
                  Expanded(
                    child: TextField(
                      controller: _sourceTextController,
                      maxLines: null,
                      expands: true,
                      textAlignVertical: TextAlignVertical.top,
                      decoration: InputDecoration(
                        hintText: 'Enter text, drop a file, or open a Document/Manga...',
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                        filled: true,
                        fillColor: colorScheme.surfaceContainerLowest,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),

          // 4. Live Queue Terminal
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
                        const Text('ORCHESTRATOR QUEUE', style: TextStyle(color: Colors.greenAccent, fontFamily: 'monospace', fontWeight: FontWeight.bold, fontSize: 12)),
                        Text('Status: ${isTranslating ? "RUNNING" : "IDLE"}', style: const TextStyle(color: Colors.white70, fontFamily: 'monospace', fontSize: 12)),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Text('[████████░░░░░░░░░░] ${((job?.progress ?? 0) * 100).toInt()}%', style: const TextStyle(color: Colors.greenAccent, fontFamily: 'monospace', fontSize: 16, letterSpacing: 2)),
                    const SizedBox(height: 8),
                    Text('> Translating chunk ${job?.chunks.where((c) => c.isComplete).length ?? 0} of ${job?.chunks.length ?? 0}..', style: const TextStyle(color: Colors.white54, fontFamily: 'monospace', fontSize: 12)),
                  ],
                ),
              ),
            ),

          // 5. Action Controls (shown during translation)
          if (isTranslating)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
              child: Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: () => ref.read(translationJobProvider.notifier).cancel(),
                      icon: const Icon(Icons.stop),
                      label: const Text('Abort Process'),
                      style: FilledButton.styleFrom(backgroundColor: colorScheme.error),
                    ),
                  ),
                ],
              ),
            ),

          // 6. Sticky Export Action Bar (only when job completed)
          if (job?.status == TranslationStatus.completed)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                color: colorScheme.primaryContainer,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: colorScheme.primary.withOpacity(0.3)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.check_circle, color: colorScheme.primary, size: 20),
                      const SizedBox(width: 8),
                      Text(
                        'Translation Complete',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: colorScheme.onPrimaryContainer,
                        ),
                      ),
                      const Spacer(),
                      Text(
                        '${job!.chunks.where((c) => c.isComplete).length} blocks',
                        style: TextStyle(
                          fontSize: 12,
                          color: colorScheme.onPrimaryContainer.withOpacity(0.7),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      _ExportQuickAction(
                        icon: Icons.picture_as_pdf,
                        label: 'PDF',
                        color: colorScheme.primary,
                        onTap: () => _exportAs(ExportFormat.pdf),
                      ),
                      _ExportQuickAction(
                        icon: Icons.menu_book,
                        label: 'EPUB',
                        color: colorScheme.secondary,
                        onTap: () => _exportAs(ExportFormat.epub),
                      ),
                      _ExportQuickAction(
                        icon: Icons.text_fields,
                        label: 'TXT',
                        color: colorScheme.tertiary,
                        onTap: () => _exportAs(ExportFormat.txt),
                      ),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _showExportDialog,
                          icon: const Icon(Icons.more_horiz, size: 18),
                          label: const Text('More Options'),
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 12),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildLanguageSelector(String label, bool isSource, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: Theme.of(context).colorScheme.outline),
        ),
        alignment: Alignment.center,
        child: Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
      ),
    );
  }

  Future<void> _pickLanguage(bool isSource) async {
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
      _persistLanguages();
    }
  }

  Future<void> _pickDocument() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['pdf', 'epub', 'docx'],
    );
    if (result == null || result.files.isEmpty) return;
    final file = result.files.first;
    if (file.path == null) return;
    _importDocument(file.path!);
  }
}
