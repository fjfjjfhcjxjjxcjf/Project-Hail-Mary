import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../../../core/data/languages.dart';
import '../../../../core/providers/nav_shell_provider.dart';
import '../../../../core/services/export_storage_helper.dart';
import '../../../../core/services/persian_typography_engine.dart'
    show polishPersianTypography;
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

/// Screen 2: Simple, Predictable Document & Subtitle Translation.
/// - Inline engine toggle: Google Translate (Free) | BYOK AI API
/// - Supports .pdf, .epub, .docx, .txt, .md, .srt, .vtt + optional page range
/// - Predictable batching loop: <=3,000-char batches (concurrency 1) for AI with 429 backoff; <=450-char chunks (concurrency 2) for Google Translate
/// - Live LinearProgressIndicator, live Persian preview, working CancelToken
/// - Universal export: PDF (RTL), EPUB, DOCX, HTML, TXT, MD, SRT, VTT in Download/HailMary_Translations/
class DocumentTranslationScreen extends ConsumerStatefulWidget {
  const DocumentTranslationScreen({super.key});

  @override
  ConsumerState<DocumentTranslationScreen> createState() =>
      _DocumentTranslationScreenState();
}

class _DocumentTranslationScreenState
    extends ConsumerState<DocumentTranslationScreen>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  final _googleClient = GoogleTranslateDirectClient();
  final _aiClient = SimpleAiClient();

  final _baseUrlCtrl = TextEditingController();
  final _apiKeyCtrl = TextEditingController();
  final _modelIdCtrl = TextEditingController();
  final _customPromptCtrl = TextEditingController();
  final _startPageCtrl = TextEditingController(text: '1');
  final _endPageCtrl = TextEditingController(text: '1');

  bool _syncedControllers = false;
  bool _obscureKey = true;
  bool _showPromptField = false;

  // Imported file state
  String? _fileName;
  String _fileExt = '';
  DocumentLayout? _originalLayout;
  List<SubtitleCue> _subtitleCues = <SubtitleCue>[];
  int _rangeStart = 1;
  int _rangeEnd = 1;

  // Translation loop state
  bool _importing = false;
  bool _translating = false;
  bool _exporting = false;
  double _progress = 0.0;
  int _completedChunks = 0;
  int _totalChunks = 0;
  int _resumeChunkIndex = 0;
  final Set<int> _completedChunkIndices = <int>{};
  String? _errorMessage;
  String? _statusText;
  int _elapsedSeconds = 0;
  Timer? _timer;
  CancelToken? _cancelToken;

  // Working chunk state & live translated output
  List<_TranslationChunk> _chunks = <_TranslationChunk>[];
  List<PageLayout> _workingPages = <PageLayout>[];
  List<List<DocumentElement>> _workingPageElements = <List<DocumentElement>>[];
  List<SubtitleCue> _workingSubtitleCues = <SubtitleCue>[];
  DocumentLayout? _translatedLayout;
  List<String> _livePreviewChunks = <String>[];
  final Map<int, String> _previewByChunkIndex = <int, String>{};
  ExportSaveResult? _lastSavedResult;
  String? _lastSavedExt;

  @override
  void dispose() {
    _cancelToken?.cancel('Screen disposed');
    _timer?.cancel();
    _baseUrlCtrl.dispose();
    _apiKeyCtrl.dispose();
    _modelIdCtrl.dispose();
    _customPromptCtrl.dispose();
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
  }

  String _formatElapsed(int totalSeconds) {
    final m = (totalSeconds ~/ 60).toString().padLeft(2, '0');
    final s = (totalSeconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  Future<void> _pickAndImportFile() async {
    if (_translating || _importing) return;
    setState(() {
      _importing = true;
      _errorMessage = null;
      _statusText = 'در حال باز کردن و تحلیل فایل...';
    });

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
        if (mounted) {
          setState(() {
            _importing = false;
            _statusText = null;
          });
        }
        return;
      }

      final file = result.files.first;
      final path = file.path;
      if (path == null || path.isEmpty) {
        throw Exception('مسیر فایل انتخاب‌شده قابل خواندن نیست.');
      }

      final ext = file.name.toLowerCase().split('.').last;

      if (ext == 'srt' || ext == 'vtt') {
        final rawBytes = await File(path).readAsBytes();
        final decoded = SubtitleParser.decodeBytesUtf8OrLatin1(rawBytes);
        final cues = SubtitleParser.parse(decoded, ext: ext);
        if (cues.isEmpty) {
          throw Exception(
            'هیچ زیرنویس معتبری در فایل ${ext.toUpperCase()} پیدا نشد.',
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
        _applyLoadedDocument(
          fileName: file.name,
          ext: ext,
          layout: layout,
          subtitleCues: cues,
        );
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
          'فرمت .$ext پشتیبانی نمی‌شود. فرمت‌های مجاز: PDF, EPUB, DOCX, TXT, MD, SRT, VTT',
        );
      }

      final layout = await parser.parseLayout(path);
      if (layout.pages.isEmpty) {
        throw Exception('فایل انتخاب‌شده هیچ صفحه یا متنی ندارد.');
      }

      _applyLoadedDocument(
        fileName: file.name,
        ext: ext,
        layout: layout,
        subtitleCues: <SubtitleCue>[],
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _importing = false;
        _statusText = null;
        _errorMessage = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  void _applyLoadedDocument({
    required String fileName,
    required String ext,
    required DocumentLayout layout,
    required List<SubtitleCue> subtitleCues,
  }) {
    final totalPages = math.max(1, layout.pages.length);
    setState(() {
      _fileName = fileName;
      _fileExt = ext;
      _originalLayout = layout;
      _subtitleCues = List<SubtitleCue>.from(subtitleCues, growable: true);
      _translatedLayout = null;
      _workingPages = <PageLayout>[];
      _workingPageElements = <List<DocumentElement>>[];
      _workingSubtitleCues = <SubtitleCue>[];
      _chunks = <_TranslationChunk>[];
      _livePreviewChunks = <String>[];
      _previewByChunkIndex.clear();
      _lastSavedResult = null;
      _lastSavedExt = null;
      _completedChunks = 0;
      _totalChunks = 0;
      _resumeChunkIndex = 0;
      _progress = 0.0;
      _errorMessage = null;
      _importing = false;
      _rangeStart = 1;
      _rangeEnd = totalPages;
      _startPageCtrl.text = '1';
      _endPageCtrl.text = '$totalPages';
      _statusText = (ext == 'srt' || ext == 'vtt')
          ? '${subtitleCues.length} خط زیرنویس ${ext.toUpperCase()} ($totalPages بخش) آماده ترجمه است.'
          : '$totalPages صفحه بارگذاری شد و آماده ترجمه است.';
    });
  }

  void _resetDocument() {
    _cancelToken?.cancel('Reset');
    _timer?.cancel();
    setState(() {
      _fileName = null;
      _fileExt = '';
      _originalLayout = null;
      _subtitleCues = <SubtitleCue>[];
      _translatedLayout = null;
      _workingPages = <PageLayout>[];
      _workingPageElements = <List<DocumentElement>>[];
      _workingSubtitleCues = <SubtitleCue>[];
      _chunks = <_TranslationChunk>[];
      _livePreviewChunks = <String>[];
      _previewByChunkIndex.clear();
      _lastSavedResult = null;
      _lastSavedExt = null;
      _translating = false;
      _progress = 0.0;
      _completedChunks = 0;
      _totalChunks = 0;
      _resumeChunkIndex = 0;
      _elapsedSeconds = 0;
      _errorMessage = null;
      _statusText = null;
    });
  }

  Future<void> _startTranslation({bool resume = false}) async {
    if (_originalLayout == null || _translating) return;
    final prefs = ref.read(workspacePrefsProvider);
    final isAi = prefs.docsEngine == DocsEngineMode.aiApi;

    if (isAi) {
      final key = _apiKeyCtrl.text.trim();
      final model = _modelIdCtrl.text.trim();
      final baseUrl = _baseUrlCtrl.text.trim();
      if (model.isEmpty) {
        setState(() {
          _errorMessage =
              'نام مدل (Model ID) خالی است. از تب «مدل‌های رایگان» انتخاب کنید یا دستی وارد نمایید.';
        });
        return;
      }
      if (prefs.docsProvider != SimpleProviderType.custom && key.isEmpty) {
        setState(() {
          _errorMessage =
              'کلید API برای ${prefs.docsProvider.displayName} وارد نشده است.';
        });
        return;
      }
      if (prefs.docsProvider == SimpleProviderType.custom && baseUrl.isEmpty) {
        setState(() {
          _errorMessage = 'برای ارائه‌دهنده Custom، آدرس Base URL را وارد کنید.';
        });
        return;
      }
    }

    if (!resume || _chunks.isEmpty) {
      final prepared = _prepareChunksFromRange(isAi: isAi);
      if (prepared.isEmpty) {
        setState(() {
          _errorMessage = 'در محدوده صفحات انتخاب‌شده متنی برای ترجمه یافت نشد.';
        });
        return;
      }
      _chunks = prepared;
      _resumeChunkIndex = 0;
      _completedChunks = 0;
      _completedChunkIndices.clear();
      _totalChunks = prepared.length;
      _progress = 0.0;
      _livePreviewChunks = <String>[];
      _previewByChunkIndex.clear();
      _translatedLayout = null;
      _lastSavedResult = null;
      _lastSavedExt = null;
      _elapsedSeconds = 0;
    }

    _cancelToken?.cancel('Restarted');
    final token = CancelToken();
    _cancelToken = token;

    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted || !_translating) return;
      setState(() => _elapsedSeconds++);
    });

    setState(() {
      _translating = true;
      _errorMessage = null;
      _statusText = isAi
          ? 'در حال ترجمه با ${prefs.docsProvider.displayName} (${_modelIdCtrl.text.trim()})...'
          : 'در حال ترجمه مستقیم با گوگل ترنسلیت...';
    });

    try {
      if (isAi) {
        await _runAiSequentialLoop(prefs, token);
      } else {
        await _runGoogleConcurrentLoop(prefs, token);
      }

      if (token.isCancelled || !mounted) return;

      final targetIsRtl =
          ['fa', 'ar', 'he', 'ur'].contains(prefs.docsTargetLang.toLowerCase());
      final finalPages = <PageLayout>[
        for (int i = 0; i < _workingPages.length; i++)
          PageLayout(
            pageNumber: _workingPages[i].pageNumber,
            elements: List<DocumentElement>.from(
              _workingPageElements[i],
              growable: true,
            ),
            pageWidth: _workingPages[i].pageWidth,
            pageHeight: _workingPages[i].pageHeight,
          ),
      ];
      final origPages = _originalLayout!.pages;
      final totalOrigPages = origPages.length;
      final slicedExtractedImages = <ExtractedImage>[];
      if (_rangeStart == 1 && _rangeEnd == totalOrigPages) {
        slicedExtractedImages.addAll(_originalLayout!.extractedImages);
      } else {
        int skippedPrefixBlocks = 0;
        for (int p = 0; p < (_rangeStart - 1).clamp(0, totalOrigPages); p++) {
          skippedPrefixBlocks +=
              origPages[p].elements.whereType<TextBlock>().length;
        }
        int selectedBlockCount = 0;
        for (final fp in finalPages) {
          selectedBlockCount += fp.elements.whereType<TextBlock>().length;
        }
        for (final img in _originalLayout!.extractedImages) {
          if (img.isCover) {
            if (_rangeStart == 1) slicedExtractedImages.add(img);
            continue;
          }
          final shifted = img.afterBlockIndex - skippedPrefixBlocks;
          if (shifted >= -1 && shifted < selectedBlockCount) {
            slicedExtractedImages.add(
              ExtractedImage(
                bytes: img.bytes,
                isCover: false,
                afterBlockIndex: shifted,
                mimeType: img.mimeType,
                name: img.name,
              ),
            );
          }
        }
      }

      setState(() {
        _translating = false;
        _progress = 1.0;
        _translatedLayout = DocumentLayout(
          pages: finalPages,
          title: _originalLayout!.title,
          author: _originalLayout!.author,
          sourceFormat: _originalLayout!.sourceFormat,
          defaultDirection: targetIsRtl ? 'rtl' : 'ltr',
          extractedImages: slicedExtractedImages,
        );
        _statusText = 'ترجمه با موفقیت کامل شد! ($_totalChunks درخواست)';
      });
    } on DioException catch (e, stackTrace) {
      if (e.type == DioExceptionType.cancel || token.isCancelled) {
        if (mounted) {
          setState(() {
            _translating = false;
            _statusText = 'ترجمه توسط کاربر متوقف شد.';
          });
        }
        return;
      }
      final readable = SimpleAiClient.extractHttpError(
        e.response?.statusCode,
        e.response?.data,
        e.message,
      );
      final firstFrame = _firstStackFrame(stackTrace);
      debugPrint('[DocsTranslation] DioException: $readable\n$stackTrace');
      if (mounted) {
        setState(() {
          _translating = false;
          _errorMessage = firstFrame.isNotEmpty
              ? '$readable\n($firstFrame)'
              : readable;
          _statusText = 'ترجمه در درخواست ${_resumeChunkIndex + 1} متوقف شد.';
        });
      }
    } catch (e, stackTrace) {
      if (token.isCancelled) {
        if (mounted) {
          setState(() {
            _translating = false;
            _statusText = 'ترجمه توسط کاربر متوقف شد.';
          });
        }
        return;
      }
      final msg = e.toString().replaceFirst('Exception: ', '');
      final firstFrame = _firstStackFrame(stackTrace);
      debugPrint('[DocsTranslation] Exception: $msg\n$stackTrace');
      if (mounted) {
        setState(() {
          _translating = false;
          _errorMessage = firstFrame.isNotEmpty ? '$msg\n($firstFrame)' : msg;
          _statusText = 'ترجمه در درخواست ${_resumeChunkIndex + 1} متوقف شد.';
        });
      }
    } finally {
      _timer?.cancel();
    }
  }

  static String _firstStackFrame(StackTrace stackTrace) {
    final lines = stackTrace
        .toString()
        .split('\n')
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();
    if (lines.isEmpty) return '';
    final appLine = lines.firstWhere(
      (l) => l.contains('package:holkimanyus/'),
      orElse: () => lines.first,
    );
    return appLine;
  }

  /// Prepares high-efficiency batches for AI (~3,000 chars / <= 25 paragraphs)
  /// or safe small chunks for Google Translate Free (<= 450 chars).
  List<_TranslationChunk> _prepareChunksFromRange({required bool isAi}) {
    final maxBatchChars = isAi
        ? SimpleAiClient.defaultBatchMaxChars
        : GoogleTranslateDirectClient.maxCharsPerRequest;
    final maxBatchItems = isAi ? SimpleAiClient.defaultBatchMaxParagraphs : 5;

    final pages = List<PageLayout>.from(_originalLayout!.pages, growable: true);
    final total = pages.length;
    final start =
        (int.tryParse(_startPageCtrl.text.trim()) ?? _rangeStart).clamp(1, total);
    final end = (int.tryParse(_endPageCtrl.text.trim()) ?? _rangeEnd)
        .clamp(start, total);
    _rangeStart = start;
    _rangeEnd = end;

    final selectedPages =
        List<PageLayout>.from(pages.sublist(start - 1, end), growable: true);
    _workingPageElements = selectedPages
        .map((p) => List<DocumentElement>.from(p.elements, growable: true))
        .toList(growable: true);
    _workingPages = <PageLayout>[
      for (int i = 0; i < selectedPages.length; i++)
        PageLayout(
          pageNumber: selectedPages[i].pageNumber,
          elements: _workingPageElements[i],
          pageWidth: selectedPages[i].pageWidth,
          pageHeight: selectedPages[i].pageHeight,
        ),
    ];

    if ((_fileExt == 'srt' || _fileExt == 'vtt') && _subtitleCues.isNotEmpty) {
      const cuesPerPage = 40;
      final startCue = (start - 1) * cuesPerVirtualPage(cuesPerPage);
      final endCue = math.min(end * cuesPerPage, _subtitleCues.length);
      _workingSubtitleCues = List<SubtitleCue>.from(
        _subtitleCues
            .sublist(startCue.clamp(0, _subtitleCues.length), endCue)
            .map((c) => c.copy()),
        growable: true,
      );

      // Pack subtitle cues while preserving 1-to-1 cue index mapping
      final chunks = <_TranslationChunk>[];
      var curRefs = <_CueOrBlockRef>[];
      var curChars = 0;

      for (int i = 0; i < _workingSubtitleCues.length; i++) {
        final cue = _workingSubtitleCues[i];
        final clean = cue.text.trim();
        if (clean.isEmpty) continue;
        final pageIdx = i ~/ cuesPerPage;
        final elemIdx = i % cuesPerPage;
        final ref = _CueOrBlockRef(
          pageIndex: pageIdx,
          elementIndex: elemIdx,
          srtIndex: i,
          text: clean,
        );

        if (curRefs.isNotEmpty &&
            (curRefs.length >= maxBatchItems ||
                curChars + clean.length + 2 > maxBatchChars)) {
          chunks.add(_TranslationChunk(refs: curRefs, isSrt: true));
          curRefs = <_CueOrBlockRef>[];
          curChars = 0;
        }
        curRefs.add(ref);
        curChars += clean.length + 2;
      }
      if (curRefs.isNotEmpty) {
        chunks.add(_TranslationChunk(refs: curRefs, isSrt: true));
      }
      return chunks;
    }

    // Document blocks grouped up to maxBatchChars / maxBatchItems (joined by \n\n)
    final chunks = <_TranslationChunk>[];
    var curRefs = <_CueOrBlockRef>[];
    var curChars = 0;

    for (int pi = 0; pi < _workingPageElements.length; pi++) {
      final elems = _workingPageElements[pi];
      for (int ei = 0; ei < elems.length; ei++) {
        final el = elems[ei];
        if (el is! TextBlock) continue;
        final cleaned = cleanPdfKerning(el.text.trim());
        if (cleaned.isEmpty) continue;

        final ref = _CueOrBlockRef(
          pageIndex: pi,
          elementIndex: ei,
          text: cleaned,
        );

        final isHeading = el.label == DocItemLabel.title ||
            el.label == DocItemLabel.sectionHeader ||
            el.label == DocItemLabel.subtitle;

        // Isolate oversized blocks, and only isolate headings for small Google chunks
        if (cleaned.length > maxBatchChars || (!isAi && isHeading)) {
          if (curRefs.isNotEmpty) {
            chunks.add(_TranslationChunk(refs: curRefs, isSrt: false));
            curRefs = <_CueOrBlockRef>[];
            curChars = 0;
          }
          chunks.add(_TranslationChunk(refs: [ref], isSrt: false));
          continue;
        }

        if (curRefs.isNotEmpty &&
            (curRefs.length >= maxBatchItems ||
                curChars + cleaned.length + 2 > maxBatchChars)) {
          chunks.add(_TranslationChunk(refs: curRefs, isSrt: false));
          curRefs = <_CueOrBlockRef>[];
          curChars = 0;
        }
        curRefs.add(ref);
        curChars += cleaned.length + 2;
      }
    }
    if (curRefs.isNotEmpty) {
      chunks.add(_TranslationChunk(refs: curRefs, isSrt: false));
    }
    return chunks;
  }

  static int cuesPerVirtualPage(int n) => n;

  /// Google Translate Free loop: concurrency = 2 over <= 450-char chunks,
  /// internally enforcing <= 450-char GET requests with 1-by-1 paragraph fallback.
  Future<void> _runGoogleConcurrentLoop(
    WorkspacePrefsState prefs,
    CancelToken token,
  ) async {
    final pendingIndices = <int>[
      for (int i = 0; i < _chunks.length; i++)
        if (!_completedChunkIndices.contains(i)) i,
    ];
    int cursor = 0;
    const concurrency = 2;

    Future<void> worker() async {
      while (true) {
        if (token.isCancelled || !mounted) return;
        final pos = cursor++;
        if (pos >= pendingIndices.length) return;
        final idx = pendingIndices[pos];

        final chunk = _chunks[idx];
        final inputParagraphs = chunk.refs.map((r) => r.text).toList();

        final translatedParagraphs = await _googleClient.translateParagraphs(
          inputParagraphs,
          sourceLang: prefs.docsSourceLang,
          targetLang: prefs.docsTargetLang,
          concurrency: 1,
          cancelToken: token,
        );

        if (token.isCancelled || !mounted) return;
        _applyChunkOutputs(
          idx,
          chunk,
          translatedParagraphs,
          prefs.docsTargetLang,
        );
        _completedChunkIndices.add(idx);
        _completedChunks = _completedChunkIndices.length;
        int nextInc = 0;
        while (nextInc < _chunks.length &&
            _completedChunkIndices.contains(nextInc)) {
          nextInc++;
        }
        _resumeChunkIndex = nextInc;
        _progress = (_completedChunks / _totalChunks).clamp(0.0, 1.0);
        setState(() {});
      }
    }

    final count = math.min(concurrency, pendingIndices.length);
    if (count > 0) {
      await Future.wait(List.generate(count, (_) => worker()));
    }
  }

  /// Simple BYOK AI loop: concurrency = 1, ~3,000-char / <=25-paragraph batches,
  /// gentle 1500ms pacing, and smart 429 rate-limit backoff (8s -> 15s -> 25s).
  Future<void> _runAiSequentialLoop(
    WorkspacePrefsState prefs,
    CancelToken token,
  ) async {
    final provider = prefs.docsProvider;
    final baseUrl = _baseUrlCtrl.text.trim();
    final apiKey = _apiKeyCtrl.text.trim();
    final model = _modelIdCtrl.text.trim();
    final customPrompt = _customPromptCtrl.text.trim();
    final targetLang = prefs.docsTargetLang;
    final sourceLang = prefs.docsSourceLang;

    final targetName = Languages.findByCode(targetLang)?.name ?? targetLang;
    final systemPrompt = SimpleAiClient.buildDefaultSystemPrompt(
      targetLang: targetLang,
      targetName: targetName,
      customPrompt: customPrompt,
    );
    final baseStatusText =
        'در حال ترجمه با ${provider.displayName} ($model)...';

    for (int idx = _resumeChunkIndex; idx < _chunks.length; idx++) {
      if (token.isCancelled || !mounted) return;
      if (_completedChunkIndices.contains(idx)) continue;
      final chunk = _chunks[idx];
      final inputs = chunk.refs.map((r) => r.text).toList();

      List<String> outputs;
      if (inputs.length == 1 &&
          inputs.first.length > SimpleAiClient.defaultBatchMaxChars) {
        // Split oversized single block into <= 3,000-char sub-chunks cleanly
        final parts = GoogleTranslateDirectClient.splitIntoBoundedChunks(
          inputs.first,
          SimpleAiClient.defaultBatchMaxChars,
        );
        final outParts = <String>[];
        for (int partIdx = 0; partIdx < parts.length; partIdx++) {
          if (token.isCancelled) return;
          if (partIdx > 0) {
            await _cancellableDelay(SimpleAiClient.interBatchDelay, token);
            if (token.isCancelled || !mounted) return;
          }
          final translated = await _completeAiWithBackoff(
            provider: provider,
            baseUrl: baseUrl,
            apiKey: apiKey,
            model: model,
            systemPrompt: systemPrompt,
            userPrompt: _buildAiUserPrompt(
              parts[partIdx],
              sourceLang: sourceLang,
              targetName: targetName,
              paragraphCount: 1,
            ),
            token: token,
            baseStatusText: baseStatusText,
          );
          outParts.add(
            targetLang == 'fa' ? polishPersianTypography(translated) : translated,
          );
        }
        outputs = [outParts.join(' ')];
      } else if (inputs.length == 1) {
        final translated = await _completeAiWithBackoff(
          provider: provider,
          baseUrl: baseUrl,
          apiKey: apiKey,
          model: model,
          systemPrompt: systemPrompt,
          userPrompt: _buildAiUserPrompt(
            inputs.first,
            sourceLang: sourceLang,
            targetName: targetName,
            paragraphCount: 1,
          ),
          token: token,
          baseStatusText: baseStatusText,
        );
        outputs = [
          targetLang == 'fa' ? polishPersianTypography(translated) : translated,
        ];
      } else if (chunk.isSrt) {
        // For SRT cues: try clean paragraph split; if count mismatches, translate 1-by-1 so timecodes stay 100% aligned
        final joined = inputs.join('\n\n');
        final rawOut = await _completeAiWithBackoff(
          provider: provider,
          baseUrl: baseUrl,
          apiKey: apiKey,
          model: model,
          systemPrompt: systemPrompt,
          userPrompt: _buildAiUserPrompt(
            joined,
            sourceLang: sourceLang,
            targetName: targetName,
            paragraphCount: inputs.length,
          ),
          token: token,
          baseStatusText: baseStatusText,
        );
        final splitOut = rawOut
            .split(RegExp(r'\n\s*\n+'))
            .map((s) => s.trim())
            .where((s) => s.isNotEmpty)
            .toList();
        if (splitOut.length == inputs.length) {
          outputs = splitOut
              .map((s) => targetLang == 'fa' ? polishPersianTypography(s) : s)
              .toList();
        } else {
          outputs = <String>[];
          for (int cueIdx = 0; cueIdx < inputs.length; cueIdx++) {
            if (token.isCancelled) return;
            await _cancellableDelay(SimpleAiClient.interBatchDelay, token);
            if (token.isCancelled || !mounted) return;
            final one = await _completeAiWithBackoff(
              provider: provider,
              baseUrl: baseUrl,
              apiKey: apiKey,
              model: model,
              systemPrompt: systemPrompt,
              userPrompt: _buildAiUserPrompt(
                inputs[cueIdx],
                sourceLang: sourceLang,
                targetName: targetName,
                paragraphCount: 1,
              ),
              token: token,
              baseStatusText: baseStatusText,
            );
            outputs.add(targetLang == 'fa' ? polishPersianTypography(one) : one);
          }
        }
      } else {
        // Document blocks (<= 3,000 chars / <= 25 paragraphs): join by \n\n and preserve full translated prose
        final joined = inputs.join('\n\n');
        final rawOut = await _completeAiWithBackoff(
          provider: provider,
          baseUrl: baseUrl,
          apiKey: apiKey,
          model: model,
          systemPrompt: systemPrompt,
          userPrompt: _buildAiUserPrompt(
            joined,
            sourceLang: sourceLang,
            targetName: targetName,
            paragraphCount: inputs.length,
          ),
          token: token,
          baseStatusText: baseStatusText,
        );
        final polished =
            targetLang == 'fa' ? polishPersianTypography(rawOut) : rawOut.trim();
        final splitOut = polished
            .split(RegExp(r'\n\s*\n+'))
            .map((s) => s.trim())
            .where((s) => s.isNotEmpty)
            .toList();

        if (splitOut.length == inputs.length) {
          outputs = splitOut;
        } else if (splitOut.length > inputs.length) {
          outputs = List<String>.filled(inputs.length, '', growable: true);
          for (int i = 0; i < inputs.length - 1; i++) {
            outputs[i] = splitOut[i];
          }
          outputs[inputs.length - 1] =
              splitOut.sublist(inputs.length - 1).join('\n\n');
        } else if (splitOut.isNotEmpty) {
          outputs = List<String>.filled(inputs.length, '', growable: true);
          for (int i = 0; i < splitOut.length; i++) {
            outputs[i] = splitOut[i];
          }
        } else {
          outputs = List<String>.filled(inputs.length, '', growable: true);
          outputs[0] = polished;
        }
      }

      if (token.isCancelled || !mounted) return;
      _applyChunkOutputs(idx, chunk, outputs, targetLang);
      _completedChunkIndices.add(idx);
      _resumeChunkIndex = idx + 1;
      _completedChunks = _completedChunkIndices.length;
      _progress = (_completedChunks / _totalChunks).clamp(0.0, 1.0);
      setState(() {});

      // Respect free-tier RPM limits between consecutive AI batches
      if (idx + 1 < _chunks.length && !token.isCancelled && mounted) {
        await _cancellableDelay(SimpleAiClient.interBatchDelay, token);
      }
    }
  }

  Future<String> _completeAiWithBackoff({
    required SimpleProviderType provider,
    required String baseUrl,
    required String apiKey,
    required String model,
    required String systemPrompt,
    required String userPrompt,
    required CancelToken token,
    required String baseStatusText,
  }) async {
    const backoffSeconds = SimpleAiClient.rateLimitBackoffSeconds;
    for (int retry = 0;; retry++) {
      if (token.isCancelled || !mounted) {
        throw DioException.requestCancelled(
          requestOptions: RequestOptions(path: baseUrl),
          reason: 'Cancelled by user',
        );
      }
      try {
        return await _aiClient.completeText(
          provider: provider,
          baseUrl: baseUrl,
          apiKey: apiKey,
          model: model,
          systemPrompt: systemPrompt,
          userPrompt: userPrompt,
          temperature: SimpleAiClient.defaultTemperature,
          cancelToken: token,
        );
      } catch (error) {
        if (token.isCancelled ||
            retry >= backoffSeconds.length ||
            !SimpleAiClient.isRateLimitError(error)) {
          rethrow;
        }
        final waitSec = backoffSeconds[retry];
        if (mounted) {
          setState(() {
            _statusText =
                '⏳ محدودیت سرعت موقت (429) — صبر برای ${_toPersianDigits(waitSec)} ثانیه و ادامه خودکار...';
          });
        }
        await _cancellableDelay(Duration(seconds: waitSec), token);
        if (token.isCancelled || !mounted) {
          throw DioException.requestCancelled(
            requestOptions: RequestOptions(path: baseUrl),
            reason: 'Cancelled by user',
          );
        }
        if (mounted) {
          setState(() {
            _statusText = baseStatusText;
          });
        }
      }
    }
  }

  Future<void> _cancellableDelay(Duration duration, CancelToken token) async {
    const step = Duration(milliseconds: 100);
    var remaining = duration;
    while (remaining > Duration.zero) {
      if (token.isCancelled || !mounted) return;
      final slice = remaining < step ? remaining : step;
      await Future<void>.delayed(slice);
      remaining -= slice;
    }
  }

  static String _toPersianDigits(int value) {
    const digits = ['۰', '۱', '۲', '۳', '۴', '۵', '۶', '۷', '۸', '۹'];
    return value
        .toString()
        .split('')
        .map((ch) {
          final n = int.tryParse(ch);
          return n == null ? ch : digits[n];
        })
        .join();
  }

  String _buildAiUserPrompt(
    String text, {
    required String sourceLang,
    required String targetName,
    required int paragraphCount,
  }) {
    final srcHint = sourceLang == 'auto' ? '' : 'from $sourceLang ';
    if (paragraphCount <= 1) {
      return srcHint.isEmpty ? text : 'Translate ${srcHint}to $targetName:\n\n$text';
    }
    return srcHint.isEmpty
        ? 'Translate ($paragraphCount paragraphs, keep blank lines):\n\n$text'
        : 'Translate ${srcHint}to $targetName ($paragraphCount paragraphs, keep blank lines):\n\n$text';
  }

  void _applyChunkOutputs(
    int chunkIndex,
    _TranslationChunk chunk,
    List<String> outputs,
    String targetLang,
  ) {
    final previewParts = <String>[];
    for (int i = 0; i < chunk.refs.length; i++) {
      final ref = chunk.refs[i];
      final translated = i < outputs.length ? outputs[i] : '';
      if (translated.isNotEmpty) {
        previewParts.add(translated);
      }

      if (ref.srtIndex != null && ref.srtIndex! < _workingSubtitleCues.length) {
        _workingSubtitleCues[ref.srtIndex!].translatedText = translated;
      }

      final pageElems = _workingPageElements[ref.pageIndex];
      final origEl = pageElems[ref.elementIndex];
      if (origEl is TextBlock) {
        final isMergedProse = translated.length > 85 ||
            translated.contains('\n\n') ||
            RegExp(r'[.!?؟،؛:…»"]$').hasMatch(translated.trim());
        pageElems[ref.elementIndex] = DocumentElement.textBlock(
          text: translated,
          orig: origEl.orig ?? origEl.text,
          x: origEl.x,
          y: origEl.y,
          width: origEl.width,
          height: origEl.height,
          fontSize: isMergedProse ? 11.0 : origEl.fontSize,
          fontWeight: isMergedProse ? 'normal' : origEl.fontWeight,
          fontStyle: origEl.fontStyle,
          fontFamily: origEl.fontFamily,
          color: origEl.color,
          language: targetLang,
          label: isMergedProse ? DocItemLabel.text : origEl.label,
          contentLayer: origEl.contentLayer,
          selfRef: origEl.selfRef,
          readingOrder: origEl.readingOrder,
        );
      }
    }

    if (previewParts.isNotEmpty) {
      _previewByChunkIndex[chunkIndex] = previewParts.join('\n\n');
      final sortedKeys = _previewByChunkIndex.keys.toList()..sort();
      _livePreviewChunks = <String>[
        for (final k in sortedKeys) _previewByChunkIndex[k]!,
      ];
    }
  }

  Future<void> _openSavedFile(ExportSaveResult saveRes, String fmt) async {
    try {
      await ExportStorageHelper.openFileWithSystem(saveRes.savedPath, fmt);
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
  }

  Future<void> _exportFile(String fmt, {bool shareOnly = false}) async {
    if (_translatedLayout == null || _exporting) return;
    final prefs = ref.read(workspacePrefsProvider);
    final isRtl =
        ['fa', 'ar', 'he', 'ur'].contains(prefs.docsTargetLang.toLowerCase());
    final rawBase = (_fileName ?? 'translation').replaceAll(
      RegExp(r'\.[^.]+$'),
      '',
    );

    setState(() {
      _exporting = true;
      _statusText = 'در حال ساخت فایل ${fmt.toUpperCase()}...';
    });

    try {
      final blocks = _translatedLayout!.pages
          .expand((p) => p.elements)
          .whereType<TextBlock>()
          .map((e) => e.text.trim())
          .where((t) => t.isNotEmpty)
          .toList();

      late Uint8List bytes;
      if (fmt == 'pdf') {
        bytes = await LayoutExporter.exportPdfBytes(
          layout: _translatedLayout!,
          direction: isRtl ? 'rtl' : 'ltr',
        );
      } else if (fmt == 'epub') {
        bytes = await LayoutExporter.exportEpubBytes(
          layout: _translatedLayout!,
        );
      } else if (fmt == 'docx') {
        bytes = await LayoutExporter.exportDocxBytes(
          layout: _translatedLayout!,
          direction: isRtl ? 'rtl' : 'ltr',
        );
      } else if (fmt == 'html') {
        final html = LayoutExporter.toHtml(_translatedLayout!);
        bytes = Uint8List.fromList(utf8.encode(html));
      } else if (fmt == 'txt') {
        final text = blocks.join('\n\n');
        final content = isRtl ? '\u200F$text' : text;
        bytes = Uint8List.fromList(utf8.encode(content));
      } else if (fmt == 'md') {
        final md = LayoutExporter.toMarkdown(_translatedLayout!);
        bytes = Uint8List.fromList(utf8.encode(md));
      } else if (fmt == 'srt') {
        final srtContent = SubtitleParser.formatSrt(
          _workingSubtitleCues,
          fallbackBlocks: blocks,
        );
        bytes = Uint8List.fromList(utf8.encode(srtContent));
      } else if (fmt == 'vtt') {
        final vttContent = SubtitleParser.formatVtt(
          _workingSubtitleCues,
          fallbackBlocks: blocks,
        );
        bytes = Uint8List.fromList(utf8.encode(vttContent));
      } else {
        throw Exception('فرمت نامعتبر: $fmt');
      }

      if (shareOnly) {
        final tempDir = await getTemporaryDirectory();
        final cleanName =
            ExportStorageHelper.sanitizeExportFilename(rawBase, fmt);
        final outFile = File('${tempDir.path}/$cleanName');
        await outFile.writeAsBytes(bytes, flush: true);
        await Share.shareXFiles([XFile(outFile.path)], subject: cleanName);
        if (mounted) {
          setState(() => _statusText = 'فایل برای اشتراک‌گذاری آماده شد.');
        }
        return;
      }

      final customDir = ref.read(exportDirectoryProvider);
      final saveRes = await ExportStorageHelper.saveExportedBytes(
        bytes: bytes,
        rawName: rawBase,
        ext: fmt,
        customDirectory: customDir,
      );

      if (!mounted) return;
      setState(() {
        _lastSavedResult = saveRes;
        _lastSavedExt = fmt;
        _statusText = 'ذخیره شد: ${saveRes.displayPath}';
      });
      final messenger = ScaffoldMessenger.of(context);
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(
        SnackBar(
          duration: const Duration(seconds: 7),
          content: Text(
            '✅ فایل ذخیره شد:\n${saveRes.displayPath}',
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
          ),
          action: SnackBarAction(
            label: 'باز کردن (Open)',
            onPressed: () => _openSavedFile(saveRes, fmt),
          ),
        ),
      );
    } on ExportCancelledException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.message)),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('خطا در ساخت یا ذخیره خروجی: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _exporting = false);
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
    _syncControllersFromPrefs(prefs);

    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isAi = prefs.docsEngine == DocsEngineMode.aiApi;

    return Scaffold(
      appBar: AppBar(
        title: const Text('ترجمه اسناد و زیرنویس'),
        actions: [
          if (_originalLayout != null)
            IconButton(
              icon: const Icon(Icons.refresh_rounded),
              tooltip: 'سند جدید',
              onPressed: _translating ? null : _resetDocument,
            ),
          IconButton(
            icon: const Icon(Icons.settings_outlined),
            tooltip: 'تنظیمات پوشه خروجی و تم',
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
            // 1. Inline Engine Toggle
            _buildEngineToggleCard(prefs, isAi, theme, colors),
            const SizedBox(height: 12),

            // 2. Language Selection Bar
            _buildLanguageCard(prefs),
            const SizedBox(height: 12),

            // 3. File Import & Optional Page Range
            _buildImportCard(theme, colors),
            const SizedBox(height: 14),

            // 4. Start / Progress / Error / Resume Controls
            _buildActionAndProgressSection(theme, colors),

            // 5. Export Section (PDF RTL, TXT, SRT)
            if (_translatedLayout != null && !_translating) ...[
              const SizedBox(height: 14),
              _buildExportCard(theme, colors),
            ],

            // 6. Live Persian Preview
            if (_livePreviewChunks.isNotEmpty) ...[
              const SizedBox(height: 14),
              _buildLivePreviewCard(theme, colors),
            ],
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }

  Widget _buildEngineToggleCard(
    WorkspacePrefsState prefs,
    bool isAi,
    ThemeData theme,
    ColorScheme colors,
  ) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'موتور ترجمه',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 10),
            SegmentedButton<DocsEngineMode>(
              segments: const [
                ButtonSegment<DocsEngineMode>(
                  value: DocsEngineMode.googleFree,
                  label: Text(
                    '🌐 گوگل ترنسلیت (رایگان)',
                    style: TextStyle(fontSize: 12),
                  ),
                ),
                ButtonSegment<DocsEngineMode>(
                  value: DocsEngineMode.aiApi,
                  label: Text(
                    '🤖 کلید هوش مصنوعی (AI API)',
                    style: TextStyle(fontSize: 12),
                  ),
                ),
              ],
              selected: {prefs.docsEngine},
              onSelectionChanged: _translating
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
                decoration: const InputDecoration(
                  labelText: 'ارائه‌دهنده (Provider)',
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
                onChanged: _translating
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
                enabled: !_translating,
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
                      enabled: !_translating,
                      decoration: const InputDecoration(
                        labelText: 'Model ID',
                        hintText: 'نام مدل یا انتخاب از تب مدل‌های رایگان',
                        isDense: true,
                      ),
                      onChanged: (v) => ref
                          .read(workspacePrefsProvider.notifier)
                          .setDocsModelId(v.trim()),
                    ),
                  ),
                  const SizedBox(width: 8),
                  TextButton.icon(
                    onPressed: _translating
                        ? null
                        : () =>
                            ref.read(navigationIndexProvider.notifier).setState(2),
                    icon: const Icon(Icons.search, size: 16),
                    label: const Text('مدل‌ها', style: TextStyle(fontSize: 12)),
                  ),
                ],
              ),
              if (prefs.docsProvider == SimpleProviderType.custom ||
                  _baseUrlCtrl.text.trim() !=
                      prefs.docsProvider.defaultBaseUrl) ...[
                const SizedBox(height: 10),
                TextField(
                  controller: _baseUrlCtrl,
                  enabled: !_translating,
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
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  onPressed: () =>
                      setState(() => _showPromptField = !_showPromptField),
                  icon: Icon(
                    _showPromptField
                        ? Icons.keyboard_arrow_up
                        : Icons.keyboard_arrow_down,
                    size: 16,
                  ),
                  label: const Text(
                    'دستورالعمل دلخواه (Custom Prompt)',
                    style: TextStyle(fontSize: 12),
                  ),
                ),
              ),
              if (_showPromptField)
                TextField(
                  controller: _customPromptCtrl,
                  enabled: !_translating,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    hintText: 'مثال: با لحن ادبی و محاوره روان ترجمه کن...',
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

  Widget _buildLanguageCard(WorkspacePrefsState prefs) {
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
                onTap: _translating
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
                      const Text('زبان مبدا', style: TextStyle(fontSize: 10)),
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
              onPressed: _translating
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
                onTap: _translating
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
                      const Text('زبان مقصد', style: TextStyle(fontSize: 10)),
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

  Widget _buildImportCard(ThemeData theme, ColorScheme colors) {
    final totalPages = _originalLayout?.pages.length ?? 0;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_originalLayout == null) ...[
              const Icon(Icons.upload_file_rounded, size: 42),
              const SizedBox(height: 8),
              const Text(
                'انتخاب فایل سند یا زیرنویس',
                textAlign: TextAlign.center,
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
              ),
              const SizedBox(height: 4),
              Text(
                'پشتیبانی از PDF, EPUB, DOCX, TXT, MD, SRT, VTT',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: _importing ? null : _pickAndImportFile,
                icon: _importing
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.folder_open_rounded),
                label: Text(_importing ? 'در حال خواندن فایل...' : 'انتخاب فایل'),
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
                          _fileName ?? '',
                          style: const TextStyle(fontWeight: FontWeight.bold),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(
                          (_fileExt == 'srt' || _fileExt == 'vtt')
                              ? '${_fileExt.toUpperCase()} • ${_subtitleCues.length} زیرنویس ($totalPages بخش)'
                              : '${_fileExt.toUpperCase()} • $totalPages صفحه',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  TextButton(
                    onPressed: _translating ? null : _pickAndImportFile,
                    child: const Text('تغییر فایل'),
                  ),
                ],
              ),
              if (totalPages > 1) ...[
                const SizedBox(height: 12),
                Text(
                  'محدوده صفحات اختیاری (کل: $totalPages)',
                  style: theme.textTheme.labelMedium,
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _startPageCtrl,
                        enabled: !_translating,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'از صفحه',
                          isDense: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: _endPageCtrl,
                        enabled: !_translating,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'تا صفحه',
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

  Widget _buildActionAndProgressSection(ThemeData theme, ColorScheme colors) {
    final canResume = !_translating &&
        _translatedLayout == null &&
        _chunks.isNotEmpty &&
        _resumeChunkIndex < _chunks.length &&
        (_errorMessage != null || _completedChunks > 0);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_translating)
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
                          _statusText ?? 'در حال ترجمه...',
                          style: const TextStyle(fontWeight: FontWeight.w600),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      Text(
                        '${(_progress * 100).round()}%',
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
                      value: _progress.clamp(0.0, 1.0),
                      minHeight: 8,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'درخواست $_completedChunks از $_totalChunks تکمیل شد',
                        style: theme.textTheme.bodySmall,
                      ),
                      Text(
                        'زمان: ${_formatElapsed(_elapsedSeconds)}',
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: () {
                      _cancelToken?.cancel('Cancelled by user');
                    },
                    icon: const Icon(Icons.cancel_outlined, color: Colors.redAccent),
                    label: const Text(
                      'توقف / لغو (Cancel)',
                      style: TextStyle(color: Colors.redAccent),
                    ),
                  ),
                ],
              ),
            ),
          )
        else if (_originalLayout != null) ...[
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: () => _startTranslation(resume: false),
                  icon: const Icon(Icons.play_arrow_rounded),
                  label: Text(
                    _translatedLayout == null ? 'شروع ترجمه' : 'ترجمه مجدد',
                  ),
                ),
              ),
              if (canResume) ...[
                const SizedBox(width: 8),
                FilledButton.tonalIcon(
                  onPressed: () => _startTranslation(resume: true),
                  icon: const Icon(Icons.fast_forward_rounded),
                  label: Text('ادامه (${_resumeChunkIndex + 1}/$_totalChunks)'),
                ),
              ],
            ],
          ),
        ],

        if (_errorMessage != null) ...[
          const SizedBox(height: 10),
          Card(
            color: Colors.red.withOpacity(0.10),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: BorderSide(color: Colors.red.withOpacity(0.45)),
            ),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: SelectableText(
                '❌ $_errorMessage',
                style: const TextStyle(color: Colors.redAccent, fontSize: 12.5),
              ),
            ),
          ),
        ] else if (!_translating && _statusText != null) ...[
          const SizedBox(height: 8),
          Text(
            _statusText!,
            style: theme.textTheme.bodySmall?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildExportCard(ThemeData theme, ColorScheme colors) {
    final defaultExt = (_fileExt == 'srt' || _fileExt == 'vtt')
        ? _fileExt
        : 'pdf';
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'ذخیره و خروجی (Download/HailMary_Translations)',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: _exporting ? null : () => _exportFile(defaultExt),
                    icon: const Icon(Icons.save_alt_rounded, size: 18),
                    label: Text(
                      'ذخیره در گوشی (${defaultExt.toUpperCase()})',
                      style: const TextStyle(fontSize: 12.5),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _exporting
                        ? null
                        : () => _exportFile(defaultExt, shareOnly: true),
                    icon: const Icon(Icons.share_outlined, size: 18),
                    label: const Text(
                      'اشتراک‌گذاری (Share)',
                      style: TextStyle(fontSize: 12.5),
                    ),
                  ),
                ),
              ],
            ),
            if (_lastSavedResult != null && _lastSavedExt != null) ...[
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
                    const Icon(Icons.check_circle_outline,
                        color: Colors.green, size: 18),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _lastSavedResult!.displayPath,
                        style: const TextStyle(fontSize: 11.5),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    TextButton.icon(
                      onPressed: () =>
                          _openSavedFile(_lastSavedResult!, _lastSavedExt!),
                      icon: const Icon(Icons.folder_open, size: 16),
                      label: const Text('باز کردن', style: TextStyle(fontSize: 11.5)),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 10),
            Text(
              'ذخیره با فرمت‌های دیگر:',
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
                  onPressed: _exporting ? null : () => _exportFile('pdf'),
                  icon: const Icon(Icons.picture_as_pdf_outlined, size: 17),
                  label: const Text('PDF (RTL)'),
                ),
                FilledButton.tonalIcon(
                  onPressed: _exporting ? null : () => _exportFile('epub'),
                  icon: const Icon(Icons.menu_book_outlined, size: 17),
                  label: const Text('EPUB'),
                ),
                FilledButton.tonalIcon(
                  onPressed: _exporting ? null : () => _exportFile('docx'),
                  icon: const Icon(Icons.article_outlined, size: 17),
                  label: const Text('DOCX'),
                ),
                FilledButton.tonalIcon(
                  onPressed: _exporting ? null : () => _exportFile('html'),
                  icon: const Icon(Icons.language_outlined, size: 17),
                  label: const Text('HTML'),
                ),
                FilledButton.tonalIcon(
                  onPressed: _exporting ? null : () => _exportFile('txt'),
                  icon: const Icon(Icons.text_snippet_outlined, size: 17),
                  label: const Text('TXT'),
                ),
                FilledButton.tonalIcon(
                  onPressed: _exporting ? null : () => _exportFile('md'),
                  icon: const Icon(Icons.code_outlined, size: 17),
                  label: const Text('MD'),
                ),
                FilledButton.tonalIcon(
                  onPressed: _exporting ? null : () => _exportFile('srt'),
                  icon: const Icon(Icons.subtitles_outlined, size: 17),
                  label: const Text('SRT'),
                ),
                FilledButton.tonalIcon(
                  onPressed: _exporting ? null : () => _exportFile('vtt'),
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

  Widget _buildLivePreviewCard(ThemeData theme, ColorScheme colors) {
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
                const Text(
                  'پیش‌نمایش زنده ترجمه',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Directionality(
              textDirection: TextDirection.rtl,
              child: SelectableText(
                _livePreviewChunks.join('\n\n'),
                style: const TextStyle(
                  fontFamily: 'NotoSansArabic',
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

class _CueOrBlockRef {
  final int pageIndex;
  final int elementIndex;
  final int? srtIndex;
  final String text;

  const _CueOrBlockRef({
    required this.pageIndex,
    required this.elementIndex,
    this.srtIndex,
    required this.text,
  });
}

class _TranslationChunk {
  final List<_CueOrBlockRef> refs;
  final bool isSrt;

  const _TranslationChunk({
    required this.refs,
    required this.isSrt,
  });
}
