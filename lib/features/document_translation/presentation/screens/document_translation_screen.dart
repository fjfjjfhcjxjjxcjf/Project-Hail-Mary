import '../../../../core/l10n/app_locale_controller.dart';
import 'package:http/http.dart' as http;
import '../../../../core/l10n/smart_matter_strings.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../../../core/data/languages.dart';
import '../../../../core/l10n/app_strings.dart';
import '../../../../core/providers/nav_shell_provider.dart';
import '../../../../core/services/export_storage_helper.dart';
import '../../../../core/services/simple_translation_engine.dart';
import '../../../../core/services/workspace_prefs_provider.dart';
import '../../../../core/widgets/language_picker.dart';
import '../../../document_import/data/parsers/docx_layout_parser.dart';
import '../../../document_import/data/parsers/epub_layout_parser.dart';
import '../../../document_import/data/parsers/pdf_layout_parser.dart';
import '../../../document_import/data/parsers/subtitle_parser.dart';
import '../../../document_import/data/parsers/txt_parser.dart';
import '../../../document_import/domain/entities/document_element.dart';
import '../../../document_import/domain/entities/layout_parser.dart';
import '../../../document_import/domain/services/layout_exporter.dart';
import '../../../settings/presentation/providers/settings_provider.dart';
import '../../../settings/presentation/screens/settings_screen.dart';
import '../../data/pdf_ocr_fallback_service.dart';
import '../../data/translation_memory_service.dart';
import '../providers/docs_translation_controller.dart';

/// Screen 2: Simple, Predictable Document & Subtitle Translation.
/// - Resumable Memory / Checkpoint banner at top (`ادامه ترجمه ذخیره‌شده`)
/// - Detached controller runs across minimize / screen-lock / tab switches
/// - Engine A (Google Free concurrency 3) | Engine B (4,200-char low-token AI batches + 429 backoff)
/// - Universal export: PDF (RTL + cover/plates), EPUB, DOCX, HTML, TXT, MD, SRT, VTT
class DocumentTranslationScreen extends ConsumerStatefulWidget {
  const DocumentTranslationScreen({super.key});

  @override
  ConsumerState<DocumentTranslationScreen> createState() =>
      _DocumentTranslationScreenState();
}

