import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:file_picker/file_picker.dart';
import 'package:share_plus/share_plus.dart';
import 'package:path_provider/path_provider.dart';

import '../../../../core/services/export_storage_helper.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/data/languages.dart';
import '../../../../core/widgets/language_picker.dart';
import '../../../../core/widgets/library_widgets.dart';
import '../../../translation/domain/entities/translation_job.dart';
import '../../../translation/domain/entities/ai_provider.dart';
import '../../../translation/data/sources/translation_data_source.dart';
import '../../../translation/presentation/providers/ai_providers_provider.dart';
import '../../../settings/presentation/providers/settings_provider.dart';
import '../../../document_import/domain/entities/document_content.dart';
import '../../../document_import/domain/entities/document_element.dart';
import '../../../document_import/domain/entities/layout_parser.dart';
import '../../../document_import/data/parsers/pdf_layout_parser.dart';
import '../../../document_import/data/parsers/docx_layout_parser.dart';
import '../../../document_import/data/parsers/epub_layout_parser.dart';
import '../../../document_import/data/parsers/cbz_importer.dart';
import '../../../document_import/data/parsers/txt_parser.dart';
import '../../../document_import/domain/services/layout_exporter.dart';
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
    extends ConsumerState<DocumentTranslationScreen>
    with SingleTickerProviderStateMixin, AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  late TabController _tabController;
  late String _sourceLanguage;
  late String _targetLanguage;
  TranslationProfile _selectedProfile = TranslationProfile.novel;
  String? _selectedProviderId;
  bool _initializedFromSettings = false;
  final _customPromptController = TextEditingController();
  bool _showCustomPrompt = false;

  // Layout state
  String? _importedFileName;
  DocumentLayout? _originalLayout;
  DocumentLayout? _translatedLayout;
  bool _importing = false;
  bool _translating = false;
  bool _isCancelled = false;
  bool _exporting = false;
  int _translationErrors = 0;
  int _aiTranslatedBlocks = 0;
  int _fallbackBlocks = 0;
  String _aiModelUsed = '';
  double _progress = 0;
  String? _statusMessage;
  int _completedBatches = 0;
  int _totalBatches = 0;
  int _completedBlocks = 0;
  int _totalBlocks = 0;

  // Live diagnostics, scrollable debug console, CancelToken registry & elapsed timer
  Timer? _elapsedTimer;
  int _elapsedSeconds = 0;
  String _diagnosticBanner = '';
  bool _diagnosticIsError = false;
  final List<String> _debugLogs = [];
  final ScrollController _debugScrollController = ScrollController();
  final Set<CancelToken> _activeCancelTokens = {};

  void _cancelAllRequests([String reason = 'Cancelled by user']) {
    for (final token in List<CancelToken>.from(_activeCancelTokens)) {
      if (!token.isCancelled) {
        token.cancel(reason);
      }
    }
    _activeCancelTokens.clear();
  }

  void _appendDebugLog(String message, {bool? isError}) {
    final stamp = '[${_formatElapsed(_elapsedSeconds)}]';
    final cleanMsg = message.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (cleanMsg.isEmpty) return;
    final line = '$stamp $cleanMsg';
    final inferredError = isError ??
        (cleanMsg.contains('HTTP 4') ||
            cleanMsg.contains('HTTP 5') ||
            cleanMsg.contains('Timeout') ||
            cleanMsg.contains('Error') ||
            cleanMsg.contains('failed') ||
            cleanMsg.contains('خطا') ||
            cleanMsg.contains('⚠️'));
    _debugLogs.add(line);
    if (_debugLogs.length > 80) {
      _debugLogs.removeRange(0, _debugLogs.length - 80);
    }
    _diagnosticBanner = cleanMsg;
    _diagnosticIsError = inferredError;
    if (mounted) {
      setState(() {});
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_debugScrollController.hasClients) {
          _debugScrollController.jumpTo(
            _debugScrollController.position.maxScrollExtent,
          );
        }
      });
    }
  }

  // Page range selector for large documents (Fix 4)
  final _startPageController = TextEditingController(text: '1');
  final _endPageController = TextEditingController(text: '1');
  int _rangeStartPage = 1;
  int _rangeEndPage = 1;

  String _formatElapsed(int totalSeconds) {
    final mins = (totalSeconds ~/ 60).toString().padLeft(2, '0');
    final secs = (totalSeconds % 60).toString().padLeft(2, '0');
    return '$mins:$secs';
  }

  void _initFromSettings() {
    if (_initializedFromSettings) return;
    _initializedFromSettings = true;
    final settings = ref.read(settingsProvider);
    _sourceLanguage = settings.sourceLanguage;
    _targetLanguage = settings.targetLanguage;
    if (_customPromptController.text.isEmpty && settings.globalSystemPrompt.isNotEmpty) {
      _customPromptController.text = settings.globalSystemPrompt;
    }
  }

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _cancelAllRequests('Screen disposed');
    _elapsedTimer?.cancel();
    _debugScrollController.dispose();
    _tabController.dispose();
    _customPromptController.dispose();
    _startPageController.dispose();
    _endPageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    _initFromSettings();
    final hasDocument = _originalLayout != null;
    final hasTranslation = _translatedLayout != null;

    return Scaffold(
      backgroundColor: AppTheme.wood,
      appBar: AppBar(
        backgroundColor: AppTheme.primary,
        foregroundColor: AppTheme.textPrimary,
        title: Text(
          'Document Translation',
          style: AppTheme.titleStyle(size: 18, color: AppTheme.textPrimary),
        ),
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: AppTheme.brass,
          labelColor: AppTheme.brass,
          unselectedLabelColor: AppTheme.textSecondary,
          tabs: const [
            Tab(text: 'Translate'),
            Tab(text: 'Result'),
          ],
        ),
        actions: [
          if (hasTranslation)
            IconButton(
              icon: Icon(
                _exporting ? Icons.hourglass_empty : Icons.save_alt,
                color: AppTheme.brass,
              ),
              tooltip: 'Export',
              onPressed: _exporting ? null : _showExportDialog,
            ),
          if (hasDocument)
            IconButton(
              icon: Icon(Icons.refresh, color: AppTheme.brass),
              tooltip: 'Start Over',
              onPressed: () {
                _cancelAllRequests('User started over');
                _elapsedTimer?.cancel();
                setState(() {
                  _originalLayout = null;
                  _translatedLayout = null;
                  _importedFileName = null;
                  _statusMessage = null;
                  _translationErrors = 0;
                  _aiTranslatedBlocks = 0;
                  _fallbackBlocks = 0;
                  _aiModelUsed = '';
                  _isCancelled = false;
                  _completedBatches = 0;
                  _totalBatches = 0;
                  _completedBlocks = 0;
                  _totalBlocks = 0;
                  _progress = 0;
                  _elapsedSeconds = 0;
                  _diagnosticBanner = '';
                  _diagnosticIsError = false;
                  _debugLogs.clear();
                  _rangeStartPage = 1;
                  _rangeEndPage = 1;
                  _startPageController.text = '1';
                  _endPageController.text = '1';
                });
              },
            ),
        ],
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _buildTranslateTab(),
          _buildResultTab(hasTranslation),
        ],
      ),
    );
  }

  Widget _buildTranslateTab() {
    final providers = ref.watch(activeProvidersProvider);
    final activeProvider = _selectedProviderId != null
        ? providers.firstWhere(
            (p) => p.id == _selectedProviderId,
            orElse: () => _resolveDefaultProvider(providers),
          )
        : _resolveDefaultProvider(providers);

    if (providers.isNotEmpty &&
        (_selectedProviderId == null ||
            !providers.any((p) => p.id == _selectedProviderId))) {
      _selectedProviderId = activeProvider.id;
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Active Engine Chip/Banner
          _buildActiveEngineBanner(activeProvider),

          // Language bar
          _LanguageBar(
            sourceLanguage: _sourceLanguage,
            targetLanguage: _targetLanguage,
            onSourceChanged: (code) => setState(() => _sourceLanguage = code),
            onTargetChanged: (code) => setState(() => _targetLanguage = code),
            onSwap: () => setState(() {
              final t = _sourceLanguage;
              _sourceLanguage = _targetLanguage;
              _targetLanguage = t;
            }),
          ),
          const SizedBox(height: 16),

          // Profile chips
          Text(
            'Translation Profile',
            style: AppTheme.titleStyle(size: 13, color: AppTheme.brass),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: TranslationProfile.values
                .map(
                  (p) => FilterChip(
                    label: Text(
                      p == TranslationProfile.manga
                          ? '🎌 مانگا و کمیک (Manga / Vision Mode)'
                          : p.displayName,
                      style: const TextStyle(fontSize: 12),
                    ),
                    selected: p == _selectedProfile,
                    onSelected: (_) =>
                        setState(() => _selectedProfile = p),
                    selectedColor: AppTheme.accent,
                    checkmarkColor: AppTheme.wood,
                    backgroundColor: AppTheme.woodLight,
                  ),
                )
                .toList(),
          ),
          const SizedBox(height: 12),

          // Custom Prompt / Instructions field synced with globalSystemPrompt
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Custom Prompt / Instructions (دستورات اختصاصی)',
                style: AppTheme.titleStyle(size: 13, color: AppTheme.brass),
              ),
              TextButton.icon(
                onPressed: () => setState(() => _showCustomPrompt = !_showCustomPrompt),
                icon: Icon(
                  _showCustomPrompt ? Icons.keyboard_arrow_up : Icons.keyboard_arrow_down,
                  size: 16,
                  color: AppTheme.brass,
                ),
                label: Text(
                  _showCustomPrompt ? 'Hide' : 'Edit',
                  style: const TextStyle(fontSize: 11, color: AppTheme.brass),
                ),
              ),
            ],
          ),
          if (_showCustomPrompt || _selectedProfile == TranslationProfile.custom) ...[
            const SizedBox(height: 4),
            TextField(
              controller: _customPromptController,
              maxLines: 3,
              style: const TextStyle(color: Colors.white, fontSize: 13),
              decoration: InputDecoration(
                hintText: 'Enter custom instructions (e.g. Translate into fluent literary Persian)...',
                hintStyle: const TextStyle(color: Colors.white38),
                filled: true,
                fillColor: AppTheme.woodLight.withOpacity(0.5),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
              ),
              onChanged: (v) {
                ref.read(settingsProvider.notifier).updateGlobalSystemPrompt(v.trim());
              },
            ),
          ],
          const SizedBox(height: 16),

          // Provider selector
          _buildProviderSelector(),
          const SizedBox(height: 24),

          // Import area — shows file info + page range selector if imported
          if (_originalLayout != null && !_importing) ...[
            _ImportedFileDisplay(
              fileName: _importedFileName ?? '',
              pageCount: _originalLayout!.pages.length,
            ),
            const SizedBox(height: 12),
            _buildPageRangeSelector(_originalLayout!.pages.length),
          ] else if (!_importing)
            _ImportZone(onImport: _importDocument)
          else
            _ImportZone(
              importing: true,
              onImport: _importDocument,
            ),

          // Action Area: Dark Progress Card during translation, or Export/Start Translation
          const SizedBox(height: 24),
          if (_translating)
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppTheme.surfaceElevated,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: AppTheme.accent.withOpacity(0.4),
                  width: 1.5,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.5,
                          valueColor: AlwaysStoppedAnimation<Color>(AppTheme.accent),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'در حال ترجمه با ${_aiModelUsed.isNotEmpty ? _aiModelUsed : "AI"}...',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      Text(
                        '${(_progress * 100).toInt()}%',
                        style: const TextStyle(
                          color: AppTheme.accent,
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: LinearProgressIndicator(
                      value: _progress.clamp(0.0, 1.0),
                      minHeight: 8,
                      backgroundColor: Colors.white12,
                      valueColor: const AlwaysStoppedAnimation<Color>(AppTheme.accent),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          'بسته $_completedBatches از $_totalBatches • $_completedBlocks از $_totalBlocks بلوک',
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 12,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      Text(
                        '⏱ زمان سپری‌شده: ${_formatElapsed(_elapsedSeconds)}',
                        style: const TextStyle(
                          color: AppTheme.brass,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                  if (_debugLogs.isNotEmpty || _diagnosticBanner.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Container(
                      constraints: const BoxConstraints(minHeight: 54, maxHeight: 82),
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: const Color(0xFF0E1018),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: (_diagnosticIsError ? Colors.orangeAccent : AppTheme.accent)
                              .withOpacity(0.4),
                        ),
                      ),
                      child: _debugLogs.isNotEmpty
                          ? Scrollbar(
                              controller: _debugScrollController,
                              thumbVisibility: true,
                              child: ListView.builder(
                                controller: _debugScrollController,
                                shrinkWrap: true,
                                padding: EdgeInsets.zero,
                                itemCount: _debugLogs.length,
                                itemBuilder: (_, idx) {
                                  final line = _debugLogs[idx];
                                  final isErrLine = line.contains('HTTP 4') ||
                                      line.contains('HTTP 5') ||
                                      line.contains('Timeout') ||
                                      line.contains('Error') ||
                                      line.contains('failed') ||
                                      line.contains('خطا') ||
                                      line.contains('⚠️');
                                  return Text(
                                    line,
                                    textDirection: TextDirection.ltr,
                                    style: TextStyle(
                                      fontFamily: 'monospace',
                                      fontSize: 10,
                                      height: 1.35,
                                      color: isErrLine
                                          ? Colors.orangeAccent
                                          : (line.contains('HTTP 200') || line.contains('✅')
                                              ? const Color(0xFF69F0AE)
                                              : Colors.white70),
                                    ),
                                  );
                                },
                              ),
                            )
                          : Text(
                              _diagnosticBanner,
                              style: TextStyle(
                                fontFamily: 'monospace',
                                color: _diagnosticIsError ? Colors.orangeAccent : Colors.white70,
                                fontSize: 10,
                                height: 1.35,
                              ),
                              maxLines: 3,
                              overflow: TextOverflow.ellipsis,
                            ),
                    ),
                  ],
                  const SizedBox(height: 14),
                  OutlinedButton.icon(
                    onPressed: () {
                      _isCancelled = true;
                      _cancelAllRequests('Cancelled by user');
                      _elapsedTimer?.cancel();
                      _appendDebugLog('Request cancelled by user — all in-flight HTTP aborted', isError: true);
                      setState(() {
                        _translating = false;
                        _statusMessage = 'ترجمه متوقف شد (Cancelled)';
                      });
                    },
                    icon: const Icon(Icons.cancel_outlined, color: Colors.redAccent, size: 18),
                    label: const Text(
                      'توقف / لغو (Cancel)',
                      style: TextStyle(color: Colors.redAccent, fontWeight: FontWeight.w600),
                    ),
                    style: OutlinedButton.styleFrom(
                      side: const BorderSide(color: Colors.redAccent, width: 1.2),
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                  ),
                ],
              ),
            )
          else if (_translatedLayout != null)
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                OutlinedButton.icon(
                  onPressed: _exporting ? null : () => _showExportDialog(),
                  icon: _exporting
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.picture_as_pdf),
                  label: _exporting
                      ? const Text('Exporting...')
                      : const Text('Export & Save PDF'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppTheme.textPrimary,
                    side: const BorderSide(color: AppTheme.accent, width: 1.5),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                  ),
                ),
                const SizedBox(height: 10),
                TextButton.icon(
                  onPressed: _startTranslation,
                  icon: const Icon(Icons.replay, size: 16, color: AppTheme.brass),
                  label: const Text(
                    'Re-translate (ترجمه مجدد)',
                    style: TextStyle(color: AppTheme.brass, fontSize: 13),
                  ),
                ),
              ],
            )
          else if (_originalLayout != null && !_importing)
            Padding(
              padding: const EdgeInsets.only(top: 16),
              child: ElevatedButton.icon(
                onPressed: _startTranslation,
                icon: const Icon(Icons.play_arrow),
                label: const Text('Start Translation'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.accent,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  textStyle: const TextStyle(fontSize: 16),
                ),
              ),
            ),

          if (!_translating && _statusMessage != null && !_importing)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(
                _statusMessage!,
                style: AppTheme.bodyStyle(size: 13, color: AppTheme.textSecondary),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildResultTab(bool hasTranslation) {
    if (!hasTranslation || _translatedLayout == null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_translating) ...[
              const CircularProgressIndicator(
                strokeWidth: 3,
                valueColor: AlwaysStoppedAnimation<Color>(AppTheme.accent),
              ),
              const SizedBox(height: 16),
              Text(
                'در حال ترجمه سند...',
                style: AppTheme.titleStyle(
                  size: 16,
                  color: AppTheme.textPrimary,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'بسته $_completedBatches از $_totalBatches تکمیل شد • $_completedBlocks از $_totalBlocks بلوک ترجمه شده',
                style: AppTheme.captionStyle(color: AppTheme.textSecondary),
              ),
            ] else ...[
              Icon(
                Icons.description_outlined,
                size: 64,
                color: AppTheme.leatherLight.withOpacity(0.5),
              ),
              const SizedBox(height: 16),
              Text(
                'No translation yet',
                style: AppTheme.titleStyle(
                  size: 16,
                  color: AppTheme.textSecondary,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Import a document and tap Translate to get started',
                style: AppTheme.captionStyle(color: AppTheme.textSecondary),
              ),
            ],
          ],
        ),
      );
    }

    final layout = _translatedLayout!;
    final textCount = layout.pages
        .expand((p) => p.elements)
        .whereType<TextBlock>()
        .length;
    final imgCount = layout.pages
        .expand((p) => p.elements)
        .whereType<ImageBlock>()
        .length;
    final failedCount = _translationErrors;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_translating)
            Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: ParchmentCard(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _statusMessage ?? 'Translating in real time...',
                            style: AppTheme.bodyStyle(size: 13, color: AppTheme.accent),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    LinearProgressIndicator(value: _progress > 0 ? _progress : null),
                  ],
                ),
              ),
            ),
          // Result info card
          ParchmentCard(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                Icon(Icons.check_circle, color: AppTheme.accent, size: 28),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _importedFileName ?? 'Document',
                        style: AppTheme.bodyStyle(
                          size: 14, color: AppTheme.textDark),
                      ),
                      Text(
                        '${layout.pages.length} pages • $textCount blocks translated • $imgCount images preserved',
                        style: AppTheme.captionStyle(
                          size: 11,
                          color: AppTheme.textSecondary,
                        ),
                      ),
                      if (_aiTranslatedBlocks > 0 || _fallbackBlocks > 0)
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Row(
                            children: [
                              Icon(
                                _fallbackBlocks == 0
                                    ? Icons.auto_awesome
                                    : Icons.check_circle_outline,
                                size: 12,
                                color: _fallbackBlocks == 0
                                    ? const Color(0xFF6366F1)
                                    : AppTheme.accent,
                              ),
                              const SizedBox(width: 4),
                              Expanded(
                                child: Text(
                                  _aiModelUsed == 'Google Translate (Free)'
                                      ? '🌐 $_fallbackBlocks blocks translated via Google Translate (Free)'
                                      : '✨ $_aiTranslatedBlocks blocks translated with AI (${_aiModelUsed.isNotEmpty ? _aiModelUsed : "AI"})' +
                                          (_fallbackBlocks > 0
                                              ? ' • 🔄 $_fallbackBlocks blocks via high-speed fallback'
                                              : ''),
                                  style: AppTheme.captionStyle(
                                    size: 11,
                                    color: AppTheme.textSecondary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      if (failedCount > 0)
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Row(
                            children: [
                              Icon(
                                Icons.warning,
                                size: 12,
                                color: AppTheme.warning,
                              ),
                              const SizedBox(width: 4),
                              Expanded(
                                child: Text(
                                  '$failedCount block(s) could not be translated and were kept in the original language',
                                  style: AppTheme.captionStyle(
                                    size: 11,
                                    color: AppTheme.warning,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
                Icon(Icons.chevron_right, color: AppTheme.leatherLight),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Prominent Export button on the Result tab
          if (_translatedLayout != null) _buildExportButton(),
          const SizedBox(height: 8),

          // Preview
          ...layout.pages.map((page) {
            return Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: ParchmentCard(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Page ${page.pageNumber}',
                      style: AppTheme.titleStyle(
                        size: 13,
                        color: AppTheme.accent,
                      ),
                    ),
                    const SizedBox(height: 8),
                    ...page.elements.map((el) {
                      if (el is TextBlock)
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 4),
                          child: SelectableText(
                            el.text,
                            style: AppTheme.bodyStyle(
                              size: 12,
                              color: AppTheme.textDark,
                            ),
                          ),
                        );
                      if (el is ImageBlock)
                        return Container(
                          height: 48,
                          margin: const EdgeInsets.only(bottom: 4),
                          decoration: BoxDecoration(
                            color: AppTheme.leatherLight.withOpacity(0.3),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: const Center(
                            child: Icon(
                              Icons.image,
                              size: 20,
                              color: AppTheme.leatherLight,
                            ),
                          ),
                        );
                      return const SizedBox.shrink();
                    }),
                  ],
                ),
              ),
            );
          }).toList(),
        ],
      ),
    );
  }

  Widget _buildActiveEngineBanner(AiProvider activeProvider) {
    final isAi = activeProvider.type != ProviderType.googleFree;
    final modelText = activeProvider.selectedModel.isNotEmpty
        ? ' (${activeProvider.selectedModel})'
        : '';
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      decoration: BoxDecoration(
        color: isAi
            ? AppTheme.accent.withOpacity(0.12)
            : AppTheme.woodLight.withOpacity(0.6),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: isAi ? AppTheme.accent : AppTheme.woodLight,
          width: 1.2,
        ),
      ),
      child: Row(
        children: [
          Icon(
            isAi ? Icons.auto_awesome : Icons.translate,
            color: isAi ? AppTheme.accent : AppTheme.brass,
            size: 20,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      'موتور فعال: ',
                      style: AppTheme.titleStyle(size: 13, color: AppTheme.brass),
                    ),
                    Expanded(
                      child: Text(
                        '${activeProvider.name}$modelText',
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
                if (!isAi) ...[
                  const SizedBox(height: 2),
                  const Text(
                    'موتور هوش مصنوعی تنظیم نشده؛ از ترجمه گوگل استفاده می‌شود.',
                    style: TextStyle(fontSize: 10, color: Colors.orangeAccent),
                  ),
                ],
              ],
            ),
          ),
          if (isAi && activeProvider.apiKey.isNotEmpty)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: Colors.green.withOpacity(0.2),
                borderRadius: BorderRadius.circular(4),
                border: Border.all(color: Colors.greenAccent, width: 0.8),
              ),
              child: const Text(
                'API KEY ✅',
                style: TextStyle(
                  fontSize: 10,
                  color: Colors.greenAccent,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
        ],
      ),
    );
  }

  AiProvider _resolveDefaultProvider(List<AiProvider> providers) {
    if (providers.isEmpty) {
      return const AiProvider(
        id: 'google-free',
        name: 'Google Translate Free',
        type: ProviderType.googleFree,
        baseUrl: '',
        isFreeTier: true,
      );
    }
    // Automatically select the configured active AI provider with non-empty apiKey
    final configuredWithKey = providers
        .where((p) => p.type != ProviderType.googleFree && p.isActive && p.apiKey.isNotEmpty)
        .toList();
    if (configuredWithKey.isNotEmpty) {
      return configuredWithKey.first;
    }
    final configured = providers
        .where((p) => p.type != ProviderType.googleFree && p.isActive)
        .toList();
    if (configured.isNotEmpty) {
      return configured.first;
    }
    return providers.first;
  }

  Widget _buildProviderSelector() {
    final providers = ref.watch(activeProvidersProvider);
    if (providers.isEmpty) {
      return ParchmentCard(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            Icon(Icons.info_outline, color: AppTheme.accent, size: 20),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'No providers configured — using Google Free by default',
                style: AppTheme.captionStyle(color: AppTheme.textSecondary),
              ),
            ),
          ],
        ),
      );
    }

    final activeProvider = _selectedProviderId != null
        ? providers.firstWhere(
            (p) => p.id == _selectedProviderId,
            orElse: () => _resolveDefaultProvider(providers),
          )
        : _resolveDefaultProvider(providers);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Provider',
          style: AppTheme.titleStyle(size: 13, color: AppTheme.brass),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: providers
              .map(
                (p) => FilterChip(
                  avatar: Icon(
                    p.isFreeTier ? Icons.free_breakfast : Icons.star,
                    size: 14,
                    color: AppTheme.accent,
                  ),
                  label: Text(
                    p.type != ProviderType.googleFree && p.selectedModel.isNotEmpty
                        ? '${p.name} • ${p.selectedModel}'
                        : p.name,
                    style: const TextStyle(fontSize: 11),
                  ),
                  selected: (p.id == activeProvider.id),
                  onSelected: (_) =>
                      setState(() => _selectedProviderId = p.id),
                  selectedColor: AppTheme.accent,
                  checkmarkColor: AppTheme.wood,
                  backgroundColor: AppTheme.woodLight,
                ),
              )
              .toList(),
        ),
        if (activeProvider.selectedModel.isNotEmpty) ...[
          const SizedBox(height: 6),
          Row(
            children: [
              Icon(Icons.tune, size: 13, color: AppTheme.brass.withOpacity(0.8)),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Model: ${activeProvider.selectedModel}',
                  style: TextStyle(
                    fontSize: 11,
                    color: AppTheme.textSecondary,
                    fontWeight: FontWeight.w500,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ],
      ],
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
      case 'txt':
      case 'md':
      case 'markdown':
      case 'text':
        return TxtLayoutParser();
      default:
        return null;
    }
  }

  /// Convert CbzImporter DocumentContent into DocumentLayout for translation pipeline.
  DocumentLayout _cbzContentToLayout(DocumentContent content) {
    final pages = <PageLayout>[];
    for (var i = 0; i < content.pages.length; i++) {
      final docPage = content.pages[i];
      final elements = <DocumentElement>[];
      // Add image blocks for each page image
      for (final img in docPage.images) {
        elements.add(
          DocumentElement.imageBlock(
            imageBytes: Uint8List.fromList(img.bytes),
            x: 0,
            y: 0,
            width: 612,
            height: 792,
            label: DocItemLabel.picture,
          ),
        );
      }
      // Add text block if any text was extracted
      if (docPage.text.trim().isNotEmpty) {
        elements.add(
          DocumentElement.textBlock(
            text: docPage.text,
            orig: docPage.text,
            x: 0,
            y: 0,
            width: 612,
            height: 100,
            fontSize: 12,
            fontWeight: 'normal',
            fontStyle: 'normal',
            fontFamily: 'sans-serif',
            label: DocItemLabel.text,
          ),
        );
      }
      pages.add(PageLayout(pageNumber: docPage.pageNumber, elements: elements));
    }
    return DocumentLayout(pages: pages, sourceFormat: 'cbz');
  }

  void _applyPageRange(int start, int end, int totalPages) {
    final safeStart = start.clamp(1, totalPages);
    final safeEnd = end.clamp(safeStart, totalPages);
    setState(() {
      _rangeStartPage = safeStart;
      _rangeEndPage = safeEnd;
      _startPageController.text = '$safeStart';
      _endPageController.text = '$safeEnd';
    });
  }

  Widget _buildPageRangeSelector(int totalPages) {
    if (totalPages <= 1) return const SizedBox.shrink();
    final enabled = !_translating;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppTheme.surface.withOpacity(0.85),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.accent.withOpacity(0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.menu_book_outlined, size: 16, color: AppTheme.brass),
              const SizedBox(width: 6),
              Text(
                'محدوده صفحات ترجمه (Page Range • از $_rangeStartPage تا $_rangeEndPage از $totalPages)',
                style: AppTheme.titleStyle(size: 12, color: AppTheme.brass),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _startPageController,
                  enabled: enabled,
                  keyboardType: TextInputType.number,
                  style: const TextStyle(color: Colors.white, fontSize: 13),
                  decoration: InputDecoration(
                    labelText: 'از صفحه',
                    labelStyle: const TextStyle(color: Colors.white70, fontSize: 11),
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    filled: true,
                    fillColor: AppTheme.woodLight.withOpacity(0.45),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                  onChanged: (v) {
                    final parsed = int.tryParse(v.trim());
                    if (parsed != null) {
                      setState(() {
                        _rangeStartPage = parsed.clamp(1, totalPages);
                        if (_rangeEndPage < _rangeStartPage) {
                          _rangeEndPage = _rangeStartPage;
                          _endPageController.text = '$_rangeEndPage';
                        }
                      });
                    }
                  },
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: _endPageController,
                  enabled: enabled,
                  keyboardType: TextInputType.number,
                  style: const TextStyle(color: Colors.white, fontSize: 13),
                  decoration: InputDecoration(
                    labelText: 'تا صفحه (کل: $totalPages)',
                    labelStyle: const TextStyle(color: Colors.white70, fontSize: 11),
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    filled: true,
                    fillColor: AppTheme.woodLight.withOpacity(0.45),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                  onChanged: (v) {
                    final parsed = int.tryParse(v.trim());
                    if (parsed != null) {
                      setState(() {
                        _rangeEndPage = parsed.clamp(_rangeStartPage, totalPages);
                      });
                    }
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              ChoiceChip(
                label: const Text('همه صفحات', style: TextStyle(fontSize: 11)),
                selected: _rangeStartPage == 1 && _rangeEndPage == totalPages,
                onSelected: enabled ? (_) => _applyPageRange(1, totalPages, totalPages) : null,
                selectedColor: AppTheme.accent,
                backgroundColor: AppTheme.woodLight,
              ),
              if (totalPages >= 5)
                ChoiceChip(
                  label: const Text('۵ صفحه اول', style: TextStyle(fontSize: 11)),
                  selected: _rangeStartPage == 1 && _rangeEndPage == 5,
                  onSelected: enabled ? (_) => _applyPageRange(1, math.min(5, totalPages), totalPages) : null,
                  selectedColor: AppTheme.accent,
                  backgroundColor: AppTheme.woodLight,
                ),
              if (totalPages >= 10)
                ChoiceChip(
                  label: const Text('۱۰ صفحه اول', style: TextStyle(fontSize: 11)),
                  selected: _rangeStartPage == 1 && _rangeEndPage == 10,
                  onSelected: enabled ? (_) => _applyPageRange(1, math.min(10, totalPages), totalPages) : null,
                  selectedColor: AppTheme.accent,
                  backgroundColor: AppTheme.woodLight,
                ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _importDocument() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: [
          'pdf',
          'epub',
          'docx',
          'txt',
          'md',
          'markdown',
          'cbz',
          'cbr',
          'zip',
          'jpg',
          'jpeg',
          'png',
          'webp',
        ],
      );
      if (result == null || result.files.isEmpty) return;
      final file = result.files.first;
      if (file.path == null) return;

      final ext = file.name.toLowerCase().split('.').last;
      if (ext == 'jpg' || ext == 'jpeg' || ext == 'png' || ext == 'webp') {
        final imgBytes = await File(file.path!).readAsBytes();
        final layout = DocumentLayout(
          pages: [
            PageLayout(
              pageNumber: 1,
              elements: [
                DocumentElement.imageBlock(
                  imageBytes: imgBytes,
                  x: 0,
                  y: 0,
                  width: 612,
                  height: 800,
                  label: DocItemLabel.picture,
                  mimeType: 'image/$ext',
                  altText: file.name,
                ),
              ],
              pageWidth: 612,
              pageHeight: 800,
            ),
          ],
          title: file.name.replaceAll(RegExp(r'\.[^.]+$'), ''),
          sourceFormat: 'image',
        );
        setState(() {
          _originalLayout = layout;
          _importedFileName = file.name;
          _importing = false;
          _rangeStartPage = 1;
          _rangeEndPage = 1;
          _startPageController.text = '1';
          _endPageController.text = '1';
          _statusMessage = 'Loaded image page — ready to translate';
          _translatedLayout = null;
        });
        return;
      }

      if (ext == 'cbz' || ext == 'cbr' || ext == 'zip') {
        final cbzParser = CbzImporter();
        setState(() {
          _importing = true;
          _importedFileName = file.name;
          _statusMessage = 'Extracting comic pages...';
          _translatedLayout = null;
        });
        try {
          final result = await cbzParser.parse(file.path!);
          if (result.isError) {
            _importing = false;
            _statusMessage = 'Import failed: ${result.error?.message}';
            if (mounted) {
              setState(() {});
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text('Import failed: ${result.error?.message}'),
                  backgroundColor: Colors.red,
                ),
              );
            }
            return;
          }
          _originalLayout = _cbzContentToLayout(result.content!);
          final pCount = _originalLayout!.pages.length;
          _rangeStartPage = 1;
          _rangeEndPage = pCount;
          _startPageController.text = '1';
          _endPageController.text = '$pCount';
          _importing = false;
          _statusMessage =
              'Loaded ${result.content!.pages.length} comic pages — ready to translate';
          if (mounted) {
            setState(() {});
          }
        } catch (e) {
          _importing = false;
          _statusMessage = 'Comic import failed: $e';
          if (mounted) {
            setState(() {});
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text('Comic import failed: $e'),
                backgroundColor: Colors.red,
              ),
            );
          }
          return;
        }
        return;
      }

      final parser = _getParser(file.path!);
      if (parser == null) {
        _importing = false;
        _statusMessage = 'Unsupported format. Use PDF, EPUB, DOCX, TXT, MD, CBZ, ZIP, or Images.';
        if (mounted) {
          setState(() {});
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Unsupported format. Use PDF, EPUB, DOCX, TXT, MD, CBZ, ZIP, or Images.'),
              duration: Duration(seconds: 3),
            ),
          );
        }
        return;
      }

      setState(() {
        _importing = true;
        _importedFileName = file.name;
        _statusMessage = 'Parsing document layout...';
        _translatedLayout = null;
      });

      final layout = await parser.parseLayout(file.path!);
      _originalLayout = layout;
      final pCount = layout.pages.length;
      _rangeStartPage = 1;
      _rangeEndPage = pCount;
      _startPageController.text = '1';
      _endPageController.text = '$pCount';
      _importing = false;
      _statusMessage =
          'Loaded ${layout.pages.length} pages — ready to translate';
      if (mounted) {
        setState(() {});
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _importing = false;
          _statusMessage = 'Import failed: $e';
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Import failed: $e'),
            duration: const Duration(seconds: 4),
            action: SnackBarAction(label: 'Dismiss', onPressed: () {}),
          ),
        );
      }
    }
  }

  Future<void> _startTranslation() async {
    if (_originalLayout == null) return;

    // 1. Resolve Provider and Pre-Compile System Prompt
    final settings = ref.read(settingsProvider);
    final providers = ref.read(activeProvidersProvider);
    final provider = _selectedProviderId != null
        ? providers.firstWhere(
            (p) => p.id == _selectedProviderId,
            orElse: () => _resolveDefaultProvider(providers),
          )
        : _resolveDefaultProvider(providers);

    final String textCustom = _customPromptController.text.trim();
    final String globalCustom = settings.globalSystemPrompt.trim();
    final String effectiveCustomPrompt = textCustom.isNotEmpty
        ? (globalCustom.isNotEmpty && textCustom != globalCustom
            ? '$textCustom\n$globalCustom'
            : textCustom)
        : globalCustom;

    if (provider.type != ProviderType.googleFree && provider.apiKey.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('کلید API برای ${provider.name} تنظیم نشده است. لطفاً از تب Providers کلید را وارد کنید.'),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    // Apply Page Range Selection FIRST so large 400+ page books only process selected pages in RAM
    final int totalDocPages = _originalLayout!.pages.length;
    final int parsedStart = int.tryParse(_startPageController.text.trim()) ?? _rangeStartPage;
    final int parsedEnd = int.tryParse(_endPageController.text.trim()) ?? _rangeEndPage;
    final int startPageNum = parsedStart.clamp(1, totalDocPages);
    final int endPageNum = parsedEnd.clamp(startPageNum, totalDocPages);
    _rangeStartPage = startPageNum;
    _rangeEndPage = endPageNum;

    final rawRangePages = _originalLayout!.pages.sublist(
      startPageNum - 1,
      endPageNum,
    );
    final pipeline = createDefaultPipeline();
    _statusMessage = 'Running layout pipeline (pages $startPageNum-$endPageNum)...';
    if (mounted) setState(() {});
    final processedRangeLayout = await pipeline.process(
      DocumentLayout(
        pages: rawRangePages,
        title: _originalLayout!.title,
        author: _originalLayout!.author,
        sourceFormat: _originalLayout!.sourceFormat,
        defaultDirection: _originalLayout!.defaultDirection,
        totalPages: rawRangePages.length,
      ),
    );
    final List<PageLayout> targetSourcePages = processedRangeLayout.pages;

    _translationErrors = 0;
    _aiTranslatedBlocks = 0;
    _fallbackBlocks = 0;
    _aiModelUsed = provider.selectedModel.isNotEmpty
        ? provider.selectedModel
        : provider.name;

    final isRtl = ['ar', 'fa', 'he', 'ur'].contains(_targetLanguage);

    // 2. Pre-create mutable translated pages for selected range
    final translatedPages = <PageLayout>[];
    for (final page in targetSourcePages) {
      translatedPages.add(
        PageLayout(
          pageNumber: page.pageNumber,
          elements: List<DocumentElement>.from(page.elements),
          pageWidth: page.pageWidth,
          pageHeight: page.pageHeight,
        ),
      );
    }

    _cancelAllRequests('Starting new translation');
    _elapsedTimer?.cancel();
    _elapsedSeconds = 0;
    _debugLogs.clear();
    _translatedLayout = null;
    _isCancelled = false;
    _translating = true;
    _progress = 0.0;
    _appendDebugLog(
      'Starting: ${provider.name} (model=${_aiModelUsed}, pages $startPageNum-$endPageNum)',
      isError: false,
    );
    _statusMessage = 'در حال آماده‌سازی و ساخت بسته‌های ترجمه...';
    if (mounted) setState(() {});

    _elapsedTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted || !_translating || _isCancelled) {
        timer.cancel();
        return;
      }
      setState(() {
        _elapsedSeconds++;
      });
    });

    final dataSource = TranslationDataSourceImpl();

    // 3. Flatten translatable blocks with immutable sequential globalIndex & clean kerning
    final allBlocks = <_DocBlockRef>[];
    int currentGlobalIndex = 0;

    for (int pi = 0; pi < targetSourcePages.length; pi++) {
      final page = targetSourcePages[pi];
      for (int ei = 0; ei < page.elements.length; ei++) {
        final element = page.elements[ei];
        if (element is TextBlock && element.text.trim().isNotEmpty) {
          final cleaned = cleanPdfKerning(element.text.trim());
          final block = element.text != cleaned
              ? element.copyWith(text: cleaned, orig: element.orig ?? cleaned)
              : element;
          allBlocks.add(
            _DocBlockRef(
              globalIndex: currentGlobalIndex++,
              pageIndex: pi,
              elementIndex: ei,
              block: block,
            ),
          );
        }
      }
    }

    void notifyLiveBlock(int globalIdx, String translatedText) {
      if (globalIdx < 0 || globalIdx >= allBlocks.length) return;
      final ref = allBlocks[globalIdx];
      final el = ref.block;
      final polished = polishPersianTypography(translatedText);

      translatedPages[ref.pageIndex].elements[ref.elementIndex] =
          DocumentElement.textBlock(
        text: polished,
        orig: el.orig ?? el.text,
        x: el.x,
        y: el.y,
        width: el.width,
        height: el.height,
        fontSize: el.fontSize,
        fontWeight: el.fontWeight,
        fontStyle: el.fontStyle,
        fontFamily: el.fontFamily,
        color: el.color,
        language: _targetLanguage,
        label: el.label,
        contentLayer: el.contentLayer,
        selfRef: el.selfRef,
        readingOrder: el.readingOrder,
      );
    }

    // 4. Parallel Micro-Batching (max 12 blocks / max 1,400 chars per AI batch; 8 blocks / 800 chars for Google Free)
    final int batchMaxCount = provider.type == ProviderType.googleFree ? 8 : 12;
    final int batchMaxChars = provider.type == ProviderType.googleFree ? 800 : 1400;
    final batches = <List<_DocBlockRef>>[];
    if (allBlocks.isNotEmpty) {
      var curBatch = <_DocBlockRef>[];
      int curChars = 0;

      for (int i = 0; i < allBlocks.length; i++) {
        final item = allBlocks[i];
        final textLen = item.block.text.length;
        final wouldExceedCount = curBatch.length >= batchMaxCount;
        final wouldExceedChars = curBatch.isNotEmpty && (curChars + textLen > batchMaxChars);

        if (wouldExceedCount || wouldExceedChars) {
          batches.add(curBatch);
          curBatch = <_DocBlockRef>[];
          curChars = 0;
        }
        curBatch.add(item);
        curChars += textLen;
      }
      if (curBatch.isNotEmpty) {
        batches.add(curBatch);
      }
    }

    _totalBatches = batches.length;
    _totalBlocks = allBlocks.length;
    _completedBatches = 0;
    _completedBlocks = 0;
    _statusMessage = 'بسته ۰ از $_totalBatches تکمیل شد • ۰ از $_totalBlocks بلوک ترجمه شده';
    if (mounted) setState(() {});

    String extractLastSentences(List<String> texts) {
      if (texts.isEmpty) return '';
      final combined = texts.join(' ');
      final sentences = combined
          .split(RegExp(r'[.!?؟؛\n]+'))
          .map((s) => s.trim())
          .where((s) => s.isNotEmpty)
          .toList();
      if (sentences.isEmpty) return '';
      final count = sentences.length >= 2 ? 2 : 1;
      return '${sentences.sublist(sentences.length - count).join('. ')}.';
    }

    final batchSourceContext = List<String>.generate(batches.length, (bi) {
      if (bi == 0) return '';
      final prevBatch = batches[bi - 1];
      return extractLastSentences(prevBatch.map((b) => b.block.text).toList());
    });

    int completedBatches = 0;
    int completedBlocks = 0;

    bool isUnchangedTranslation(String src, String out) {
      if (_targetLanguage == 'en') return false;
      final cleanSrc = src.trim();
      final cleanOut = out.trim();
      if (cleanOut.isEmpty) return true;
      return RegExp(r'[a-zA-Z]{4,}').hasMatch(cleanSrc) &&
          cleanOut.toLowerCase() == cleanSrc.toLowerCase();
    }

    Future<void> translateSingleBatch(
      List<_DocBlockRef> batch,
      int batchIdx,
      int totalBatchCount,
    ) async {
      if (_isCancelled || !mounted) return;

      final batchTexts = batch.map((b) => b.block.text).toList();
      final prevContext = batchSourceContext[batchIdx];
      final sw = Stopwatch()..start();

      final batchCancelToken = CancelToken();
      _activeCancelTokens.add(batchCancelToken);

      _appendDebugLog(
        'Batch ${batchIdx + 1}/$totalBatchCount -> ${provider.name} (${batchTexts.length} blocks)',
        isError: false,
      );

      try {
        final isOpenRouterProv = provider.type == ProviderType.openrouter ||
            provider.baseUrl.contains('openrouter.ai');
        final batchTimeout = provider.type == ProviderType.googleFree
            ? const Duration(seconds: 60)
            : (isOpenRouterProv
                ? const Duration(seconds: 105)
                : const Duration(seconds: 65));

        final batchRes = await dataSource
            .translateBatch(
              texts: batchTexts,
              sourceLanguage: _sourceLanguage,
              targetLanguage: _targetLanguage,
              profile: _selectedProfile,
              provider: provider,
              customPrompt: effectiveCustomPrompt,
              previousContext: prevContext,
              cancelToken: batchCancelToken,
              onBlockProgress: (localIdx, trans) {
                if (_isCancelled || !mounted) return;
                if (localIdx >= 0 && localIdx < batch.length) {
                  notifyLiveBlock(batch[localIdx].globalIndex, trans);
                }
              },
              onDiagnostic: (msg) {
                if (_isCancelled || !mounted) return;
                _appendDebugLog(msg);
              },
            )
            .timeout(
              batchTimeout,
              onTimeout: () {
                if (!batchCancelToken.isCancelled) {
                  batchCancelToken.cancel('Batch timeout');
                }
                throw TimeoutException('Batch ${batchIdx + 1} timed out after ${batchTimeout.inSeconds}s');
              },
            );

        if (_isCancelled || !mounted) return;

        sw.stop();
        _aiTranslatedBlocks += batchRes.aiCount;
        _fallbackBlocks += batchRes.fallbackCount;
        if (batchRes.aiCount > 0 &&
            batchRes.modelUsed.isNotEmpty &&
            !batchRes.modelUsed.contains('Fallback') &&
            !batchRes.modelUsed.contains('Free')) {
          _aiModelUsed = batchRes.modelUsed;
        }

        int batchUntranslated = 0;
        for (int k = 0; k < batch.length; k++) {
          final origText = batch[k].block.text;
          final trans = k < batchRes.translations.length
              ? batchRes.translations[k]
              : origText;
          if (isUnchangedTranslation(origText, trans)) {
            batchUntranslated++;
          }
          notifyLiveBlock(batch[k].globalIndex, trans);
        }
        _translationErrors += batchUntranslated;

        final secs = (sw.elapsedMilliseconds / 1000).toStringAsFixed(1);
        _appendDebugLog(
          batchUntranslated > 0
              ? '⚠️ Batch ${batchIdx + 1} done in ${secs}s ($batchUntranslated untranslated)'
              : '✅ Batch ${batchIdx + 1} done in ${secs}s (${batch.length}/${batch.length} blocks)',
          isError: batchUntranslated > 0,
        );
      } catch (err) {
        sw.stop();
        if (_isCancelled || !mounted || batchCancelToken.isCancelled && _isCancelled) return;
        final shortErr = err.toString().length > 90
            ? '${err.toString().substring(0, 90)}...'
            : err.toString();
        _appendDebugLog('⚠️ Batch ${batchIdx + 1} error: $shortErr -> Google Free fallback', isError: true);

        final fbCancelToken = CancelToken();
        _activeCancelTokens.add(fbCancelToken);
        try {
          final fbList = await dataSource
              .translateWithGoogleFreeParallel(
                texts: batchTexts,
                sourceLanguage: _sourceLanguage,
                targetLanguage: _targetLanguage,
                concurrency: 4,
                cancelToken: fbCancelToken,
                onDiagnostic: (msg) {
                  if (_isCancelled || !mounted) return;
                  _appendDebugLog(msg);
                },
              )
              .timeout(
                const Duration(seconds: 45),
                onTimeout: () {
                  if (!fbCancelToken.isCancelled) {
                    fbCancelToken.cancel('Google Free fallback timeout');
                  }
                  throw TimeoutException('Google Free fallback timed out after 45s');
                },
              );
          if (_isCancelled || !mounted) return;
          _fallbackBlocks += fbList.length;
          int fbUntranslated = 0;
          for (int k = 0; k < batch.length; k++) {
            final origText = batch[k].block.text;
            final trans = k < fbList.length ? fbList[k] : origText;
            if (isUnchangedTranslation(origText, trans)) {
              fbUntranslated++;
            }
            notifyLiveBlock(batch[k].globalIndex, trans);
          }
          _translationErrors += fbUntranslated;
        } catch (fbErr) {
          _appendDebugLog('Google Free fallback failed: $fbErr', isError: true);
          _translationErrors += batch.length;
        } finally {
          _activeCancelTokens.remove(fbCancelToken);
        }
      } finally {
        _activeCancelTokens.remove(batchCancelToken);
        completedBatches++;
        completedBlocks += batch.length;
        _completedBatches = completedBatches;
        _completedBlocks = completedBlocks;
        _progress = _totalBlocks > 0
            ? (completedBlocks / _totalBlocks).clamp(0.0, 1.0)
            : (completedBatches / totalBatchCount).clamp(0.0, 1.0);
        _statusMessage =
            'بسته $_completedBatches از $_totalBatches تکمیل شد • $_completedBlocks از $_totalBlocks بلوک ترجمه شده';
        if (mounted && !_isCancelled) {
          setState(() {});
        }
      }
    }

    try {
      // 5. Safe Concurrency Pool: OpenRouter staggered 2x workers; Google Free 1 batch worker (inner 3x); others 3x
      if (batches.isNotEmpty) {
        final isOpenRouter = provider.type == ProviderType.openrouter ||
            provider.baseUrl.contains('openrouter.ai');
        final int maxConcurrency = provider.type == ProviderType.googleFree
            ? 1
            : (isOpenRouter ? 2 : 3);
        final int workerCount = batches.length < maxConcurrency ? batches.length : maxConcurrency;
        int nextBatchIdx = 0;

        Future<void> runWorker(int workerIdx) async {
          if (isOpenRouter && workerIdx > 0) {
            await Future<void>.delayed(Duration(milliseconds: workerIdx * 300));
          }
          while (true) {
            if (_isCancelled || !mounted) return;
            final int currentIdx = nextBatchIdx;
            if (currentIdx >= batches.length) return;
            nextBatchIdx++;

            await Future<void>.delayed(Duration.zero);

            final batch = batches[currentIdx];
            await translateSingleBatch(batch, currentIdx, batches.length);
          }
        }

        await Future.wait(List.generate(workerCount, (wIdx) => runWorker(wIdx)));
      }

      if (_isCancelled || !mounted) {
        _translating = false;
        _statusMessage = 'ترجمه متوقف شد (Cancelled)';
        if (mounted) setState(() {});
        return;
      }

      // 6. Manga / Vision OCR Mode for selected page range
      final isMangaMode = _selectedProfile == TranslationProfile.manga;
      for (int pi = 0; pi < targetSourcePages.length; pi++) {
        if (_isCancelled || !mounted) break;
        final origPage = targetSourcePages[pi];
        final hasImage = origPage.elements.any((e) => e is ImageBlock && e.imageBytes.isNotEmpty);
        final hasNoText = !origPage.elements.any((e) => e is TextBlock && e.text.trim().isNotEmpty);

        if ((isMangaMode || hasNoText) && hasImage) {
          _statusMessage = 'Analyzing manga panels with Vision AI (Page ${origPage.pageNumber})...';
          _diagnosticIsError = false;
          _diagnosticBanner = '🖼️ در حال تحلیل تصویر صفحه ${origPage.pageNumber}...';
          if (mounted) setState(() {});

          for (final el in origPage.elements) {
            if (_isCancelled || !mounted) break;
            if (el is ImageBlock && el.imageBytes.isNotEmpty) {
              final mangaCancelToken = CancelToken();
              _activeCancelTokens.add(mangaCancelToken);
              try {
                final mangaText = await dataSource.translateMangaVisionPage(
                  imageBytes: el.imageBytes,
                  provider: provider,
                  targetLanguage: _targetLanguage,
                  cancelToken: mangaCancelToken,
                );
                if (mangaText.trim().isNotEmpty) {
                  _aiTranslatedBlocks++;
                  translatedPages[pi].elements.add(
                    DocumentElement.textBlock(
                      text: polishPersianTypography(mangaText),
                      orig: 'Manga Page ${origPage.pageNumber}',
                      x: 0,
                      y: 0,
                      width: 612,
                      height: 100,
                      fontSize: 12.0,
                      fontWeight: 'normal',
                      label: DocItemLabel.text,
                      language: _targetLanguage,
                    ),
                  );
                }
              } catch (e) {
                _appendDebugLog('Manga Vision OCR p${origPage.pageNumber} error: $e', isError: true);
                debugPrint('DocTranslation Manga Vision OCR error: $e');
              } finally {
                _activeCancelTokens.remove(mangaCancelToken);
              }
            }
          }
        }
      }

      if (_isCancelled || !mounted) {
        _translating = false;
        _statusMessage = 'ترجمه متوقف شد (Cancelled)';
        if (mounted) setState(() {});
        return;
      }

      // 7. Translation Complete! Populate _translatedLayout and animate smoothly to Result tab
      _translatedLayout = DocumentLayout(
        pages: translatedPages,
        defaultDirection: isRtl ? 'rtl' : 'ltr',
        title: _originalLayout!.title,
        author: _originalLayout!.author,
      );
      _translating = false;
      _progress = 1.0;
      _statusMessage = 'ترجمه با موفقیت تکمیل شد!';
      if (mounted) {
        setState(() {
          _tabController.animateTo(1);
        });
      }
    } catch (e) {
      _translating = false;
      _statusMessage = 'Translation interrupted: $e';
      if (mounted) setState(() {});
    } finally {
      _elapsedTimer?.cancel();
    }
  }

  void _showExportDialog() {
    if (_translatedLayout == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Cannot export: no translated content'),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }
    String fmt = 'pdf';
    // Always detect RTL from actual content, not source language
    String dir = 'ltr';
    if (_translatedLayout != null) {
      final allText = _translatedLayout!.allTextBlocks.map((b) => b.text).join('');
      final isTargetRtl = ['fa', 'ar', 'ur', 'he'].contains(_targetLanguage);
      final hasRtlChars = RegExp(r'[\u0600-\u06FF\u0750-\u077F\u08A0-\u08FF\uFB50-\uFDFF\uFE70-\uFEFF]').hasMatch(allText);
      if (isTargetRtl || hasRtlChars) {
        dir = 'rtl';
      }
    }
    final name = (_importedFileName ?? 'document').replaceAll(
      RegExp(r'\.[^.]+$'),
      '',
    );

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          backgroundColor: AppTheme.parchment,
          title: Text(
            'Export Translation',
            style: AppTheme.titleStyle(color: AppTheme.textDark),
          ),
          content: _exporting
              ? const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                    SizedBox(width: 12),
                    Text('Generating file...'),
                  ],
                )
              : Column(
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
                              onSelected: _exporting
                                  ? null
                                  : (_) => setDlg(() => fmt = f),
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
                          onSelected: _exporting
                              ? null
                              : (_) => setDlg(() => dir = 'ltr'),
                        ),
                        ChoiceChip(
                          label: const Text('RTL'),
                          selected: dir == 'rtl',
                          onSelected: _exporting
                              ? null
                              : (_) => setDlg(() => dir = 'rtl'),
                        ),
                      ],
                    ),
                  ],
                ),
          actions: [
            TextButton(
              onPressed: _exporting ? null : () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            OutlinedButton.icon(
              onPressed: _exporting
                  ? null
                  : () async {
                      Navigator.pop(ctx);
                      await _doExport(fmt, dir, name, false);
                    },
              icon: const Icon(Icons.save_alt),
              label: const Text('Save'),
            ),
            FilledButton.icon(
              onPressed: _exporting
                  ? null
                  : () async {
                      Navigator.pop(ctx);
                      await _doExport(fmt, dir, name, true);
                    },
              icon: const Icon(Icons.share),
              label: const Text('Share'),
            ),
          ],
        ),
      ),
    );
  }

  /// Exports content to a byte buffer in memory with optional page-by-page progress
  Future<Uint8List> _generateExportBytes(
    String fmt,
    String dir, {
    void Function(int currentPage, int totalPages)? onProgress,
  }) async {
    switch (fmt) {
      case 'pdf':
        return await LayoutExporter.exportPdfBytes(
          layout: _translatedLayout!,
          direction: dir,
          onProgress: onProgress,
        );
      case 'docx':
        return await LayoutExporter.exportDocxBytes(
          layout: _translatedLayout!,
          direction: dir,
        );
      case 'epub':
        return await LayoutExporter.exportEpubBytes(
          layout: _translatedLayout!,
        );
      case 'html':
        final content = LayoutExporter.toHtml(_translatedLayout!);
        return Uint8List.fromList(utf8.encode(content));
      case 'md':
        final content = LayoutExporter.toMarkdown(_translatedLayout!);
        return Uint8List.fromList(utf8.encode(content));
      case 'txt':
        final text = _translatedLayout!.pages
            .expand((p) => p.elements)
            .whereType<TextBlock>()
            .map((e) => e.text)
            .join('\n\n');
        final finalText = dir == 'rtl' ? '\u200F$text' : text;
        return Uint8List.fromList(utf8.encode(finalText));
      case 'json':
        final data = <String, dynamic>{
          'title': _translatedLayout!.title,
          'author': _translatedLayout!.author,
          'pages': _translatedLayout!.pages
              .map((p) => <String, dynamic>{
                    'pageNumber': p.pageNumber,
                    'elements': p.elements
                        .map((e) => e is TextBlock
                            ? <String, dynamic>{'type': 'text', 'text': e.text}
                            : <String, dynamic>{'type': 'image'})
                        .toList(),
                  })
              .toList(),
        };
        final content = jsonEncode(data);
        return Uint8List.fromList(utf8.encode(content));
      default:
        throw Exception('Unsupported format: $fmt');
    }
  }

  Future<void> _showPostExportDialog(
    ExportSaveResult saveRes,
    String fmt,
    Uint8List bytes,
  ) async {
    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.parchment,
        title: Row(
          children: [
            const Icon(Icons.check_circle, color: Color(0xFF2E7D32)),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'فایل با موفقیت ذخیره شد',
                style: AppTheme.titleStyle(size: 16, color: AppTheme.textDark),
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              saveRes.fileName,
              style: const TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 13,
                color: Colors.black87,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'مسیر: ${saveRes.displayPath}',
              style: const TextStyle(fontSize: 12, color: Colors.black54),
            ),
            const SizedBox(height: 4),
            Text(
              'حجم: ${ExportStorageHelper.formatFileSize(saveRes.sizeBytes)}',
              style: const TextStyle(fontSize: 12, color: Colors.black54),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('بستن'),
          ),
          OutlinedButton.icon(
            icon: const Icon(Icons.share),
            label: const Text('📤 اشتراک‌گذاری (Share)'),
            onPressed: () async {
              Navigator.pop(ctx);
              try {
                if (!saveRes.savedPath.startsWith('content://') &&
                    await File(saveRes.savedPath).exists()) {
                  await Share.shareXFiles(
                    [XFile(saveRes.savedPath)],
                    subject: saveRes.fileName,
                  );
                } else {
                  await Share.shareXFiles(
                    [
                      XFile.fromData(
                        bytes,
                        name: saveRes.fileName,
                        mimeType: ExportStorageHelper.mimeTypeForExtension(fmt),
                      ),
                    ],
                    subject: saveRes.fileName,
                  );
                }
              } catch (e) {
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('خطا در اشتراک‌گذاری: $e'),
                      backgroundColor: Colors.red,
                    ),
                  );
                }
              }
            },
          ),
          FilledButton.icon(
            icon: const Icon(Icons.folder_open),
            label: const Text('📂 باز کردن فایل (Open)'),
            onPressed: () async {
              Navigator.pop(ctx);
              try {
                final opened = await ExportStorageHelper.openFileWithSystem(
                  saveRes.savedPath,
                  fmt,
                );
                if (!opened && mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('برنامه‌ای برای باز کردن فایل $fmt یافت نشد. مسیر: ${saveRes.displayPath}'),
                    ),
                  );
                }
              } catch (e) {
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('خطا در باز کردن فایل: $e'),
                      backgroundColor: Colors.red,
                    ),
                  );
                }
              }
            },
          ),
        ],
      ),
    );
  }

  /// Executes the export with live progress dialog, sanitized filenames,
  /// 3-step Android public save pipeline, and post-export Open/Share dialog.
  Future<void> _doExport(
    String fmt,
    String dir,
    String name,
    bool share,
  ) async {
    final progressNotifier = ValueNotifier<String>(
      fmt == 'pdf'
          ? 'در حال ساخت فایل PDF...'
          : 'در حال آماده‌سازی فایل ${fmt.toUpperCase()}...',
    );
    bool dialogOpen = false;
    setState(() => _exporting = true);
    if (mounted) {
      dialogOpen = true;
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => AlertDialog(
          backgroundColor: AppTheme.parchment,
          content: ValueListenableBuilder<String>(
            valueListenable: progressNotifier,
            builder: (_, msg, __) => Row(
              children: [
                const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2.5),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(
                    msg,
                    style: const TextStyle(color: Colors.black87, fontSize: 13),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    try {
      final bytes = await _generateExportBytes(
        fmt,
        dir,
        onProgress: (cur, total) {
          progressNotifier.value = 'در حال ساخت فایل PDF... صفحه $cur از $total';
        },
      );
      final cleanFileName = ExportStorageHelper.sanitizeExportFilename(name, fmt);

      if (dialogOpen && mounted && Navigator.canPop(context)) {
        Navigator.pop(context);
        dialogOpen = false;
      }

      if (share) {
        final tempDir = await getTemporaryDirectory();
        final tempFilePath = '${tempDir.path}/$cleanFileName';
        await File(tempFilePath).writeAsBytes(bytes, flush: true);
        await Share.shareXFiles([XFile(tempFilePath)], subject: cleanFileName);

        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('آماده اشتراک‌گذاری: $cleanFileName'),
            action: SnackBarAction(label: 'OK', onPressed: () {}),
          ),
        );
      } else {
        final customDir = ref.read(exportDirectoryProvider);
        final saveRes = await ExportStorageHelper.saveExportedBytes(
          bytes: bytes,
          rawName: name,
          ext: fmt,
          customDirectory: customDir,
        );

        if (!mounted) return;
        await _showPostExportDialog(saveRes, fmt, bytes);
      }
    } on ExportCancelledException catch (e) {
      if (dialogOpen && mounted && Navigator.canPop(context)) {
        Navigator.pop(context);
        dialogOpen = false;
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.message)),
      );
    } catch (e) {
      if (dialogOpen && mounted && Navigator.canPop(context)) {
        Navigator.pop(context);
        dialogOpen = false;
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('خطا در ذخیره فایل: $e'),
          backgroundColor: Colors.red,
        ),
      );
    } finally {
      progressNotifier.dispose();
      if (mounted) setState(() => _exporting = false);
    }
  }

  /// Builds the prominent "Export Translation" button shown at the top of
  /// the Result tab when translated content is available.
  Widget _buildExportButton() {
    return ElevatedButton.icon(
      onPressed: _exporting ? null : _showExportDialog,
      icon: _exporting
          ? const SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : const Icon(Icons.picture_as_pdf),
      label: _exporting
          ? const Text('Exporting...')
          : const Text('Export Translation'),
      style: ElevatedButton.styleFrom(
        backgroundColor: AppTheme.accent,
        foregroundColor: Colors.white,
        padding: const EdgeInsets.symmetric(vertical: 16),
        textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
      ),
    );
  }
}