class _DocumentTranslationScreenState
    extends ConsumerState<DocumentTranslationScreen>
    with AutomaticKeepAliveClientMixin, WidgetsBindingObserver {
  AppStrings get s => ref.read(appStringsProvider);
  @override
  bool get wantKeepAlive => true;

  final _baseUrlCtrl = TextEditingController();
  final _apiKeyCtrl = TextEditingController();
  final _modelIdCtrl = TextEditingController();
  final _customPromptCtrl = TextEditingController();
  final _translatorNameCtrl = TextEditingController();
  final _channelHandleCtrl = TextEditingController();
  final _translatorFocus = FocusNode();
  final _channelFocus = FocusNode();
  final _startPageCtrl = TextEditingController(text: '1');
  final _endPageCtrl = TextEditingController(text: '1');

  bool _syncedControllers = false;
  bool _obscureKey = true;
  bool _showPromptField = false;
  bool _showBookCredits = false;
  bool _switchDialogOpen = false;
  Timer? _creditsSaveDebounce;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _translatorFocus.addListener(_onCreditFocusChange);
    _channelFocus.addListener(_onCreditFocusChange);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref
          .read(docsTranslationControllerProvider)
          .checkPendingNotificationAction();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      ref
          .read(docsTranslationControllerProvider)
          .checkPendingNotificationAction();
    }
  }

  void _onCreditFocusChange() {
    if (!_translatorFocus.hasFocus && !_channelFocus.hasFocus) {
      _flushCreditsToPrefs();
    }
  }

  void _scheduleCreditsSave() {
    _creditsSaveDebounce?.cancel();
    _creditsSaveDebounce = Timer(const Duration(milliseconds: 400), () {
      _flushCreditsToPrefs();
    });
  }

  Future<void> _flushCreditsToPrefs() async {
    _creditsSaveDebounce?.cancel();
    if (!mounted) return;
    final prefs = ref.read(workspacePrefsProvider);
    final tName = _translatorNameCtrl.text.trim();
    final cHandle = _channelHandleCtrl.text.trim();
    if (tName != prefs.docsTranslatorName ||
        cHandle != prefs.docsChannelHandle) {
      await ref.read(workspacePrefsProvider.notifier).setDocsBookCredits(
            translatorName: tName,
            channelHandle: cHandle,
          );
    }
  }

  @override
  void dispose() {
    // Intentionally DO NOT cancel DocsTranslationController here so background
    // translation keeps running smoothly across navigation or minimize.
    WidgetsBinding.instance.removeObserver(this);
    _creditsSaveDebounce?.cancel();
    _translatorFocus
      ..removeListener(_onCreditFocusChange)
      ..dispose();
    _channelFocus
      ..removeListener(_onCreditFocusChange)
      ..dispose();
    _baseUrlCtrl.dispose();
    _apiKeyCtrl.dispose();
    _modelIdCtrl.dispose();
    _customPromptCtrl.dispose();
    _translatorNameCtrl.dispose();
    _channelHandleCtrl.dispose();
    _startPageCtrl.dispose();
    _endPageCtrl.dispose();
    super.dispose();
  }

  void _syncControllersFromPrefs(WorkspacePrefsState prefs) {
    if (!_syncedControllers) {
      _syncedControllers = true;
      _baseUrlCtrl.text = prefs.docsBaseUrl;
      _apiKeyCtrl.text = prefs.docsApiKey;
      _modelIdCtrl.text = prefs.docsModelId;
      _customPromptCtrl.text = prefs.docsCustomPrompt;
      _translatorNameCtrl.text = prefs.docsTranslatorName;
      _channelHandleCtrl.text = prefs.docsChannelHandle;
    }
  }

  void _syncOnExternalPrefsChange(
    WorkspacePrefsState? prev,
    WorkspacePrefsState next,
  ) {
    if (_baseUrlCtrl.text.trim() != next.docsBaseUrl) {
      _baseUrlCtrl.text = next.docsBaseUrl;
    }
    if (_apiKeyCtrl.text.trim() != next.docsApiKey) {
      _apiKeyCtrl.text = next.docsApiKey;
    }
    if (_modelIdCtrl.text.trim() != next.docsModelId) {
      _modelIdCtrl.text = next.docsModelId;
    }
    if (_customPromptCtrl.text != next.docsCustomPrompt) {
      _customPromptCtrl.text = next.docsCustomPrompt;
    }
    if (!_translatorFocus.hasFocus &&
        _translatorNameCtrl.text.trim() != next.docsTranslatorName) {
      _translatorNameCtrl.text = next.docsTranslatorName;
    }
    if (!_channelFocus.hasFocus &&
        _channelHandleCtrl.text.trim() != next.docsChannelHandle) {
      _channelHandleCtrl.text = next.docsChannelHandle;
    }
  }

  String _formatElapsed(int totalSeconds) {
    final m = (totalSeconds ~/ 60).toString().padLeft(2, '0');
    final s = (totalSeconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  Future<void> _pickAndImportFile() async {
    final ctrl = ref.read(docsTranslationControllerProvider);
    if (ctrl.translating || ctrl.importing) return;
    ctrl.setImporting(true, status: 'Opening and analyzing file...');

    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: const [
          'pdf',
          'epub',
          'docx',
          'txt',
          'md',
          'srt',
          'vtt',
        ],
      );
      if (result == null || result.files.isEmpty) {
        ctrl.setImporting(false, status: null);
        return;
      }

      final file = result.files.first;
      final path = file.path;
      if (path == null || path.isEmpty) {
        throw Exception('Selected file path is not readable.');
      }

      final ext = file.name.toLowerCase().split('.').last;

      if (ext == 'srt' || ext == 'vtt') {
        final rawBytes = await File(path).readAsBytes();
        final decoded = SubtitleParser.decodeBytesUtf8OrLatin1(rawBytes);
        final cues = SubtitleParser.parse(decoded, ext: ext);
        if (cues.isEmpty) {
          throw Exception(
            'No valid subtitles found in ${ext.toUpperCase()} file.',
          );
        }

        const cuesPerVirtualPage = 40;
        final pages = <PageLayout>[];
        for (int i = 0; i < cues.length; i += cuesPerVirtualPage) {
          final slice = cues.sublist(
            i,
            math.min(i + cuesPerVirtualPage, cues.length),
          );
          final elements = slice
              .map(
                (c) => DocumentElement.textBlock(
                  text: c.text,
                  orig: c.text,
                  fontSize: 12,
                  selfRef: '#$ext/${c.index}',
                  readingOrder: c.index,
                ),
              )
              .toList();
          pages.add(
            PageLayout(
              pageNumber: pages.length + 1,
              elements: elements,
              pageWidth: 612,
              pageHeight: 792,
            ),
          );
        }

        final layout = DocumentLayout(
          pages: pages,
          title: file.name.replaceAll(RegExp(r'\.[^.]+$'), ''),
          sourceFormat: ext,
        );
        ctrl.applyLoadedDocument(
          uiLang: ref.read(appLocaleControllerProvider).languageCode,
          loadedFileName: file.name,
          ext: ext,
          layout: layout,
          loadedSubtitleCues: cues,
        );
        _startPageCtrl.text = '1';
        _endPageCtrl.text = '${ctrl.rangeEnd}';
        return;
      }

      final LayoutParser? parser = switch (ext) {
        'pdf' => PdfLayoutParser(),
        'epub' => EpubLayoutParser(),
        'docx' => DocxLayoutParser(),
        'txt' || 'md' || 'markdown' => TxtLayoutParser(),
        _ => null,
      };
      if (parser == null) {
        throw Exception(
          'Format .$ext is not supported. Allowed: PDF, EPUB, DOCX, TXT, MD, SRT, VTT',
        );
      }

      final parsedLayout = await parser.parseLayout(path);
      final layout = ext == 'pdf'
          ? PdfOcrFallbackService.ensurePagesForTotal(parsedLayout)
          : parsedLayout;
      if (layout.pages.isEmpty) {
        throw Exception('Selected file has no pages or text.');
      }

      ctrl.applyLoadedDocument(
          uiLang: ref.read(appLocaleControllerProvider).languageCode,
        loadedFileName: file.name,
        ext: ext,
        layout: layout,
        loadedSubtitleCues: <SubtitleCue>[],
        loadedFilePath: path,
      );
      if (ext == 'pdf' &&
          PdfOcrFallbackService.countLayoutReadableChars(layout) <
              PdfOcrFallbackService.defaultMinReadableChars) {
        await ctrl.tryOcrOnImportIfNeeded(
          prefs: ref.read(workspacePrefsProvider),
          activeDocsBaseUrl: _baseUrlCtrl.text.trim(),
          activeDocsApiKey: _apiKeyCtrl.text.trim(),
          activeDocsModelId: _modelIdCtrl.text.trim(),
        );
      }
      _startPageCtrl.text = '1';
      _endPageCtrl.text = '${ctrl.rangeEnd}';
    } catch (e) {
      ctrl.setImportError(e.toString().replaceFirst('Exception: ', ''));
    }
  }

  Future<void> _openSavedFile(ExportSaveResult saveRes, String fmt) async {
    try {
      await ExportStorageHelper.openFileWithSystem(saveRes.savedPath, fmt);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error opening file: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  Future<void> _exportFile(String fmt, {bool shareOnly = false}) async {
    final ctrl = ref.read(docsTranslationControllerProvider);
    final layout = ctrl.translatedLayout;
    if (layout == null || ctrl.exporting) return;

    final prefs = ref.read(workspacePrefsProvider);
    final isRtl = Languages.isRtlCode(prefs.docsTargetLang);
    final rawBase = (ctrl.fileName ?? 'translation').replaceAll(
      RegExp(r'\.[^.]+$'),
      '',
    );
    final uiStrings = ref.read(appStringsProvider);

    ctrl.setExporting(true, status: uiStrings.exportBuildingStatus(fmt));

    try {
      final blocks = layout.pages
          .expand((p) => p.elements)
          .whereType<TextBlock>()
          .map((e) => e.text
              .replaceAll(
                RegExp(
                  r'\[\[\s*IMAGE[_\-\s]*[0-9۰-۹٠-٩]+\s*\]\]',
                  caseSensitive: false,
                ),
                '',
              )
              .trim())
          .where((t) => t.isNotEmpty)
          .toList();

      await _flushCreditsToPrefs();
      final frontMatter = ctrl.resolveFrontMatterForExport(
        targetLang: prefs.docsTargetLang,
        translatorName: _translatorNameCtrl.text.trim(),
        channelHandle: _channelHandleCtrl.text.trim(),
        includeTranslatorNote: prefs.docsIncludeTranslatorNote,
      );

      late Uint8List bytes;
      if (fmt == 'pdf') {
        final bm = ctrl.generatedBackMatter;
        final backMatterParts = <String>[];
        if (bm != null) {
          if (bm.literaryAnalysis != null && bm.literaryAnalysis!.trim().isNotEmpty) {
            final cleanAnalysis = bm.literaryAnalysis!.trim();
            backMatterParts.add('## ${isRtl ? "تحلیل ادبی" : "Literary Analysis"}\n$cleanAnalysis');
          }
          if (false && bm.glossary != null && bm.glossary!.trim().isNotEmpty) {
            final cleanGlossary = bm.glossary!.trim();
            backMatterParts.add('## ${isRtl ? "واژه‌نامه" : "Glossary"}\n$cleanGlossary');
          }
        }
        final backMatterText = backMatterParts.isEmpty ? null : backMatterParts.join('\n\n');
        bytes = await LayoutExporter.exportPdfBytes(
          layout: layout,
          direction: isRtl ? 'rtl' : 'ltr',
          frontMatter: frontMatter,
          backMatterText: backMatterText,
        );
      } else if (fmt == 'epub') {
        bytes = await LayoutExporter.exportEpubBytes(
          layout: layout,
          frontMatter: frontMatter,
        );
      } else if (fmt == 'docx') {
        bytes = await LayoutExporter.exportDocxBytes(
          layout: layout,
          direction: isRtl ? 'rtl' : 'ltr',
          frontMatter: frontMatter,
        );
      } else if (fmt == 'html') {
        final html = LayoutExporter.toHtml(
          layout,
          frontMatter: frontMatter,
        );
        bytes = Uint8List.fromList(utf8.encode(html));
      } else if (fmt == 'txt') {
        final text = LayoutExporter.toPlainText(
          layout,
          direction: isRtl ? 'rtl' : 'ltr',
          frontMatter: frontMatter,
        );
        final content = isRtl && !text.startsWith('\u200F') ? '\u200F$text' : text;
        bytes = Uint8List.fromList(utf8.encode(content));
      } else if (fmt == 'md') {
        final md = LayoutExporter.toMarkdown(
          layout,
          frontMatter: frontMatter,
        );
        bytes = Uint8List.fromList(utf8.encode(md));
      } else if (fmt == 'srt') {
        final srtContent = SubtitleParser.formatSrt(
          ctrl.activeSubtitleCues,
          fallbackBlocks: blocks,
          targetLang: prefs.docsTargetLang,
        );
        bytes = Uint8List.fromList(utf8.encode(srtContent));
      } else if (fmt == 'vtt') {
        final vttContent = SubtitleParser.formatVtt(
          ctrl.activeSubtitleCues,
          fallbackBlocks: blocks,
          targetLang: prefs.docsTargetLang,
        );
        bytes = Uint8List.fromList(utf8.encode(vttContent));
      } else {
        throw Exception('Invalid format: $fmt');
      }

      if (shareOnly) {
        final tempDir = await getTemporaryDirectory();
        final cleanName =
            ExportStorageHelper.sanitizeExportFilename(rawBase, fmt);
        final outFile = File('${tempDir.path}/$cleanName');
        await outFile.writeAsBytes(bytes, flush: true);
        await Share.shareXFiles([XFile(outFile.path)], subject: cleanName);
        ctrl.setExporting(false, status: 'File ready to share.');
        return;
      }

      final customDir = ref.read(exportDirectoryProvider);
      final saveRes = await ExportStorageHelper.saveExportedBytes(
        bytes: bytes,
        rawName: rawBase,
        ext: fmt,
        customDirectory: customDir,
      );

      ctrl.setExportSuccess(saveRes, fmt);
      if (!mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(
        SnackBar(
          duration: const Duration(seconds: 7),
          content: Text(
            '✅ File saved:\n${saveRes.displayPath}',
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
          ),
          action: SnackBarAction(
            label: s.actionOpen,
            onPressed: () => _openSavedFile(saveRes, fmt),
          ),
        ),
      );
    } on ExportCancelledException catch (e) {
      ctrl.setExporting(false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.message)),
        );
      }
    } catch (e) {
      ctrl.setExporting(false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error building or saving output: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    ref.listen<WorkspacePrefsState>(
      workspacePrefsProvider,
      _syncOnExternalPrefsChange,
    );
    final prefs = ref.watch(workspacePrefsProvider);
    final ctrl = ref.watch(docsTranslationControllerProvider);
    _syncControllersFromPrefs(prefs);

    if (ctrl.switchModelRequested && !_switchDialogOpen) {
      _switchDialogOpen = true;
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        if (!mounted) {
          _switchDialogOpen = false;
          return;
        }
        ref.read(navigationIndexProvider.notifier).setState(0);
        ctrl.clearSwitchModelRequest();
        await _openQuickSwitchModelDialog(prefs, ctrl);
        _switchDialogOpen = false;
      });
    }

    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final s = ref.watch(appStringsProvider);
    final isAi = prefs.docsEngine == DocsEngineMode.aiApi;

    return Scaffold(
      appBar: AppBar(
        title: Text(s.docsScreenTitle),
        actions: [
          if (ctrl.originalLayout != null)
            IconButton(
              icon: const Icon(Icons.refresh_rounded),
              tooltip: s.newDocumentTooltip,
              onPressed: ctrl.translating ? null : ctrl.resetDocument,
            ),
          IconButton(
            icon: const Icon(Icons.settings_outlined),
            tooltip: s.settingsTooltip,
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => const SettingsScreen()),
              );
            },
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // 0. Saved Translation Memory Resume Card (if resumable checkpoints exist)
            if (!ctrl.translating && ctrl.savedCheckpoints.isNotEmpty) ...[
              _buildSavedMemoryBanner(ctrl, prefs, theme, colors, s),
              const SizedBox(height: 12),
            ],

            // 1. Inline Engine Toggle
            _buildEngineToggleCard(prefs, ctrl, isAi, theme, colors, s),
            const SizedBox(height: 12),

            // 2. Language Selection Bar
            _buildLanguageCard(prefs, ctrl, s),
            const SizedBox(height: 12),

            // 2b. Optional Book Metadata / Credits (blank by default, zero keyboard lag)
            _buildOptionalBookCreditsCard(prefs, ctrl, theme, colors, s),
            Builder(
              builder: (context) {
                final settings = ref.watch(settingsProvider);
                final ms = SmartMatterStrings.of(s.languageCode);
                final selectedSecondaryProvider = SimpleProviderType.values.firstWhere(
                  (p) => p.name == settings.secondaryProviderType,
                  orElse: () => SimpleProviderType.values.first,
                );
                String defaultBaseUrlFor(SimpleProviderType p) {
                  switch (p.name.toLowerCase()) {
                    case 'gemini':
                    case 'google':
                      return 'https://generativelanguage.googleapis.com/v1beta/openai';
                    case 'openrouter':
                      return 'https://openrouter.ai/api/v1';
                    case 'openai':
                      return 'https://api.openai.com/v1';
                    case 'groq':
                      return 'https://api.groq.com/openai/v1';
                    case 'deepseek':
                      return 'https://api.deepseek.com/v1';
                    case 'together':
                      return 'https://api.together.xyz/v1';
                    case 'huggingface':
                      return 'https://router.huggingface.co/v1';
                    default:
                      return '';
                  }
                }
                final effectiveBaseUrl = settings.secondaryBaseUrl.isNotEmpty
                    ? settings.secondaryBaseUrl
                    : defaultBaseUrlFor(selectedSecondaryProvider);
                return Card(
                  margin: const EdgeInsets.symmetric(vertical: 8),
                  clipBehavior: Clip.antiAlias,
                  child: ExpansionTile(
                    initiallyExpanded: false,
                    leading: const Icon(Icons.auto_awesome_outlined),
                    title: Text(
                      ms.secondaryKeyTitle,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                    expandedCrossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        ms.secondaryKeyDesc,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 12),
                      DropdownButtonFormField<SimpleProviderType>(
                        value: selectedSecondaryProvider,
                        isExpanded: true,
                        decoration: InputDecoration(
                          labelText: s.providerLabel,
                          border: const OutlineInputBorder(),
                          isDense: true,
                        ),
                        items: SimpleProviderType.values
                            .map(
                              (p) => DropdownMenuItem(
                                value: p,
                                child: Text(p.displayName, overflow: TextOverflow.ellipsis),
                              ),
                            )
                            .toList(),
                        onChanged: (p) {
                          if (p != null) {
                            final notifier = ref.read(settingsProvider.notifier);
                            notifier.updateSecondaryProviderType(p.name);
                            notifier.updateSecondaryBaseUrl(defaultBaseUrlFor(p));
                          }
                        },
                      ),
                      const SizedBox(height: 10),
                      TextFormField(
                        initialValue: settings.secondaryApiKey,
                        obscureText: true,
                        decoration: const InputDecoration(
                          labelText: 'API Key',
                          border: OutlineInputBorder(),
                          isDense: true,
                          prefixIcon: Icon(Icons.key_rounded, size: 18),
                        ),
                        onChanged: (val) => ref
                            .read(settingsProvider.notifier)
                            .updateSecondaryApiKey(val.trim()),
                      ),
                      const SizedBox(height: 10),
                      TextFormField(
                        key: ValueKey('sec_model_${settings.secondaryModelId}'),
                        initialValue: settings.secondaryModelId,
                        decoration: const InputDecoration(
                          labelText: 'Model ID',
                          border: OutlineInputBorder(),
                          isDense: true,
                          prefixIcon: Icon(Icons.memory_rounded, size: 18),
                        ),
                        onChanged: (val) => ref
                            .read(settingsProvider.notifier)
                            .updateSecondaryModelId(val.trim()),
                      ),
                      const SizedBox(height: 10),
                      TextFormField(
                        key: ValueKey('sec_url_${selectedSecondaryProvider.name}'),
                        initialValue: effectiveBaseUrl,
                        decoration: const InputDecoration(
                          labelText: 'Base URL',
                          border: OutlineInputBorder(),
                          isDense: true,
                          prefixIcon: Icon(Icons.link_rounded, size: 18),
                        ),
                        onChanged: (val) => ref
                            .read(settingsProvider.notifier)
                            .updateSecondaryBaseUrl(val.trim()),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: FilledButton.tonalIcon(
                              icon: const Icon(Icons.search_rounded, size: 18),
                              label: Text(
                                s.findFreeModelsBtn,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              onPressed: () async {
                                final key = settings.secondaryApiKey.trim();
                                final base = effectiveBaseUrl.trim().replaceAll(RegExp(r'/+$'), '');
                                if (key.isEmpty || base.isEmpty) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(content: Text('API Key & Base URL required')),
                                  );
                                  return;
                                }
                                try {
                                  final uri = Uri.parse(
                                    base.contains('generativelanguage.googleapis.com') && !base.contains('/openai')
                                        ? '$base/models?key=$key'
                                        : '$base/models',
                                  );
                                  final res = await http.get(
                                    uri,
                                    headers: base.contains('generativelanguage.googleapis.com') && !base.contains('/openai')
                                        ? {}
                                        : {'Authorization': 'Bearer $key'},
                                  ).timeout(const Duration(seconds: 15));
                                  if (res.statusCode != 200) {
                                    if (context.mounted) {
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        SnackBar(content: Text('HTTP ${res.statusCode}: Failed to fetch models')),
                                      );
                                    }
                                    return;
                                  }
                                  final body = jsonDecode(res.body);
                                  final List<String> models = [];
                                  if (body is Map && body['data'] is List) {
                                    for (final m in body['data']) {
                                      if (m is Map && m['id'] != null) models.add(m['id'].toString());
                                    }
                                  } else if (body is Map && body['models'] is List) {
                                    for (final m in body['models']) {
                                      if (m is Map && m['name'] != null) {
                                        models.add(m['name'].toString().replaceFirst('models/', ''));
                                      }
                                    }
                                  }
                                  if (!context.mounted) return;
                                  if (models.isEmpty) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(content: Text('No models returned')),
                                    );
                                    return;
                                  }
                                  final picked = await showModalBottomSheet<String>(
                                    context: context,
                                    isScrollControlled: true,
                                    builder: (ctx) => DraggableScrollableSheet(
                                      expand: false,
                                      initialChildSize: 0.6,
                                      maxChildSize: 0.9,
                                      builder: (_, sc) => Column(
                                        children: [
                                          Padding(
                                            padding: const EdgeInsets.all(14),
                                            child: Text(
                                              '${s.findFreeModelsBtn} (${models.length})',
                                              style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold),
                                            ),
                                          ),
                                          const Divider(height: 1),
                                          Expanded(
                                            child: ListView.builder(
                                              controller: sc,
                                              itemCount: models.length,
                                              itemBuilder: (_, idx) => ListTile(
                                                dense: true,
                                                title: Text(models[idx]),
                                                onTap: () => Navigator.pop(ctx, models[idx]),
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  );
                                  if (picked != null && picked.isNotEmpty) {
                                    await ref.read(settingsProvider.notifier).updateSecondaryModelId(picked);
                                  }
                                } catch (e) {
                                  if (context.mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(content: Text('Error: $e')),
                                    );
                                  }
                                }
                              },
                            ),
                          ),
                          const SizedBox(width: 8),
                          OutlinedButton.icon(
                            icon: const Icon(Icons.health_and_safety_outlined, size: 18),
                            label: const Text('Test'),
                            onPressed: () async {
                              final key = settings.secondaryApiKey.trim();
                              final base = effectiveBaseUrl.trim().replaceAll(RegExp(r'/+$'), '');
                              if (key.isEmpty || base.isEmpty) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(content: Text('API Key & Base URL required')),
                                );
                                return;
                              }
                              try {
                                final uri = Uri.parse(
                                  base.contains('generativelanguage.googleapis.com') && !base.contains('/openai')
                                      ? '$base/models?key=$key'
                                      : '$base/models',
                                );
                                final res = await http.get(
                                  uri,
                                  headers: base.contains('generativelanguage.googleapis.com') && !base.contains('/openai')
                                      ? {}
                                      : {'Authorization': 'Bearer $key'},
                                ).timeout(const Duration(seconds: 12));
                                if (!context.mounted) return;
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    backgroundColor: res.statusCode == 200 ? Colors.green.shade700 : Colors.red.shade700,
                                    content: Text(
                                      res.statusCode == 200
                                          ? '✅ Key OK (HTTP 200)'
                                          : '❌ Failed (HTTP ${res.statusCode})',
                                    ),
                                  ),
                                );
                              } catch (e) {
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      backgroundColor: Colors.red.shade700,
                                      content: Text('❌ Error: $e'),
                                    ),
                                  );
                                }
                              }
                            },
                          ),
                        ],
                      ),
                      const Divider(height: 24),
                      Text(
                        ms.extrasSectionTitle,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(ms.includeTranslatorNoteLabel),
                        value: settings.includeTranslatorNote,
                        onChanged: (v) {
                          ref.read(settingsProvider.notifier).toggleIncludeTranslatorNote(v);
                        },
                      ),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(ms.includeLiteraryAnalysisLabel),
                        value: settings.includeLiteraryAnalysis,
                        onChanged: (v) => ref
                            .read(settingsProvider.notifier)
                            .toggleIncludeLiteraryAnalysis(v),
                      ),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(ms.includeGlossaryLabel),
                        value: settings.includeGlossary,
                        onChanged: (v) => ref
                            .read(settingsProvider.notifier)
                            .toggleIncludeGlossary(v),
                      ),
                    ],
                  ),
                );
              },
            ),
            const SizedBox(height: 12),

            // 3. File Import & Optional Page Range
            _buildImportCard(ctrl, theme, colors, s),
            const SizedBox(height: 14),

            // 4. Start / Progress / Error / Resume Controls
            _buildActionAndProgressSection(ctrl, prefs, theme, colors, s),

            // 5. Export Section (PDF RTL, EPUB, DOCX, HTML, TXT, MD, SRT, VTT)
            if (ctrl.translatedLayout != null && !ctrl.translating) ...[
              const SizedBox(height: 14),
              _buildExportCard(ctrl, prefs, theme, colors, s),
            ],

            // 6. Live Translation Preview
            if (ctrl.livePreviewBlocks.isNotEmpty) ...[
              const SizedBox(height: 14),
              _buildLivePreviewCard(ctrl, prefs, theme, colors, s),
            ],
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }

  Widget _buildSavedMemoryBanner(
    DocsTranslationController ctrl,
    WorkspacePrefsState prefs,
    ThemeData theme,
    ColorScheme colors,
    AppStrings s,
  ) {
    final checkpoints = ctrl.savedCheckpoints.take(3).toList();
    return Card(
      color: colors.primaryContainer.withOpacity(0.28),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: colors.primary.withOpacity(0.35)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(Icons.history_rounded, size: 19, color: colors.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    s.resumeSavedTitle,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 13.5,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            for (int i = 0; i < checkpoints.length; i++) ...[
              if (i > 0) const Divider(height: 16),
              _buildCheckpointRow(ctrl, prefs, checkpoints[i], theme, colors),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildCheckpointRow(
    DocsTranslationController ctrl,
    WorkspacePrefsState prefs,
    TranslationCheckpoint cp,
    ThemeData theme,
    ColorScheme colors,
  ) {
    final pct = (cp.progress * 100).round();
    final isQuota = cp.status == TranslationCheckpointStatus.pausedQuota;
    final badgeText = isQuota ? s.quotaReachedBadge : '$pct%';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                cp.sourceFilename,
                style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: isQuota
                    ? Colors.orange.withOpacity(0.18)
                    : colors.primary.withOpacity(0.14),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                badgeText,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: isQuota ? Colors.orange.shade800 : colors.primary,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          'Progress: ${cp.completedBlocks}/${cp.totalBlocks} blocks • ${cp.modelId.isNotEmpty ? cp.modelId : 'Google Free'}',
          style: theme.textTheme.bodySmall?.copyWith(
            color: colors.onSurfaceVariant,
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
            value: cp.progress,
            minHeight: 5,
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: FilledButton.tonalIcon(
                onPressed: ctrl.translating
                    ? null
                    : () => ctrl.resumeFromSavedCheckpoint(
                          checkpoint: cp,
                          prefs: prefs,
                          baseUrl: _baseUrlCtrl.text.trim(),
                          apiKey: _apiKeyCtrl.text.trim(),
                          modelId: _modelIdCtrl.text.trim(),
                          customPrompt: _customPromptCtrl.text.trim(),
                          translatorName: _translatorNameCtrl.text.trim(),
                          channelHandle: _channelHandleCtrl.text.trim(),
                          includeTranslatorNote:
                              prefs.docsIncludeTranslatorNote,
                        ),
                icon: const Icon(Icons.play_arrow_rounded, size: 17),
                label: Text(s.actionResume, style: TextStyle(fontSize: 12.5)),
              ),
            ),
            const SizedBox(width: 8),
            OutlinedButton.icon(
              onPressed: () => ctrl.deleteSavedCheckpoint(cp.jobId),
              icon: const Icon(Icons.delete_outline_rounded, size: 17),
              label: Text(s.actionDelete, style: TextStyle(fontSize: 12.5)),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildEngineToggleCard(
    WorkspacePrefsState prefs,
    DocsTranslationController ctrl,
    bool isAi,
    ThemeData theme,
    ColorScheme colors,
    AppStrings s,
  ) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              s.translationEngineTitle,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 10),
            SegmentedButton<DocsEngineMode>(
              segments: [
                ButtonSegment<DocsEngineMode>(
                  value: DocsEngineMode.googleFree,
                  label: Text(
                    s.googleTranslateFree,
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
                ButtonSegment<DocsEngineMode>(
                  value: DocsEngineMode.aiApi,
                  label: Text(
                    s.aiApiKeyMode,
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
              ],
              selected: {prefs.docsEngine},
              onSelectionChanged: ctrl.translating
                  ? null
                  : (sel) {
                      ref
                          .read(workspacePrefsProvider.notifier)
                          .setDocsEngine(sel.first);
                    },
            ),
            if (isAi) ...[
              const SizedBox(height: 14),
              DropdownButtonFormField<SimpleProviderType>(
                value: prefs.docsProvider,
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: s.providerLabel,
                  isDense: true,
                ),
                items: SimpleProviderType.values
                    .map(
                      (p) => DropdownMenuItem(
                        value: p,
                        child: Text(
                          p.displayName,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    )
                    .toList(),
                onChanged: ctrl.translating
                    ? null
                    : (v) {
                        if (v != null) {
                          ref
                              .read(workspacePrefsProvider.notifier)
                              .setDocsProvider(v);
                        }
                      },
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _apiKeyCtrl,
                enabled: !ctrl.translating,
                obscureText: _obscureKey,
                decoration: InputDecoration(
                  labelText: 'API Key',
                  hintText: prefs.docsProvider.keyHint,
                  isDense: true,
                  prefixIcon: const Icon(Icons.key_outlined, size: 18),
                  suffixIcon: IconButton(
                    icon: Icon(
                      _obscureKey
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                      size: 18,
                    ),
                    onPressed: () => setState(() => _obscureKey = !_obscureKey),
                  ),
                ),
                onChanged: (v) => ref
                    .read(workspacePrefsProvider.notifier)
                    .setDocsApiKey(v.trim()),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _modelIdCtrl,
                      enabled: !ctrl.translating,
                      decoration: const InputDecoration(
                        labelText: 'Model ID',
                        hintText: 'Model ID or pick from Free Models tab',
                        isDense: true,
                      ),
                      onChanged: (v) => ref
                          .read(workspacePrefsProvider.notifier)
                          .setDocsModelId(v.trim()),
                    ),
                  ),
                  const SizedBox(width: 8),
                  TextButton.icon(
                    onPressed: ctrl.translating
                        ? null
                        : () =>
                            ref.read(navigationIndexProvider.notifier).setState(2),
                    icon: const Icon(Icons.search, size: 16),
                    label: Text(s.modelsBtn, style: const TextStyle(fontSize: 12)),
                  ),
                ],
              ),
              if (prefs.docsProvider == SimpleProviderType.custom ||
                  _baseUrlCtrl.text.trim() !=
                      prefs.docsProvider.defaultBaseUrl) ...[
                const SizedBox(height: 10),
                TextField(
                  controller: _baseUrlCtrl,
                  enabled: !ctrl.translating,
                  decoration: InputDecoration(
                    labelText: 'Base URL',
                    hintText: prefs.docsProvider.defaultBaseUrl,
                    isDense: true,
                  ),
                  onChanged: (v) => ref
                      .read(workspacePrefsProvider.notifier)
                      .setDocsBaseUrl(v.trim()),
                ),
              ],
              const SizedBox(height: 6),
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: TextButton.icon(
                  onPressed: () =>
                      setState(() => _showPromptField = !_showPromptField),
                  icon: Icon(
                    _showPromptField
                        ? Icons.keyboard_arrow_up
                        : Icons.keyboard_arrow_down,
                    size: 16,
                  ),
                  label: Text(
                    s.customPromptToggle,
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
              ),
              if (_showPromptField)
                TextField(
                  controller: _customPromptCtrl,
                  enabled: !ctrl.translating,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    hintText: 'Example: Natural, literary tone...',
                    isDense: true,
                  ),
                  onChanged: (v) => ref
                      .read(workspacePrefsProvider.notifier)
                      .setDocsCustomPrompt(v),
                ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildLanguageCard(
    WorkspacePrefsState prefs,
    DocsTranslationController ctrl,
    AppStrings s,
  ) {
    final srcName =
        Languages.findByCode(prefs.docsSourceLang)?.name ?? prefs.docsSourceLang;
    final tgtName =
        Languages.findByCode(prefs.docsTargetLang)?.name ?? prefs.docsTargetLang;

    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Row(
          children: [
            Expanded(
              child: InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: ctrl.translating
                    ? null
                    : () async {
                        final code = await showLanguagePicker(
                          context,
                          currentCode: prefs.docsSourceLang,
                        );
                        if (code != null) {
                          ref
                              .read(workspacePrefsProvider.notifier)
                              .setDocsLanguages(code, prefs.docsTargetLang);
                        }
                      },
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(s.sourceLangLabel, style: const TextStyle(fontSize: 10)),
                      Text(
                        srcName,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
              ),
            ),
            IconButton(
              icon: const Icon(Icons.swap_horiz_rounded),
              onPressed: ctrl.translating
                  ? null
                  : () {
                      final nextSrc = prefs.docsTargetLang;
                      final nextTgt = prefs.docsSourceLang == 'auto'
                          ? 'en'
                          : prefs.docsSourceLang;
                      ref
                          .read(workspacePrefsProvider.notifier)
                          .setDocsLanguages(nextSrc, nextTgt);
                    },
            ),
            Expanded(
              child: InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: ctrl.translating
                    ? null
                    : () async {
                        final code = await showLanguagePicker(
                          context,
                          currentCode: prefs.docsTargetLang,
                        );
                        if (code != null) {
                          ref
                              .read(workspacePrefsProvider.notifier)
                              .setDocsLanguages(prefs.docsSourceLang, code);
                        }
                      },
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(s.targetLangLabel, style: const TextStyle(fontSize: 10)),
                      Text(
                        tgtName,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openQuickSwitchModelDialog(
    WorkspacePrefsState prefs,
    DocsTranslationController ctrl,
  ) async {
    final modelInputCtrl = TextEditingController(text: _modelIdCtrl.text.trim());
    try {
      final result = await showDialog<String>(
        context: context,
        builder: (ctx) {
          return AlertDialog(
            title: const Text(
              'Switch Model & Resume',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (ctrl.errorMessage != null &&
                      ctrl.errorMessage!.trim().isNotEmpty) ...[
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: Colors.orange.withOpacity(0.12),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        ctrl.errorMessage!,
                        style: const TextStyle(fontSize: 11.5),
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(height: 10),
                  ],
                  TextField(
                    controller: modelInputCtrl,
                    decoration: const InputDecoration(
                      labelText: 'New Model ID',
                      hintText: 'e.g. gemini-2.5-flash or pick from Free Models',
                      isDense: true,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton.icon(
                      onPressed: () {
                        Navigator.of(ctx).pop('__PICK_FREE__');
                      },
                      icon: const Icon(Icons.auto_awesome, size: 16),
                      label: const Text(
                        'Pick from Free Models',
                        style: TextStyle(fontSize: 12),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(null),
                child: Text(s.actionCancel),
              ),
              FilledButton.icon(
                onPressed: () =>
                    Navigator.of(ctx).pop(modelInputCtrl.text.trim()),
                icon: const Icon(Icons.play_arrow_rounded, size: 18),
                label: const Text('Save & Resume'),
              ),
            ],
          );
        },
      );

      if (!mounted || result == null) return;
      if (result == '__PICK_FREE__') {
        await ref
            .read(workspacePrefsProvider.notifier)
            .setDocsEngine(DocsEngineMode.aiApi);
        ref.read(navigationIndexProvider.notifier).setState(2);
        return;
      }
      if (result.isEmpty) return;

      _modelIdCtrl.text = result;
      await ref
          .read(workspacePrefsProvider.notifier)
          .setDocsEngine(DocsEngineMode.aiApi);
      await ref.read(workspacePrefsProvider.notifier).setDocsModelId(result);
      final latestPrefs = ref.read(workspacePrefsProvider);
      await ctrl.applyNewModelAndResume(
        prefs: latestPrefs,
        baseUrl: _baseUrlCtrl.text.trim(),
        apiKey: _apiKeyCtrl.text.trim(),
        newModelId: result,
        customPrompt: _customPromptCtrl.text.trim(),
        translatorName: _translatorNameCtrl.text.trim(),
        channelHandle: _channelHandleCtrl.text.trim(),
        includeTranslatorNote: latestPrefs.docsIncludeTranslatorNote,
      );
    } finally {
      modelInputCtrl.dispose();
    }
  }

  Widget _buildOptionalBookCreditsCard(
    WorkspacePrefsState prefs,
    DocsTranslationController ctrl,
    ThemeData theme,
    ColorScheme colors,
    AppStrings s,
  ) {
    final bool hasCustomValues = _translatorNameCtrl.text.trim().isNotEmpty ||
        _channelHandleCtrl.text.trim().isNotEmpty ||
        prefs.docsIncludeTranslatorNote;
    return RepaintBoundary(
      child: Card(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: () =>
                    setState(() => _showBookCredits = !_showBookCredits),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 2),
                  child: Row(
                    children: [
                      Icon(
                        Icons.menu_book_outlined,
                        size: 18,
                        color: colors.primary,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          s.bookCreditsTitle,
                          style: const TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 13,
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: hasCustomValues
                              ? colors.primary.withOpacity(0.14)
                              : colors.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          hasCustomValues ? s.activeBadge : s.optionalBadge,
                          style: TextStyle(
                            fontSize: 10.5,
                            color: hasCustomValues
                                ? colors.primary
                                : colors.onSurfaceVariant,
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                      Icon(
                        _showBookCredits
                            ? Icons.keyboard_arrow_up
                            : Icons.keyboard_arrow_down,
                        size: 20,
                        color: colors.onSurfaceVariant,
                      ),
                    ],
                  ),
                ),
              ),
              if (_showBookCredits) ...[
                const SizedBox(height: 6),
                Text(
                  s.bookCreditsDesc,
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontSize: 11,
                    color: colors.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _translatorNameCtrl,
                  focusNode: _translatorFocus,
                  enabled: !ctrl.translating,
                  textInputAction: TextInputAction.next,
                  decoration: InputDecoration(
                    labelText: s.translatorNameLabel,
                    hintText: 'Blank by default',
                    isDense: true,
                    prefixIcon: Icon(Icons.person_outline, size: 18),
                  ),
                  onChanged: (_) => _scheduleCreditsSave(),
                  onEditingComplete: _flushCreditsToPrefs,
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _channelHandleCtrl,
                  focusNode: _channelFocus,
                  enabled: !ctrl.translating,
                  textInputAction: TextInputAction.done,
                  decoration: InputDecoration(
                    labelText: s.channelWebsiteLabel,
                    hintText: 'e.g. website URL or handle',
                    isDense: true,
                    prefixIcon: Icon(Icons.link_outlined, size: 18),
                  ),
                  onChanged: (_) => _scheduleCreditsSave(),
                  onEditingComplete: _flushCreditsToPrefs,
                ),
                const SizedBox(height: 4),
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  title: Text(
                    s.genTranslatorNoteTitle,
                    style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w500),
                  ),
                  subtitle: Text(
                    s.genTranslatorNoteDesc,
                    style: TextStyle(
                      fontSize: 11,
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                  value: prefs.docsIncludeTranslatorNote,
                  onChanged: ctrl.translating
                      ? null
                      : (v) async {
                          await _flushCreditsToPrefs();
                          await ref
                              .read(workspacePrefsProvider.notifier)
                              .setDocsBookCredits(includeTranslatorNote: v);
                        },
                ),
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  title: Text(
                    s.autoRemoveTocTitle,
                    style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w500),
                  ),
                  subtitle: Text(
                    s.autoRemoveTocDesc,
                    style: TextStyle(
                      fontSize: 11,
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                  value: prefs.docsSkipDuplicateSourceToc,
                  onChanged: ctrl.translating
                      ? null
                      : (v) async {
                          await ref
                              .read(workspacePrefsProvider.notifier)
                              .setDocsBookCredits(skipDuplicateSourceToc: v);
                        },
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildImportCard(
    DocsTranslationController ctrl,
    ThemeData theme,
    ColorScheme colors,
    AppStrings s,
  ) {
    final totalPages = ctrl.originalLayout?.pages.length ?? 0;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (ctrl.originalLayout == null) ...[
              const Icon(Icons.upload_file_rounded, size: 42),
              const SizedBox(height: 8),
              Text(
                s.importFileTitle,
                textAlign: TextAlign.center,
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
              ),
              const SizedBox(height: 4),
              Text(
                'PDF, EPUB, DOCX, TXT, MD, SRT, VTT',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: ctrl.importing ? null : _pickAndImportFile,
                icon: ctrl.importing
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.folder_open_rounded),
                label: Text(
                  ctrl.importing ? s.readingFileBtn : s.pickFileBtn,
                ),
              ),
            ] else ...[
              Row(
                children: [
                  Icon(Icons.description_rounded, color: colors.primary),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          ctrl.fileName ?? '',
                          style: const TextStyle(fontWeight: FontWeight.bold),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(
                          (ctrl.fileExt == 'srt' || ctrl.fileExt == 'vtt')
                              ? '${ctrl.fileExt.toUpperCase()} • ${ctrl.subtitleCues.length} cues ($totalPages)'
                              : '${ctrl.fileExt.toUpperCase()} • $totalPages',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  TextButton(
                    onPressed: ctrl.translating ? null : _pickAndImportFile,
                    child: Text(s.changeFileBtn),
                  ),
                ],
              ),
              if (totalPages > 1) ...[
                const SizedBox(height: 12),
                Text(
                  'Optional page range (Total: $totalPages)',
                  style: theme.textTheme.labelMedium,
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _startPageCtrl,
                        enabled: !ctrl.translating,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'From page',
                          isDense: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: _endPageCtrl,
                        enabled: !ctrl.translating,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'To page',
                          isDense: true,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildActionAndProgressSection(
    DocsTranslationController ctrl,
    WorkspacePrefsState prefs,
    ThemeData theme,
    ColorScheme colors,
    AppStrings s,
  ) {
    final canResumeActive = !ctrl.translating &&
        ctrl.translatedLayout == null &&
        ctrl.totalBlocksCount > 0 &&
        ctrl.completedBlocksCount > 0 &&
        ctrl.completedBlocksCount < ctrl.totalBlocksCount;

    final startVal =
        int.tryParse(_startPageCtrl.text.trim()) ?? ctrl.rangeStart;
    final endVal = int.tryParse(_endPageCtrl.text.trim()) ?? ctrl.rangeEnd;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (ctrl.translating)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          ctrl.statusText ?? 'Translating...',
                          style: const TextStyle(fontWeight: FontWeight.w600),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      Text(
                        '${(ctrl.progress * 100).round()}%',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: colors.primary,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: LinearProgressIndicator(
                      value: ctrl.progress.clamp(0.0, 1.0),
                      minHeight: 8,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Batch ${ctrl.completedBatches}/${ctrl.totalBatches} • Block ${ctrl.completedBlocksCount}/${ctrl.totalBlocksCount}',
                        style: theme.textTheme.bodySmall,
                      ),
                      Text(
                        'Time: ${_formatElapsed(ctrl.elapsedSeconds)}',
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: ctrl.cancelTranslation,
                    icon: const Icon(
                      Icons.cancel_outlined,
                      color: Colors.redAccent,
                    ),
                    label: Text(
                      s.cancelStopBtn,
                      style: const TextStyle(color: Colors.redAccent),
                    ),
                  ),
                ],
              ),
            ),
          )
        else if (ctrl.originalLayout != null) ...[
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: () => ctrl.startOrContinue(
                    prefs: prefs,
                    baseUrl: _baseUrlCtrl.text.trim(),
                    apiKey: _apiKeyCtrl.text.trim(),
                    modelId: _modelIdCtrl.text.trim(),
                    customPrompt: _customPromptCtrl.text.trim(),
                    requestedStartPage: startVal,
                    requestedEndPage: endVal,
                    resumeActive: false,
                    translatorName: _translatorNameCtrl.text.trim(),
                    channelHandle: _channelHandleCtrl.text.trim(),
                    includeTranslatorNote: prefs.docsIncludeTranslatorNote,
                  ),
                  icon: const Icon(Icons.play_arrow_rounded),
                  label: Text(
                    ctrl.translatedLayout == null
                        ? s.startTranslationBtn
                        : s.retranslateBtn,
                  ),
                ),
              ),
              if (canResumeActive) ...[
                const SizedBox(width: 8),
                FilledButton.tonalIcon(
                  onPressed: () => ctrl.startOrContinue(
                    prefs: prefs,
                    baseUrl: _baseUrlCtrl.text.trim(),
                    apiKey: _apiKeyCtrl.text.trim(),
                    modelId: _modelIdCtrl.text.trim(),
                    customPrompt: _customPromptCtrl.text.trim(),
                    requestedStartPage: startVal,
                    requestedEndPage: endVal,
                    resumeActive: true,
                    translatorName: _translatorNameCtrl.text.trim(),
                    channelHandle: _channelHandleCtrl.text.trim(),
                    includeTranslatorNote: prefs.docsIncludeTranslatorNote,
                  ),
                  icon: const Icon(Icons.fast_forward_rounded),
                  label: Text(
                    'Resume (${ctrl.completedBlocksCount}/${ctrl.totalBlocksCount})',
                  ),
                ),
              ],
            ],
          ),
        ],

        if (ctrl.errorMessage != null) ...[
          const SizedBox(height: 10),
          Card(
            color: ctrl.errorMessage!.startsWith('⏳')
                ? Colors.orange.withOpacity(0.12)
                : Colors.red.withOpacity(0.10),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: BorderSide(
                color: ctrl.errorMessage!.startsWith('⏳')
                    ? Colors.orange.withOpacity(0.55)
                    : Colors.red.withOpacity(0.45),
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: SelectableText(
                ctrl.errorMessage!.startsWith('⏳')
                    ? ctrl.errorMessage!
                    : '❌ ${ctrl.errorMessage}',
                style: TextStyle(
                  color: ctrl.errorMessage!.startsWith('⏳')
                      ? Colors.orange.shade800
                      : Colors.redAccent,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ] else if (!ctrl.translating && ctrl.statusText != null) ...[
          const SizedBox(height: 8),
          Text(
            ctrl.statusText!,
            style: theme.textTheme.bodySmall?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildExportCard(
    DocsTranslationController ctrl,
    WorkspacePrefsState prefs,
    ThemeData theme,
    ColorScheme colors,
    AppStrings s,
  ) {
    final defaultExt = (ctrl.fileExt == 'srt' || ctrl.fileExt == 'vtt')
        ? ctrl.fileExt
        : 'pdf';
    final isTargetRtl = Languages.isRtlCode(prefs.docsTargetLang);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              s.exportTitle,
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed:
                        ctrl.exporting ? null : () => _exportFile(defaultExt),
                    icon: const Icon(Icons.save_alt_rounded, size: 18),
                    label: Text(
                      '${s.exportBtn} (${defaultExt.toUpperCase()})',
                      style: const TextStyle(fontSize: 12.5),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: ctrl.exporting
                        ? null
                        : () => _exportFile(defaultExt, shareOnly: true),
                    icon: const Icon(Icons.share_outlined, size: 18),
                    label: Text(
                      s.shareBtn,
                      style: const TextStyle(fontSize: 12.5),
                    ),
                  ),
                ),
              ],
            ),
            if (ctrl.lastSavedResult != null && ctrl.lastSavedExt != null) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(
                  color: Colors.green.withOpacity(0.10),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: Colors.green.withOpacity(0.35)),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.check_circle_outline,
                      color: Colors.green,
                      size: 18,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        ctrl.lastSavedResult!.displayPath,
                        style: const TextStyle(fontSize: 11.5),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    TextButton.icon(
                      onPressed: () => _openSavedFile(
                        ctrl.lastSavedResult!,
                        ctrl.lastSavedExt!,
                      ),
                      icon: Icon(Icons.folder_open, size: 16),
                      label: Text(
                        s.actionOpen,
                        style: TextStyle(fontSize: 11.5),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 10),
            Text(
              s.otherFormatsLabel,
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.tonalIcon(
                  onPressed: ctrl.exporting ? null : () => _exportFile('pdf'),
                  icon: const Icon(Icons.picture_as_pdf_outlined, size: 17),
                  label: Text(isTargetRtl ? 'PDF (RTL)' : 'PDF'),
                ),
                FilledButton.tonalIcon(
                  onPressed: ctrl.exporting ? null : () => _exportFile('epub'),
                  icon: const Icon(Icons.menu_book_outlined, size: 17),
                  label: const Text('EPUB'),
                ),
                FilledButton.tonalIcon(
                  onPressed: ctrl.exporting ? null : () => _exportFile('docx'),
                  icon: const Icon(Icons.article_outlined, size: 17),
                  label: const Text('DOCX'),
                ),
                FilledButton.tonalIcon(
                  onPressed: ctrl.exporting ? null : () => _exportFile('html'),
                  icon: const Icon(Icons.language_outlined, size: 17),
                  label: const Text('HTML'),
                ),
                FilledButton.tonalIcon(
                  onPressed: ctrl.exporting ? null : () => _exportFile('txt'),
                  icon: const Icon(Icons.text_snippet_outlined, size: 17),
                  label: const Text('TXT'),
                ),
                FilledButton.tonalIcon(
                  onPressed: ctrl.exporting ? null : () => _exportFile('md'),
                  icon: const Icon(Icons.code_outlined, size: 17),
                  label: const Text('MD'),
                ),
                FilledButton.tonalIcon(
                  onPressed: ctrl.exporting ? null : () => _exportFile('srt'),
                  icon: const Icon(Icons.subtitles_outlined, size: 17),
                  label: const Text('SRT'),
                ),
                FilledButton.tonalIcon(
                  onPressed: ctrl.exporting ? null : () => _exportFile('vtt'),
                  icon: const Icon(Icons.closed_caption_outlined, size: 17),
                  label: const Text('VTT'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLivePreviewCard(
    DocsTranslationController ctrl,
    WorkspacePrefsState prefs,
    ThemeData theme,
    ColorScheme colors,
    AppStrings s,
  ) {
    final isTargetRtl = Languages.isRtlCode(prefs.docsTargetLang);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(Icons.visibility_outlined, size: 18, color: colors.primary),
                const SizedBox(width: 6),
                Text(
                  s.livePreviewTitle,
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Directionality(
              textDirection: isTargetRtl ? TextDirection.rtl : TextDirection.ltr,
              child: SelectableText(
                ctrl.livePreviewBlocks.join('\n\n'),
                style: TextStyle(
                  fontFamily: isTargetRtl ? 'NotoSansArabic' : 'NotoSans',
                  fontSize: 13.5,
                  height: 1.7,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