// ── Sub-widgets ──

class _LanguageBar extends StatelessWidget {
  final String sourceLanguage;
  final String targetLanguage;
  final ValueChanged<String> onSourceChanged;
  final ValueChanged<String> onTargetChanged;
  final VoidCallback onSwap;

  const _LanguageBar({
    required this.sourceLanguage,
    required this.targetLanguage,
    required this.onSourceChanged,
    required this.onTargetChanged,
    required this.onSwap,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: AppTheme.parchment,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.leatherLight, width: 1),
      ),
      child: Row(
        children: [
          Expanded(
            child: _LanguageChiclet(
              language:
                  Languages.findByCode(sourceLanguage)?.name ?? sourceLanguage,
              onTap: () => _pickLanguage(context, isSource: true),
              icon: Icons.language,
            ),
          ),
          IconButton(
            icon: Icon(Icons.swap_horiz, color: AppTheme.accent),
            onPressed: onSwap,
          ),
          Expanded(
            child: _LanguageChiclet(
              language:
                  Languages.findByCode(targetLanguage)?.name ??
                  targetLanguage,
              onTap: () => _pickLanguage(context, isSource: false),
              icon: Icons.translate,
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _pickLanguage(BuildContext ctx, {required bool isSource}) async {
    final code = await showLanguagePicker(
      ctx,
      currentCode: isSource ? sourceLanguage : targetLanguage,
    );
    if (code != null) {
      if (isSource) onSourceChanged(code);
      else onTargetChanged(code);
    }
  }
}

class _LanguageChiclet extends StatelessWidget {
  final String language;
  final VoidCallback onTap;
  final IconData icon;

  const _LanguageChiclet({
    required this.language,
    required this.onTap,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppTheme.woodLight,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 16, color: AppTheme.accent),
              const SizedBox(width: 6),
              Text(
                language,
                style: AppTheme.bodyStyle(size: 13, color: AppTheme.textPrimary),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ImportZone extends StatelessWidget {
  final bool importing;
  final VoidCallback onImport;

  const _ImportZone({this.importing = false, required this.onImport});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(32),
      decoration: BoxDecoration(
        color: importing
            ? AppTheme.surfaceElevated.withOpacity(0.5)
            : AppTheme.parchment.withOpacity(0.3),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: importing
              ? AppTheme.accent.withOpacity(0.3)
              : AppTheme.border,
          width: 1,
          strokeAlign: BorderSide.strokeAlignInside,
        ),
      ),
      child: importing
          ? Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(
                  width: 40,
                  height: 40,
                  child: CircularProgressIndicator(strokeWidth: 3),
                ),
                const SizedBox(height: 16),
                Text(
                  'Importing document...',
                  style: AppTheme.bodyStyle(color: AppTheme.textSecondary),
                ),
              ],
            )
          : Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.file_upload_outlined,
                  size: 56,
                  color: AppTheme.accent.withOpacity(0.7),
                ),
                const SizedBox(height: 16),
                Text(
                  'Import a Document',
                  style: AppTheme.titleStyle(color: AppTheme.textPrimary),
                ),
                const SizedBox(height: 8),
                Text(
                  'PDF, EPUB, DOCX, TXT, MD, CBZ, ZIP, or Images',
                  style: AppTheme.captionStyle(color: AppTheme.textSecondary),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 20),
                ElevatedButton.icon(
                  onPressed: onImport,
                  icon: const Icon(Icons.upload_file),
                  label: const Text('Choose File'),
                ),
              ],
            ),
    );
  }
}

/// Shows imported file info with name and page count
class _ImportedFileDisplay extends StatelessWidget {
  final String fileName;
  final int pageCount;

  const _ImportedFileDisplay({
    required this.fileName,
    required this.pageCount,
  });

  @override
  Widget build(BuildContext context) {
    final extension = fileName.split('.').last.toUpperCase();
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.accent.withOpacity(0.5)),
      ),
      child: Row(
        children: [
          Icon(Icons.insert_drive_file, color: AppTheme.accent, size: 32),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  fileName,
                  style: AppTheme.titleStyle(color: AppTheme.textPrimary),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 4),
                Text(
                  '$extension • $pageCount pages',
                  style: AppTheme.captionStyle(color: AppTheme.textSecondary),
                ),
              ],
            ),
          ),
          Icon(Icons.check_circle, color: AppTheme.success, size: 24),
        ],
      ),
    );
  }
}

class _DocBlockRef {
  final int globalIndex;
  final int pageIndex;
  final int elementIndex;
  final TextBlock block;

  const _DocBlockRef({
    required this.globalIndex,
    required this.pageIndex,
    required this.elementIndex,
    required this.block,
  });
}
