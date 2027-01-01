import 'dart:async';
import 'dart:math' as math;

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/data/languages.dart';
import '../../../../core/l10n/app_locale_controller.dart';
import '../../../../core/l10n/app_strings.dart';
import '../../../../core/services/background_keepalive_service.dart';
import '../../../../core/services/export_storage_helper.dart';
import '../../../../core/services/persian_typography_engine.dart'
    show
        cleanExportText,
        dehyphenateText,
        findUntranslatedLatinLineIndices,
        hasExcessiveUntranslatedLatin,
        polishPersianTypography;
import '../../../../core/services/simple_translation_engine.dart';
import '../../../../core/services/workspace_prefs_provider.dart';
import '../../../document_import/data/parsers/pdf_layout_parser.dart'
    show PdfLayoutParser, cleanPdfKerning;
import '../../../document_import/data/parsers/subtitle_parser.dart';
import '../../../document_import/domain/entities/book_front_matter.dart';
import '../../../document_import/domain/entities/document_element.dart';
import '../../data/book_front_matter_service.dart';
import '../../../../core/services/smart_ai_router.dart';
import '../../data/pdf_ocr_fallback_service.dart';
import '../../data/translation_memory_service.dart';

final docsTranslationControllerProvider =
    ChangeNotifierProvider<DocsTranslationController>((ref) {
  final initialLang = ref.read(appLocaleControllerProvider).languageCode;
  final controller = DocsTranslationController(
    uiStrings: AppStrings(initialLang),
  );
  BackgroundKeepAliveService.setUiLanguage(initialLang);
  ref.listen<AppStrings>(appStringsProvider, (_, next) {
    controller.updateUiStrings(next);
    BackgroundKeepAliveService.setUiLanguage(next.languageCode);
  });
  return controller;
});

class _BlockRef {
  final int blockIndex;
  final int pageIndex;
  final int elementIndex;
  final int? srtIndex;
  final String text;

  const _BlockRef({
    required this.blockIndex,
    required this.pageIndex,
    required this.elementIndex,
    this.srtIndex,
    required this.text,
  });
}

class _TranslationBatch {
  final List<_BlockRef> refs;
  final bool isSrt;

  const _TranslationBatch({
    required this.refs,
    required this.isSrt,
  });
}

/// Detached controller owning document/subtitle translation state, checkpoints,
/// rate-limit handling, and background Android keep-alive so translation is NEVER
/// aborted when the screen widget is disposed, minimized, or locked.
class DocsTranslationController extends ChangeNotifier {
  DocsTranslationController({
    TranslationMemoryService? memoryService,
    GoogleTranslateDirectClient? googleClient,
    SimpleAiClient? aiClient,
    BookFrontMatterService? frontMatterService,
    PdfOcrFallbackService? ocrFallbackService,
    AppStrings? uiStrings,
  })  : _memoryService = memoryService ?? TranslationMemoryService(),
        _googleClient = googleClient ?? GoogleTranslateDirectClient(),
        _aiClient = aiClient ?? SimpleAiClient(),
        _frontMatterService = frontMatterService,
        _ocrFallbackService = ocrFallbackService ?? PdfOcrFallbackService(),
        _uiStrings = uiStrings ?? const AppStrings('en') {
    BackgroundKeepAliveService.setActionHandler(_handleBackgroundNotificationAction);
    refreshSavedCheckpoints();
  }

  final TranslationMemoryService _memoryService;
  final GoogleTranslateDirectClient _googleClient;
  final SimpleAiClient _aiClient;
  final BookFrontMatterService? _frontMatterService;
  final PdfOcrFallbackService _ocrFallbackService;
  AppStrings _uiStrings;

  void updateUiStrings(AppStrings next) {
    _uiStrings = next;
  }

  // Imported file state
  String? fileName;
  String fileExt = '';
  String? sourceFilePath;
  DocumentLayout? originalLayout;
  List<SubtitleCue> subtitleCues = <SubtitleCue>[];
  int rangeStart = 1;
  int rangeEnd = 1;

  // Execution state
  bool importing = false;
  bool translating = false;
  bool exporting = false;
  double progress = 0.0;
  int completedBatches = 0;
  int totalBatches = 0;
  int completedBlocksCount = 0;
  int totalBlocksCount = 0;
  String? errorMessage;
  String? statusText;
  int elapsedSeconds = 0;
  Timer? _timer;
  CancelToken? _cancelToken;

  // Active job & working data
  TranslationCheckpoint? _activeCheckpoint;
  List<_BlockRef> _allBlockRefs = <_BlockRef>[];
  List<_TranslationBatch> _batches = <_TranslationBatch>[];
  List<PageLayout> _workingPages = <PageLayout>[];
  List<List<DocumentElement>> _workingPageElements = <List<DocumentElement>>[];
  List<SubtitleCue> _workingSubtitleCues = <SubtitleCue>[];
  List<ExtractedImage> _workingImages = <ExtractedImage>[];

  DocumentLayout? translatedLayout;
  BookFrontMatter? generatedFrontMatter;
  List<String> livePreviewBlocks = <String>[];
  ExportSaveResult? lastSavedResult;
  String? lastSavedExt;
  bool switchModelRequested = false;

  WorkspacePrefsState? _lastRunPrefs;
  String _lastRunBaseUrl = '';
  String _lastRunApiKey = '';
  String _lastRunModelId = '';
  String _lastRunCustomPrompt = '';
  String _lastRunTranslatorName = '';
  String _lastRunChannelHandle = '';
  bool _lastRunIncludeTranslatorNote = false;

  List<TranslationCheckpoint> savedCheckpoints = <TranslationCheckpoint>[];

  void clearSwitchModelRequest() {
    if (switchModelRequested) {
      switchModelRequested = false;
      notifyListeners();
    }
  }

  Future<void> checkPendingNotificationAction() async {
    final action = await BackgroundKeepAliveService.consumePendingAction();
    if (action != null && action.isNotEmpty) {
      await _handleBackgroundNotificationAction(action);
    }
  }

  Future<void> _handleBackgroundNotificationAction(String action) async {
    if (action == 'retry') {
      await retryLastOrSavedFromBackground();
    } else if (action == 'switch_model') {
      switchModelRequested = true;
      notifyListeners();
    }
  }

  /// Retries translation directly from the background notification "تلاش دوباره"
  /// without forcing the Activity into the foreground.
  Future<void> retryLastOrSavedFromBackground() async {
    if (translating) return;
    final runPrefs = _lastRunPrefs;
    if (runPrefs == null) return;
    await BackgroundKeepAliveService.clearErrorAlert();

    if (_activeCheckpoint != null) {
      await startOrContinue(
        prefs: runPrefs,
        baseUrl: _lastRunBaseUrl,
        apiKey: _lastRunApiKey,
        modelId: _lastRunModelId,
        customPrompt: _lastRunCustomPrompt,
        requestedStartPage: rangeStart,
        requestedEndPage: rangeEnd,
        resumeActive: true,
        translatorName: _lastRunTranslatorName,
        channelHandle: _lastRunChannelHandle,
        includeTranslatorNote: _lastRunIncludeTranslatorNote,
      );
      return;
    }

    if (savedCheckpoints.isNotEmpty) {
      await resumeFromSavedCheckpoint(
        checkpoint: savedCheckpoints.first,
        prefs: runPrefs,
        baseUrl: _lastRunBaseUrl,
        apiKey: _lastRunApiKey,
        modelId: _lastRunModelId,
        customPrompt: _lastRunCustomPrompt,
        translatorName: _lastRunTranslatorName,
        channelHandle: _lastRunChannelHandle,
        includeTranslatorNote: _lastRunIncludeTranslatorNote,
      );
    }
  }

  /// Swaps model from quick dialog / notification deep-link and resumes immediately.
  Future<void> applyNewModelAndResume({
    required WorkspacePrefsState prefs,
    required String baseUrl,
    required String apiKey,
    required String newModelId,
    required String customPrompt,
    String? translatorName,
    String? channelHandle,
    bool? includeTranslatorNote,
  }) async {
    switchModelRequested = false;
    notifyListeners();
    if (translating) return;
    await BackgroundKeepAliveService.clearErrorAlert();

    final effectivePrefs = prefs.copyWith(
      docsEngine: DocsEngineMode.aiApi,
      docsModelId: newModelId.trim(),
    );

    if (_activeCheckpoint != null) {
      await startOrContinue(
        prefs: effectivePrefs,
        baseUrl: baseUrl,
        apiKey: apiKey,
        modelId: newModelId.trim(),
        customPrompt: customPrompt,
        requestedStartPage: rangeStart,
        requestedEndPage: rangeEnd,
        resumeActive: true,
        translatorName: translatorName,
        channelHandle: channelHandle,
        includeTranslatorNote: includeTranslatorNote,
      );
      return;
    }

    if (savedCheckpoints.isNotEmpty) {
      await resumeFromSavedCheckpoint(
        checkpoint: savedCheckpoints.first,
        prefs: effectivePrefs,
        baseUrl: baseUrl,
        apiKey: apiKey,
        modelId: newModelId.trim(),
        customPrompt: customPrompt,
        translatorName: translatorName,
        channelHandle: channelHandle,
        includeTranslatorNote: includeTranslatorNote,
      );
    }
  }

  @override
  void dispose() {
    _cancelToken?.cancel('Controller disposed');
    _timer?.cancel();
    BackgroundKeepAliveService.stop();
    super.dispose();
  }

  Future<void> refreshSavedCheckpoints() async {
    try {
      savedCheckpoints =
          await _memoryService.listCheckpoints(resumableOnly: true);
      notifyListeners();
    } catch (e) {
      debugPrint('[DocsController] Failed to load checkpoints: $e');
    }
  }

  Future<void> deleteSavedCheckpoint(String jobId) async {
    if (translating && _activeCheckpoint?.jobId == jobId) {
      cancelTranslation();
    }
    await _memoryService.deleteCheckpoint(jobId);
    await refreshSavedCheckpoints();
  }

  void setImporting(bool value, {String? status}) {
    importing = value;
    if (value) errorMessage = null;
    statusText = status;
    notifyListeners();
  }

  void setImportError(String message) {
    importing = false;
    statusText = null;
    errorMessage = message;
    notifyListeners();
  }

  void setExporting(bool value, {String? status}) {
    exporting = value;
    if (status != null) statusText = status;
    notifyListeners();
  }

  void setExportSuccess(ExportSaveResult saveRes, String ext) {
    exporting = false;
    lastSavedResult = saveRes;
    lastSavedExt = ext;
    statusText = 'ذخیره شد: ${saveRes.displayPath}';
    notifyListeners();
  }

  void applyLoadedDocument({
    required String loadedFileName,
    required String ext,
    required DocumentLayout layout,
    required List<SubtitleCue> loadedSubtitleCues,
    String? loadedFilePath,
    String uiLang = 'fa',
  }) {
    final totalPages = math.max(1, layout.pages.length);
    fileName = loadedFileName;
    fileExt = ext;
    sourceFilePath = loadedFilePath;
    originalLayout = layout;
    subtitleCues = List<SubtitleCue>.from(loadedSubtitleCues, growable: true);
    translatedLayout = null;
    generatedFrontMatter = null;
    _activeCheckpoint = null;
    _allBlockRefs = <_BlockRef>[];
    _batches = <_TranslationBatch>[];
    _workingPages = <PageLayout>[];
    _workingPageElements = <List<DocumentElement>>[];
    _workingSubtitleCues = <SubtitleCue>[];
    _workingImages = <ExtractedImage>[];
    livePreviewBlocks = <String>[];
    lastSavedResult = null;
    lastSavedExt = null;
    completedBatches = 0;
    totalBatches = 0;
    completedBlocksCount = 0;
    totalBlocksCount = 0;
    progress = 0.0;
    errorMessage = null;
    importing = false;
    rangeStart = 1;
    rangeEnd = totalPages;
    final isSub = ext == 'srt' || ext == 'vtt';
    final subCount = loadedSubtitleCues.length;
    final upperExt = ext.toUpperCase();
    statusText = switch (uiLang) {
      'en' => isSub
          ? '$subCount $upperExt subtitle lines ($totalPages parts) ready to translate.'
          : '$totalPages pages loaded and ready to translate.',
      'ar' => isSub
          ? '$subCount سطر ترجمة $upperExt ($totalPages أجزاء) جاهزة للترجمة.'
          : 'تم تحميل $totalPages صفحات وهي جاهزة للترجمة.',
      'de' => isSub
          ? '$subCount $upperExt-Untertitelzeilen ($totalPages Teile) bereit zur Übersetzung.'
          : '$totalPages Seiten geladen und bereit zur Übersetzung.',
      'fr' => isSub
          ? '$subCount lignes de sous-titres $upperExt ($totalPages parties) prêtes à traduire.'
          : '$totalPages pages chargées et prêtes à traduire.',
      'es' => isSub
          ? '$subCount líneas de subtítulos $upperExt ($totalPages partes) listas para traducir.'
          : '$totalPages páginas cargadas y listas para traducir.',
      'ru' => isSub
          ? '$subCount строк субтитров $upperExt ($totalPages ч.) готовы к переводу.'
          : 'Загружено страниц: $totalPages. Готово к переводу.',
      'tr' => isSub
          ? '$subCount $upperExt altyazı satırı ($totalPages bölüm) çeviriye hazır.'
          : '$totalPages sayfa yüklendi ve çeviriye hazır.',
      'zh' => isSub
          ? '$subCount 行 $upperExt 字幕（$totalPages 部分）已准备好翻译。'
          : '已加载 $totalPages 页，准备翻译。',
      'ja' => isSub
          ? '$subCount 行の $upperExt 字幕（$totalPages パート）を翻訳できます。'
          : '$totalPages ページを読み込みました。翻訳の準備ができました。',
      _ => isSub
          ? '$subCount خط زیرنویس $upperExt ($totalPages بخش) آماده ترجمه است.'
          : '$totalPages صفحه بارگذاری شد و آماده ترجمه است.',
    };
    notifyListeners();
  }

  /// Automatically invokes Vision OCR right after importing a scanned PDF
  /// when virtually zero readable text layer was extracted.
  Future<void> tryOcrOnImportIfNeeded({
    required WorkspacePrefsState prefs,
    String activeDocsBaseUrl = '',
    String activeDocsApiKey = '',
    String activeDocsModelId = '',
  }) async {
    if (fileExt != 'pdf' || originalLayout == null) return;
    if (PdfOcrFallbackService.countLayoutReadableChars(originalLayout!) >=
        PdfOcrFallbackService.defaultMinReadableChars) {
      return;
    }

    final visionCfg = PdfOcrFallbackService.resolveVisionConfig(
      prefs,
      activeDocsProvider: prefs.docsProvider,
      activeDocsBaseUrl: activeDocsBaseUrl,
      activeDocsApiKey: activeDocsApiKey,
      activeDocsModelId: activeDocsModelId,
    );
    if (visionCfg == null) {
      // Keep originalLayout loaded so the user can see page count & add a key.
      setImportError(const MissingVisionKeyException().message);
      return;
    }

    importing = true;
    errorMessage = null;
    statusText =
        'شناسایی PDF اسکن‌شده — در حال استخراج متن با هوش مصنوعی (OCR)...';
    notifyListeners();

    try {
      final res = await _ocrFallbackService.ocrSparsePages(
        layout: originalLayout!,
        prefs: prefs,
        sourceFilePath: sourceFilePath ?? '',
        activeDocsProvider: prefs.docsProvider,
        activeDocsBaseUrl: activeDocsBaseUrl,
        activeDocsApiKey: activeDocsApiKey,
        activeDocsModelId: activeDocsModelId,
        onProgress: (_, __, msg) {
          statusText = msg;
          notifyListeners();
        },
      );
      originalLayout = res.layout;
      final totalPages = math.max(1, res.layout.pages.length);
      rangeStart = 1;
      rangeEnd = totalPages;
      importing = false;
      if (res.ocrPagesSucceeded > 0 && res.extractedBlockCount > 0) {
        statusText =
            '$totalPages صفحه با OCR (${res.visionModelUsed}) استخراج شد (${res.extractedBlockCount} بند) و آماده ترجمه است.';
      } else {
        errorMessage =
            'استخراج متن OCR با مدل ${res.visionModelUsed} نتیجه‌ای برنگرداند. لطفاً کلید/مدل Vision را بررسی کنید.';
      }
      notifyListeners();
    } on MissingVisionKeyException catch (e) {
      setImportError(e.message);
    } catch (e) {
      setImportError('خطا در استخراج OCR هنگام ورود فایل: $e');
    }
  }

  void resetDocument() {
    _cancelToken?.cancel('Reset');
    _timer?.cancel();
    BackgroundKeepAliveService.stop();
    fileName = null;
    fileExt = '';
    sourceFilePath = null;
    originalLayout = null;
    subtitleCues = <SubtitleCue>[];
    translatedLayout = null;
    generatedFrontMatter = null;
    _activeCheckpoint = null;
    _allBlockRefs = <_BlockRef>[];
    _batches = <_TranslationBatch>[];
    _workingPages = <PageLayout>[];
    _workingPageElements = <List<DocumentElement>>[];
    _workingSubtitleCues = <SubtitleCue>[];
    _workingImages = <ExtractedImage>[];
    livePreviewBlocks = <String>[];
    lastSavedResult = null;
    lastSavedExt = null;
    translating = false;
    progress = 0.0;
    completedBatches = 0;
    totalBatches = 0;
    completedBlocksCount = 0;
    totalBlocksCount = 0;
    elapsedSeconds = 0;
    errorMessage = null;
    statusText = null;
    notifyListeners();
  }

  void cancelTranslation() {
    _cancelToken?.cancel('Cancelled by user');
  }

  List<SubtitleCue> get activeSubtitleCues => _workingSubtitleCues;

  /// Validates inputs cleanly before starting or resuming translation.
  String? _validateConfig({
    required DocsEngineMode engine,
    required SimpleProviderType provider,
    required String baseUrl,
    required String apiKey,
    required String modelId,
  }) {
    if (engine != DocsEngineMode.aiApi) return null;
    final cleanModel = modelId.trim();
    final cleanKey = SimpleAiClient.sanitizeApiKey(apiKey);
    final cleanUrl = baseUrl.trim();
    if (cleanModel.isEmpty) {
      return 'نام مدل (Model ID) خالی است. از تب «مدل‌های رایگان» انتخاب کنید یا دستی وارد نمایید.';
    }
    if (provider != SimpleProviderType.custom && cleanKey.isEmpty) {
      return 'کلید API برای ${provider.displayName} وارد نشده است.';
    }
    final mismatch =
        SimpleAiClient.validateProviderKeyMismatch(provider, cleanKey);
    if (mismatch != null) return mismatch;
    if (provider == SimpleProviderType.custom && cleanUrl.isEmpty) {
      return 'برای ارائه‌دهنده Custom، آدرس Base URL را وارد کنید.';
    }
    return null;
  }

  /// Starts translation for the currently loaded document (or continues active paused state).
  Future<void> startOrContinue({
    required WorkspacePrefsState prefs,
    required String baseUrl,
    required String apiKey,
    required String modelId,
    required String customPrompt,
    required int requestedStartPage,
    required int requestedEndPage,
    bool resumeActive = false,
    String? translatorName,
    String? channelHandle,
    bool? includeTranslatorNote,
  }) async {
    if (translating) return;
    if (originalLayout == null && !resumeActive) return;

    final validationError = _validateConfig(
      engine: prefs.docsEngine,
      provider: prefs.docsProvider,
      baseUrl: baseUrl,
      apiKey: apiKey,
      modelId: modelId,
    );
    if (validationError != null) {
      errorMessage = validationError;
      notifyListeners();
      return;
    }

    final isAi = prefs.docsEngine == DocsEngineMode.aiApi;
    if (!resumeActive || _activeCheckpoint == null) {
      if (fileExt == 'pdf' &&
          originalLayout != null &&
          sourceFilePath != null &&
          sourceFilePath!.isNotEmpty &&
          originalLayout!.pages.every((p) => p.elements.isEmpty)) {
        statusMessage = 'در حال آنالیز صفحات PDF...';
        notifyListeners();
        final fullLayout = await PdfLayoutParser().parseLayout(sourceFilePath!);
        originalLayout = PdfOcrFallbackService.ensurePagesForTotal(fullLayout);
        notifyListeners();
      }
      String? ocrNoticeOnFailure;
      if (fileExt == 'pdf' && originalLayout != null) {
        final sparseInRange = PdfOcrFallbackService.findSparsePdfPageIndices(
          originalLayout!,
          startPage1Based: requestedStartPage,
          endPage1Based: requestedEndPage,
        );
        if (sparseInRange.isNotEmpty) {
          final hasVisionKey = PdfOcrFallbackService.resolveVisionConfig(
                prefs,
                activeDocsProvider: prefs.docsProvider,
                activeDocsBaseUrl: baseUrl,
                activeDocsApiKey: apiKey,
                activeDocsModelId: modelId,
              ) !=
              null;
          final totalInRange =
              (requestedEndPage - requestedStartPage + 1).clamp(1, 10000);
          final allInRangeSparse = sparseInRange.length >= totalInRange;
          if (!hasVisionKey) {
            if (allInRangeSparse) {
              errorMessage = const MissingVisionKeyException().message;
              notifyListeners();
              return;
            }
            ocrNoticeOnFailure = const MissingVisionKeyException().message;
          } else {
            importing = true;
            errorMessage = null;
            statusText =
                'شناسایی صفحات اسکن‌شده — در حال استخراج متن با هوش مصنوعی (OCR)...';
            notifyListeners();
            try {
              final ocrRes = await _ocrFallbackService.ocrSparsePages(
                layout: originalLayout!,
                prefs: prefs,
                sourceFilePath: sourceFilePath ?? '',
                activeDocsProvider: prefs.docsProvider,
                activeDocsBaseUrl: baseUrl,
                activeDocsApiKey: apiKey,
                activeDocsModelId: modelId,
                startPage1Based: requestedStartPage,
                endPage1Based: requestedEndPage,
                onProgress: (_, __, msg) {
                  statusText = msg;
                  notifyListeners();
                },
              );
              originalLayout = ocrRes.layout;
              if (ocrRes.ocrPagesSucceeded == 0 && allInRangeSparse) {
                ocrNoticeOnFailure =
                    'استخراج متن OCR از صفحات اسکن‌شده با مدل ${ocrRes.visionModelUsed} نتیجه‌ای برنگرداند. لطفاً کلید/مدل Vision یا اتصال اینترنت را بررسی کنید.';
              }
            } on MissingVisionKeyException catch (e) {
              ocrNoticeOnFailure = e.message;
            } catch (e) {
              ocrNoticeOnFailure = 'خطا در OCR صفحات اسکن‌شده: $e';
            } finally {
              importing = false;
            }
          }
        }
      }

      await _initializeNewJob(
        prefs: prefs,
        modelId: modelId,
        requestedStartPage: requestedStartPage,
        requestedEndPage: requestedEndPage,
        isAi: isAi,
      );
      if (_allBlockRefs.isEmpty) {
        errorMessage = ocrNoticeOnFailure ??
            (fileExt == 'pdf' &&
                    originalLayout != null &&
                    PdfOcrFallbackService.findSparsePdfPageIndices(
                      originalLayout!,
                      startPage1Based: requestedStartPage,
                      endPage1Based: requestedEndPage,
                    ).isNotEmpty
                ? const MissingVisionKeyException().message
                : 'در محدوده صفحات انتخاب‌شده متنی برای ترجمه یافت نشد.');
        notifyListeners();
        return;
      }
    } else {
      _rebuildPendingBatchesFromCheckpoint(isAi: isAi);
    }

    await _executeTranslationLoop(
      prefs: prefs,
      baseUrl: baseUrl,
      apiKey: apiKey,
      modelId: modelId,
      customPrompt: customPrompt,
      translatorName: translatorName ?? prefs.docsTranslatorName,
      channelHandle: channelHandle ?? prefs.docsChannelHandle,
      includeTranslatorNote:
          includeTranslatorNote ?? prefs.docsIncludeTranslatorNote,
    );
  }

  /// Restores a saved JSON checkpoint from disk (even after app restart!) and resumes immediately.
  Future<void> resumeFromSavedCheckpoint({
    required TranslationCheckpoint checkpoint,
    required WorkspacePrefsState prefs,
    required String baseUrl,
    required String apiKey,
    required String modelId,
    required String customPrompt,
    String? translatorName,
    String? channelHandle,
    bool? includeTranslatorNote,
  }) async {
    if (translating) return;

    final validationError = _validateConfig(
      engine: prefs.docsEngine,
      provider: prefs.docsProvider,
      baseUrl: baseUrl,
      apiKey: apiKey,
      modelId: modelId,
    );
    if (validationError != null) {
      errorMessage = validationError;
      notifyListeners();
      return;
    }

    // Reconstruct full working pages, blocks, subtitle cues, and images strictly by index
    fileName = checkpoint.sourceFilename;
    fileExt = checkpoint.sourceFormat;
    rangeStart = checkpoint.rangeStart;
    rangeEnd = checkpoint.rangeEnd;
    translatedLayout = null;
    generatedFrontMatter = checkpoint.frontMatter;
    lastSavedResult = null;
    lastSavedExt = null;
    errorMessage = null;

    _workingImages = await _memoryService.loadExtractedImages(
      checkpoint.jobId,
      checkpoint.imageRefs,
    );

    final pageMap = <int, List<DocumentElement>>{};
    final origPageMap = <int, List<DocumentElement>>{};
    final cues = <SubtitleCue>[];
    final refs = <_BlockRef>[];
    final pageNumbersOrdered = <int>[];

    for (int i = 0; i < checkpoint.sourceBlocks.length; i++) {
      final meta = i < checkpoint.blockMeta.length
          ? checkpoint.blockMeta[i]
          : const CheckpointBlockMeta();
      final srcText = checkpoint.sourceBlocks[i];
      final existingTrans = checkpoint.translatedBlocks[i];
      final effectiveText =
          existingTrans.trim().isNotEmpty ? existingTrans : srcText;

      if (!pageMap.containsKey(meta.pageNumber)) {
        pageMap[meta.pageNumber] = <DocumentElement>[];
        origPageMap[meta.pageNumber] = <DocumentElement>[];
        pageNumbersOrdered.add(meta.pageNumber);
      }
      final pageIndex = pageNumbersOrdered.length - 1;
      final elemIndex = pageMap[meta.pageNumber]!.length;

      final label = DocItemLabel.values.firstWhere(
        (l) => l.name == meta.labelName,
        orElse: () => DocItemLabel.text,
      );

      origPageMap[meta.pageNumber]!.add(
        DocumentElement.textBlock(
          text: srcText,
          orig: srcText,
          fontSize: meta.fontSize,
          fontWeight: meta.fontWeight,
          fontStyle: meta.fontStyle,
          fontFamily: meta.fontFamily,
          label: label,
          readingOrder: i,
        ),
      );
      pageMap[meta.pageNumber]!.add(
        DocumentElement.textBlock(
          text: effectiveText,
          orig: srcText,
          fontSize: meta.fontSize,
          fontWeight: meta.fontWeight,
          fontStyle: meta.fontStyle,
          fontFamily: meta.fontFamily,
          language: existingTrans.trim().isNotEmpty ? prefs.docsTargetLang : '',
          label: label,
          readingOrder: i,
        ),
      );

      int? srtIndex;
      if ((fileExt == 'srt' || fileExt == 'vtt') &&
          meta.srtTimecode.isNotEmpty) {
        srtIndex = cues.length;
        cues.add(
          SubtitleCue(
            index: meta.srtIndex ?? (cues.length + 1),
            identifier: meta.srtIdentifier,
            timecode: meta.srtTimecode,
            text: srcText,
            translatedText: existingTrans,
          ),
        );
      }

      refs.add(
        _BlockRef(
          blockIndex: i,
          pageIndex: pageIndex,
          elementIndex: elemIndex,
          srtIndex: srtIndex,
          text: srcText,
        ),
      );
    }

    _workingPageElements = <List<DocumentElement>>[
      for (final pNum in pageNumbersOrdered) pageMap[pNum]!,
    ];
    _workingPages = <PageLayout>[
      for (int i = 0; i < pageNumbersOrdered.length; i++)
        PageLayout(
          pageNumber: pageNumbersOrdered[i],
          elements: _workingPageElements[i],
          pageWidth: 612,
          pageHeight: 792,
        ),
    ];
    originalLayout = DocumentLayout(
      pages: <PageLayout>[
        for (int i = 0; i < pageNumbersOrdered.length; i++)
          PageLayout(
            pageNumber: pageNumbersOrdered[i],
            elements: origPageMap[pageNumbersOrdered[i]]!,
            pageWidth: 612,
            pageHeight: 792,
          ),
      ],
      title: checkpoint.title,
      author: checkpoint.author,
      sourceFormat: checkpoint.sourceFormat,
      totalPages: math.max(1, pageNumbersOrdered.length),
      extractedImages: List<ExtractedImage>.from(_workingImages, growable: true),
    );
    subtitleCues = List<SubtitleCue>.from(cues, growable: true);
    _workingSubtitleCues = List<SubtitleCue>.from(cues, growable: true);
    _allBlockRefs = refs;
    _activeCheckpoint = checkpoint;
    _rebuildLivePreview();

    final isAi = prefs.docsEngine == DocsEngineMode.aiApi;
    _rebuildPendingBatchesFromCheckpoint(isAi: isAi);

    if (_batches.isEmpty) {
      final token = CancelToken();
      await _translateBookTitleAndRescueLeakedLines(
        prefs: prefs,
        baseUrl: baseUrl.trim(),
        apiKey: SimpleAiClient.sanitizeApiKey(apiKey),
        modelId: modelId.trim(),
        token: token,
      );
      await _generateAndAttachBookFrontMatter(
        prefs: prefs,
        baseUrl: baseUrl.trim(),
        apiKey: SimpleAiClient.sanitizeApiKey(apiKey),
        modelId: modelId.trim(),
        customPrompt: customPrompt,
        translatorName: translatorName ?? prefs.docsTranslatorName,
        channelHandle: channelHandle ?? prefs.docsChannelHandle,
        includeTranslatorNote:
            includeTranslatorNote ?? prefs.docsIncludeTranslatorNote,
        token: token,
      );
      await _generateAndAttachBookBackMatter(
        prefs: prefs,
        baseUrl: baseUrl.trim(),
        apiKey: SimpleAiClient.sanitizeApiKey(apiKey),
        modelId: modelId.trim(),
        customPrompt: customPrompt,
        includeLiteraryAnalysis: true,
        includeGlossary: true,
      );
      await _finalizeCompletedLayout(prefs.docsTargetLang);
      return;
    }

    await _executeTranslationLoop(
      prefs: prefs,
      baseUrl: baseUrl,
      apiKey: apiKey,
      modelId: modelId,
      customPrompt: customPrompt,
      translatorName: translatorName ?? prefs.docsTranslatorName,
      channelHandle: channelHandle ?? prefs.docsChannelHandle,
      includeTranslatorNote:
          includeTranslatorNote ?? prefs.docsIncludeTranslatorNote,
    );
  }

  Future<void> _initializeNewJob({
    required WorkspacePrefsState prefs,
    required String modelId,
    required int requestedStartPage,
    required int requestedEndPage,
    required bool isAi,
  }) async {
    final pages = List<PageLayout>.from(originalLayout!.pages, growable: true);
    final total = pages.length;
    final start = requestedStartPage.clamp(1, total);
    final end = requestedEndPage.clamp(start, total);
    rangeStart = start;
    rangeEnd = end;

    final rawSelectedPages =
        List<PageLayout>.from(pages.sublist(start - 1, end), growable: true);
    final bool isSubtitleDoc = fileExt == 'srt' || fileExt == 'vtt';
    final List<PageLayout> selectedPages =
        (!isSubtitleDoc && prefs.docsSkipDuplicateSourceToc)
            ? PdfLayoutParser.filterDuplicateTocPages(rawSelectedPages)
            : rawSelectedPages;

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

    // Slice & remap extracted images accurately across page-range and duplicate-TOC filtering
    final slicedImages = _remapImagesAfterPageSelection(
      originalPages: pages,
      filteredSelectedPages: selectedPages,
      originalImages: originalLayout!.extractedImages,
      startPage1Based: start,
      endPage1Based: end,
    );
    _workingImages = slicedImages;

    final sourceBlocks = <String>[];
    final initialTranslatedBlocks = <String>[];
    final blockMeta = <CheckpointBlockMeta>[];
    final refs = <_BlockRef>[];

    if ((fileExt == 'srt' || fileExt == 'vtt') && subtitleCues.isNotEmpty) {
      const cuesPerPage = 40;
      final startCue = (start - 1) * cuesPerPage;
      final endCue = math.min(end * cuesPerPage, subtitleCues.length);
      _workingSubtitleCues = List<SubtitleCue>.from(
        subtitleCues
            .sublist(startCue.clamp(0, subtitleCues.length), endCue)
            .map((c) => c.copy()),
        growable: true,
      );

      for (int i = 0; i < _workingSubtitleCues.length; i++) {
        final cue = _workingSubtitleCues[i];
        final clean = dehyphenateText(cue.text.trim());
        if (clean.isEmpty) continue;
        final pageIdx = i ~/ cuesPerPage;
        final elemIdx = i % cuesPerPage;
        final blockIdx = sourceBlocks.length;
        sourceBlocks.add(clean);
        initialTranslatedBlocks.add('');
        blockMeta.add(
          CheckpointBlockMeta(
            pageNumber: _workingPages[pageIdx].pageNumber,
            labelName: DocItemLabel.text.name,
            fontSize: 11.0,
            srtIndex: cue.index,
            srtIdentifier: cue.identifier,
            srtTimecode: cue.timecode,
          ),
        );
        refs.add(
          _BlockRef(
            blockIndex: blockIdx,
            pageIndex: pageIdx,
            elementIndex: elemIdx,
            srtIndex: i,
            text: clean,
          ),
        );
      }
    } else {
      for (int pi = 0; pi < _workingPageElements.length; pi++) {
        final elems = _workingPageElements[pi];
        for (int ei = 0; ei < elems.length; ei++) {
          final el = elems[ei];
          if (el is! TextBlock) continue;
          final cleaned = cleanPdfKerning(el.text.trim());
          if (cleaned.isEmpty) continue;

          final bool isRomanHeading =
              PdfLayoutParser.isStandaloneRomanNumeral(cleaned) &&
                  (el.label == DocItemLabel.sectionHeader ||
                      el.fontSize >= 14.5 ||
                      cleaned != 'I');

          final blockIdx = sourceBlocks.length;
          sourceBlocks.add(cleaned);
          initialTranslatedBlocks.add(isRomanHeading ? cleaned : '');
          if (isRomanHeading && el.label != DocItemLabel.sectionHeader) {
            elems[ei] = DocumentElement.textBlock(
              text: cleaned,
              orig: el.orig ?? cleaned,
              x: el.x,
              y: el.y,
              width: el.width,
              height: el.height,
              fontSize: el.fontSize,
              fontWeight: 'bold',
              fontStyle: el.fontStyle,
              fontFamily: el.fontFamily,
              color: el.color,
              language: el.language,
              label: DocItemLabel.sectionHeader,
              contentLayer: el.contentLayer,
              selfRef: el.selfRef,
              readingOrder: el.readingOrder,
            );
          }
          blockMeta.add(
            CheckpointBlockMeta(
              pageNumber: _workingPages[pi].pageNumber,
              labelName: isRomanHeading
                  ? DocItemLabel.sectionHeader.name
                  : el.label.name,
              fontSize: el.fontSize,
              fontWeight: el.fontWeight,
              fontStyle: el.fontStyle,
              fontFamily: el.fontFamily,
            ),
          );
          refs.add(
            _BlockRef(
              blockIndex: blockIdx,
              pageIndex: pi,
              elementIndex: ei,
              text: cleaned,
            ),
          );
        }
      }
    }

    _allBlockRefs = refs;
    if (refs.isEmpty) return;

    final jobId = TranslationMemoryService.buildJobId(
      fileName ?? 'document',
      sourceBlocks.length,
    );
    final imageRefs =
        await _memoryService.saveExtractedImages(jobId, _workingImages);

    final cp = TranslationCheckpoint(
      jobId: jobId,
      sourceFilename: fileName ?? 'document',
      sourceFormat: fileExt.isNotEmpty ? fileExt : originalLayout!.sourceFormat,
      title: originalLayout!.title,
      author: originalLayout!.author,
      totalBlocks: sourceBlocks.length,
      completedBlocks: 0,
      sourceBlocks: sourceBlocks,
      translatedBlocks: initialTranslatedBlocks,
      blockMeta: blockMeta,
      imageRefs: imageRefs,
      rangeStart: rangeStart,
      rangeEnd: rangeEnd,
      totalOriginalPages: total,
      engineMode: prefs.docsEngine.name,
      providerName: prefs.docsProvider.name,
      modelId: modelId.trim(),
      sourceLang: prefs.docsSourceLang,
      targetLang: prefs.docsTargetLang,
      status: TranslationCheckpointStatus.inProgress,
    );
    _activeCheckpoint = cp;
    await _memoryService.saveCheckpoint(cp);
    await refreshSavedCheckpoints();

    livePreviewBlocks = <String>[];
    translatedLayout = null;
    generatedFrontMatter = null;
    lastSavedResult = null;
    lastSavedExt = null;
    elapsedSeconds = 0;

    _rebuildPendingBatchesFromCheckpoint(isAi: isAi);
  }

  void _rebuildPendingBatchesFromCheckpoint({required bool isAi}) {
    final cp = _activeCheckpoint!;
    final maxBatchChars = isAi
        ? SimpleAiClient.defaultBatchMaxChars
        : GoogleTranslateDirectClient.maxCharsPerRequest;
    final maxBatchItems = isAi ? SimpleAiClient.defaultBatchMaxParagraphs : 5;

    final pendingRefs = <_BlockRef>[
      for (final ref in _allBlockRefs)
        if (ref.blockIndex < cp.translatedBlocks.length &&
            cp.translatedBlocks[ref.blockIndex].trim().isEmpty)
          ref,
    ];

    final isSrt = cp.sourceFormat == 'srt' || cp.sourceFormat == 'vtt';
    final batches = <_TranslationBatch>[];
    var curRefs = <_BlockRef>[];
    var curChars = 0;

    for (final ref in pendingRefs) {
      final clean = ref.text;
      final el = _workingPageElements[ref.pageIndex][ref.elementIndex];
      final isHeading = el is TextBlock &&
          (el.label == DocItemLabel.title ||
              el.label == DocItemLabel.sectionHeader ||
              el.label == DocItemLabel.subtitle);

      if (!isSrt && (clean.length > maxBatchChars || (!isAi && isHeading))) {
        if (curRefs.isNotEmpty) {
          batches.add(_TranslationBatch(refs: curRefs, isSrt: isSrt));
          curRefs = <_BlockRef>[];
          curChars = 0;
        }
        batches.add(_TranslationBatch(refs: [ref], isSrt: isSrt));
        continue;
      }

      if (curRefs.isNotEmpty &&
          (curRefs.length >= maxBatchItems ||
              curChars + clean.length + 2 > maxBatchChars)) {
        batches.add(_TranslationBatch(refs: curRefs, isSrt: isSrt));
        curRefs = <_BlockRef>[];
        curChars = 0;
      }
      curRefs.add(ref);
      curChars += clean.length + 2;
    }
    if (curRefs.isNotEmpty) {
      batches.add(_TranslationBatch(refs: curRefs, isSrt: isSrt));
    }

    _batches = batches;
    totalBatches = batches.length;
    completedBatches = 0;
    cp.recountCompleted();
    completedBlocksCount = cp.completedBlocks;
    totalBlocksCount = cp.totalBlocks;
    progress = cp.progress;
  }

  Future<void> _executeTranslationLoop({
    required WorkspacePrefsState prefs,
    required String baseUrl,
    required String apiKey,
    required String modelId,
    required String customPrompt,
    required String translatorName,
    required String channelHandle,
    required bool includeTranslatorNote,
  }) async {
    final cp = _activeCheckpoint!;
    final isAi = prefs.docsEngine == DocsEngineMode.aiApi;
    final cleanKey = SimpleAiClient.sanitizeApiKey(apiKey);
    final cleanModel = modelId.trim();
    final cleanUrl = baseUrl.trim();

    _lastRunPrefs = prefs;
    _lastRunBaseUrl = cleanUrl;
    _lastRunApiKey = cleanKey;
    _lastRunModelId = cleanModel;
    _lastRunCustomPrompt = customPrompt;
    _lastRunTranslatorName = translatorName;
    _lastRunChannelHandle = channelHandle;
    _lastRunIncludeTranslatorNote = includeTranslatorNote;

    _cancelToken?.cancel('Restarted');
    final token = CancelToken();
    _cancelToken = token;

    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!translating) return;
      elapsedSeconds++;
      notifyListeners();
    });

    translating = true;
    errorMessage = null;
    switchModelRequested = false;
    cp.status = TranslationCheckpointStatus.inProgress;
    cp.lastError = '';
    statusText = isAi
        ? _uiStrings.docsTranslatingAiStatus(
            prefs.docsProvider.displayName,
            cleanModel,
          )
        : _uiStrings.docsTranslatingGoogleStatus;
    notifyListeners();

    await BackgroundKeepAliveService.clearErrorAlert();
    await BackgroundKeepAliveService.ensureNotificationPermission();
    await BackgroundKeepAliveService.startOrUpdate(
      percent: (cp.progress * 100).round(),
      completedBatches: 0,
      totalBatches: totalBatches,
      completedBlocks: cp.completedBlocks,
      totalBlocks: cp.totalBlocks,
      strings: _uiStrings,
    );

    try {
      if (isAi) {
        await _runAiSequentialLoop(
          prefs: prefs,
          baseUrl: cleanUrl,
          apiKey: cleanKey,
          model: cleanModel,
          customPrompt: customPrompt,
          token: token,
        );
      } else {
        await _runGoogleConcurrentLoop(prefs: prefs, token: token);
      }

      if (token.isCancelled) return;
      await _translateBookTitleAndRescueLeakedLines(
        prefs: prefs,
        baseUrl: cleanUrl,
        apiKey: cleanKey,
        modelId: cleanModel,
        token: token,
      );
      if (token.isCancelled) return;
      await _generateAndAttachBookFrontMatter(
        prefs: prefs,
        baseUrl: cleanUrl,
        apiKey: cleanKey,
        modelId: cleanModel,
        customPrompt: customPrompt,
        translatorName: translatorName,
        channelHandle: channelHandle,
        includeTranslatorNote: includeTranslatorNote,
        token: token,
      );
      await _generateAndAttachBookBackMatter(
        prefs: prefs,
        baseUrl: cleanUrl,
        apiKey: cleanKey,
        modelId: cleanModel,
        customPrompt: customPrompt,
        includeLiteraryAnalysis: true,
        includeGlossary: true,
      );
      if (token.isCancelled) return;
      await _finalizeCompletedLayout(prefs.docsTargetLang);
    } on DioException catch (e, stackTrace) {
      if (e.type == DioExceptionType.cancel || token.isCancelled) {
        cp.status = TranslationCheckpointStatus.paused;
        await _memoryService.saveCheckpoint(cp);
        await refreshSavedCheckpoints();
        translating = false;
        statusText =
            _uiStrings.docsPausedSavedStatus(cp.completedBlocks, cp.totalBlocks);
        notifyListeners();
        return;
      }
      await _handleTranslationFailure(e, stackTrace, cp);
    } catch (e, stackTrace) {
      if (token.isCancelled) {
        cp.status = TranslationCheckpointStatus.paused;
        await _memoryService.saveCheckpoint(cp);
        await refreshSavedCheckpoints();
        translating = false;
        statusText =
            _uiStrings.docsPausedSavedStatus(cp.completedBlocks, cp.totalBlocks);
        notifyListeners();
        return;
      }
      await _handleTranslationFailure(e, stackTrace, cp);
    } finally {
      _timer?.cancel();
      translating = false;
      await BackgroundKeepAliveService.stop();
      notifyListeners();
    }
  }

  Future<void> _handleTranslationFailure(
    Object error,
    StackTrace stackTrace,
    TranslationCheckpoint cp,
  ) async {
    cp.recountCompleted();
    final isQuota = SimpleAiClient.isRateLimitError(error);
    final summary = SimpleAiClient.summarizeErrorForNotification(error);
    final pct = (cp.progress * 100).round();

    if (isQuota) {
      cp.status = TranslationCheckpointStatus.pausedQuota;
      final msg =
          _uiStrings.docsQuotaPausedStatus(cp.completedBlocks, cp.totalBlocks);
      cp.lastError = msg;
      await _memoryService.saveCheckpoint(cp);
      await refreshSavedCheckpoints();
      await BackgroundKeepAliveService.showErrorAlert(
        title: _uiStrings.notifErrorQuotaTitle,
        body: _uiStrings.notifErrorSavedBody(
          summary,
          cp.completedBlocks,
          cp.totalBlocks,
          pct,
        ),
        strings: _uiStrings,
      );
      translating = false;
      errorMessage = msg;
      statusText =
          _uiStrings.docsQuotaShortStatus(cp.completedBlocks, cp.totalBlocks);
      notifyListeners();
      return;
    }

    final readable = error is DioException
        ? SimpleAiClient.extractHttpError(
            error.response?.statusCode,
            error.response?.data,
            error.message,
          )
        : error.toString().replaceFirst('Exception: ', '');
    final firstFrame = _firstStackFrame(stackTrace);
    debugPrint('[DocsController] Failure: $readable\n$stackTrace');

    cp.status = TranslationCheckpointStatus.error;
    cp.lastError = readable;
    await _memoryService.saveCheckpoint(cp);
    await refreshSavedCheckpoints();

    await BackgroundKeepAliveService.showErrorAlert(
      title: SimpleAiClient.isTransientOverloadError(error)
          ? _uiStrings.notifErrorOverloadTitle
          : _uiStrings.notifErrorModelTitle,
      body: _uiStrings.notifErrorSavedBody(
        summary,
        cp.completedBlocks,
        cp.totalBlocks,
        pct,
      ),
      strings: _uiStrings,
    );

    translating = false;
    errorMessage =
        firstFrame.isNotEmpty ? '$readable\n($firstFrame)' : readable;
    statusText = _uiStrings.docsStoppedBatchStatus(completedBatches + 1);
    notifyListeners();
  }

  List<ExtractedImage> _remapImagesAfterPageSelection({
    required List<PageLayout> originalPages,
    required List<PageLayout> filteredSelectedPages,
    required List<ExtractedImage> originalImages,
    required int startPage1Based,
    required int endPage1Based,
  }) {
    final bool unchanged = startPage1Based == 1 &&
        endPage1Based == originalPages.length &&
        filteredSelectedPages.length == originalPages.length;
    if (unchanged) {
      int origBlocks = 0;
      int filtBlocks = 0;
      for (int i = 0; i < originalPages.length; i++) {
        origBlocks += originalPages[i].elements.whereType<TextBlock>().length;
        filtBlocks +=
            filteredSelectedPages[i].elements.whereType<TextBlock>().length;
      }
      if (origBlocks == filtBlocks) return originalImages;
    }

    // Build mapping from original global block index -> original 1-based page number & offset
    final blockToOrigPageNum = <int>[];
    final origPageStartBlock = <int, int>{};
    int cursor = 0;
    for (final op in originalPages) {
      origPageStartBlock[op.pageNumber] = cursor;
      final cnt = op.elements.whereType<TextBlock>().length;
      for (int k = 0; k < cnt; k++) {
        blockToOrigPageNum.add(op.pageNumber);
      }
      cursor += cnt;
    }

    final keptPageStartBlock = <int, int>{};
    final keptPageBlockCount = <int, int>{};
    final keptPageIndexByNum = <int, int>{};
    int keptCursor = 0;
    for (int fi = 0; fi < filteredSelectedPages.length; fi++) {
      final fp = filteredSelectedPages[fi];
      final cnt = fp.elements.whereType<TextBlock>().length;
      keptPageIndexByNum[fp.pageNumber] = fi;
      keptPageStartBlock[fp.pageNumber] = keptCursor;
      keptPageBlockCount[fp.pageNumber] = cnt;
      keptCursor += cnt;
    }

    final out = <ExtractedImage>[];
    for (int idx = 0; idx < originalImages.length; idx++) {
      final img = originalImages[idx];
      if (img.isCover) {
        if (startPage1Based == 1) out.add(img);
        continue;
      }
      final int origPageIdx = img.pageIndex >= 0 && img.pageIndex < originalPages.length
          ? img.pageIndex
          : (img.afterBlockIndex >= 0 &&
                  img.afterBlockIndex < blockToOrigPageNum.length
              ? (originalPages.indexWhere(
                  (p) => p.pageNumber == blockToOrigPageNum[img.afterBlockIndex],
                ))
              : 0);
      final int origPageNum = (origPageIdx >= 0 && origPageIdx < originalPages.length)
          ? originalPages[origPageIdx].pageNumber
          : 1;
      if (origPageNum < startPage1Based || origPageNum > endPage1Based) {
        continue;
      }

      int remappedAfter = -1;
      int remappedPageIdx = -1;
      if (keptPageStartBlock.containsKey(origPageNum)) {
        final origBase = origPageStartBlock[origPageNum] ?? 0;
        final keptBase = keptPageStartBlock[origPageNum] ?? 0;
        final keptCnt = keptPageBlockCount[origPageNum] ?? 0;
        final offset = math.max(0, img.afterBlockIndex - origBase);
        remappedAfter = keptCnt == 0
            ? keptBase - 1
            : keptBase + offset.clamp(0, keptCnt - 1);
        remappedPageIdx = keptPageIndexByNum[origPageNum] ?? -1;
      } else {
        // Source page (e.g. duplicate TOC) was filtered out; anchor right before next kept page
        int nearestEnd = -1;
        for (final fp in filteredSelectedPages) {
          if (fp.pageNumber < origPageNum) {
            final startB = keptPageStartBlock[fp.pageNumber] ?? 0;
            final cnt = keptPageBlockCount[fp.pageNumber] ?? 0;
            nearestEnd = startB + cnt - 1;
            remappedPageIdx = keptPageIndexByNum[fp.pageNumber] ?? -1;
          }
        }
        remappedAfter = nearestEnd;
      }

      out.add(
        ExtractedImage(
          bytes: img.bytes,
          isCover: false,
          afterBlockIndex: remappedAfter,
          mimeType: img.mimeType,
          name: img.name,
          width: img.width,
          height: img.height,
          id: img.resolvedId(idx),
          pageIndex: remappedPageIdx,
          caption: img.caption,
          tempFilePath: img.tempFilePath,
        ),
      );
    }
    return out;
  }

  /// Resolves book front-matter right before export, reflecting latest optional user credits.
  /// Returns `null` for subtitle files (`srt` / `vtt`) or before translation completes.
  BookFrontMatter? resolveFrontMatterForExport({
    required String targetLang,
    String translatorName = '',
    String channelHandle = '',
    bool includeTranslatorNote = false,
  }) {
    final layout = translatedLayout;
    if (layout == null) return null;
    final fmt = (fileExt.isNotEmpty ? fileExt : layout.sourceFormat).toLowerCase();
    if (fmt == 'srt' || fmt == 'vtt') return null;

    final base = generatedFrontMatter ??
        BookFrontMatter.fallbackFromLayout(
          layout,
          originalTitle: originalLayout?.title ?? layout.title,
          originalAuthor: originalLayout?.author ?? layout.author,
          targetLang: targetLang,
          chapterCount: BookFrontMatterService.countChapters(layout),
          translatorName: translatorName,
          channelHandle: channelHandle,
          includeTranslatorNote: includeTranslatorNote,
        );

    var resolved = base.withUserCredits(
      translatorName: translatorName,
      channelHandle: channelHandle,
      includeTranslatorNote: includeTranslatorNote,
    );
    if (includeTranslatorNote && !resolved.hasTranslatorNote) {
      final fallbackNote = BookFrontMatter.fallbackFromLayout(
        layout,
        originalTitle: originalLayout?.title ?? layout.title,
        originalAuthor: originalLayout?.author ?? layout.author,
        targetLang: targetLang,
        chapterCount: BookFrontMatterService.countChapters(layout),
        translatorName: translatorName,
        channelHandle: channelHandle,
        includeTranslatorNote: true,
      ).translatorNote;
      resolved = resolved.copyWith(translatorNote: fallbackNote);
    }
    return resolved;
  }

  Future<void> _generateAndAttachBookBackMatter({
    required WorkspacePrefsState prefs,
    required String baseUrl,
    required String apiKey,
    required String modelId,
    required String customPrompt,
    required bool includeLiteraryAnalysis,
    required bool includeGlossary,
  }) async {
    if (!includeLiteraryAnalysis && !includeGlossary) return;
    final layout = translatedLayout ?? originalLayout;
    if (layout == null) return;
    try {
      final client = SimpleAiClient();
      final router = SmartAiRouter(
        callPrimary: (prompt) => client.completeText(
          provider: prefs.docsProvider,
          baseUrl: baseUrl,
          apiKey: apiKey,
          model: modelId,
          systemPrompt: 'You are a literary editor.',
          userPrompt: prompt,
        ),
      );
      final sampleBuffer = StringBuffer();
      for (final page in layout.pages) {
        if (sampleBuffer.length >= 3500) break;
        for (final block in page.textBlocks) {
          if (sampleBuffer.length >= 3500) break;
          final txt = block.text.trim();
          if (txt.isNotEmpty) sampleBuffer.writeln(txt);
        }
      }
      // Back-matter service removed; handled inline via core translation prompts.
    } catch (e, st) {
      debugPrint('[BackMatter] Failed to generate back-matter: $e\n$st');
    }
  }

  Future<void> _generateAndAttachBookFrontMatter({
    required WorkspacePrefsState prefs,
    required String baseUrl,
    required String apiKey,
    required String modelId,
    required String customPrompt,
    required String translatorName,
    required String channelHandle,
    required bool includeTranslatorNote,
    required CancelToken token,
  }) async {
    final cp = _activeCheckpoint;
    if (cp == null || token.isCancelled) return;
    if (cp.sourceFormat == 'srt' || cp.sourceFormat == 'vtt') return;

    statusText = 'در حال آماده‌سازی جلد، شناسنامه و فهرست کتاب...';
    notifyListeners();

    final targetIsRtl = Languages.isRtlCode(prefs.docsTargetLang);
    final snapshotLayout = DocumentLayout(
      pages: [
        for (int i = 0; i < _workingPages.length; i++)
          PageLayout(
            pageNumber: _workingPages[i].pageNumber,
            elements: List<DocumentElement>.from(_workingPageElements[i]),
            pageWidth: _workingPages[i].pageWidth,
            pageHeight: _workingPages[i].pageHeight,
          ),
      ],
      title: cp.title,
      author: cp.author,
      sourceFormat: cp.sourceFormat,
      defaultDirection: targetIsRtl ? 'rtl' : 'ltr',
      extractedImages: List<ExtractedImage>.from(_workingImages),
    );

    final fmService = _frontMatterService ??
        BookFrontMatterService(
          aiClient: _aiClient,
          googleClient: _googleClient,
        );
    final bool promptWantsNote =
        BookFrontMatterService.customPromptRequestsNote(customPrompt);
    final bool wantsNote = includeTranslatorNote || promptWantsNote;

    if (cp.frontMatter != null &&
        (!wantsNote || cp.frontMatter!.hasTranslatorNote)) {
      final updated = cp.frontMatter!.withUserCredits(
        translatorName: translatorName,
        channelHandle: channelHandle,
        includeTranslatorNote: includeTranslatorNote,
      );
      cp.frontMatter = updated;
      generatedFrontMatter = updated;
      await _memoryService.saveCheckpoint(cp);
      return;
    }

    try {
      final generated = await fmService.generate(
        translatedLayout: snapshotLayout,
        originalLayout: originalLayout,
        engine: prefs.docsEngine,
        provider: prefs.docsProvider,
        baseUrl: baseUrl,
        apiKey: apiKey,
        modelId: modelId,
        customPrompt: customPrompt,
        sourceLang: prefs.docsSourceLang,
        targetLang: prefs.docsTargetLang,
        translatorName: translatorName,
        channelHandle: channelHandle,
        includeTranslatorNote: includeTranslatorNote,
        cancelToken: token,
      );
      cp.frontMatter = generated;
      generatedFrontMatter = generated;
      if ((cp.title.trim().isEmpty ||
              findUntranslatedLatinLineIndices(
                cp.title,
                targetLang: prefs.docsTargetLang,
              ).isNotEmpty) &&
          generated.titleTranslated.trim().isNotEmpty) {
        cp.title = generated.titleTranslated.trim();
      }
      await _memoryService.saveCheckpoint(cp);
    } catch (_) {
      final fallback = BookFrontMatter.fallbackFromLayout(
        snapshotLayout,
        originalTitle: originalLayout?.title ?? cp.title,
        originalAuthor: originalLayout?.author ?? cp.author,
        targetLang: prefs.docsTargetLang,
        chapterCount: BookFrontMatterService.countChapters(snapshotLayout),
        translatorName: translatorName,
        channelHandle: channelHandle,
        includeTranslatorNote: wantsNote,
      );
      cp.frontMatter = fallback;
      generatedFrontMatter = fallback;
      await _memoryService.saveCheckpoint(cp);
    }
  }

  Future<void> _finalizeCompletedLayout(String targetLang) async {
    final cp = _activeCheckpoint!;
    cp.recountCompleted();
    cp.status = TranslationCheckpointStatus.completed;
    await _memoryService.saveCheckpoint(cp);
    await refreshSavedCheckpoints();

    final targetIsRtl = Languages.isRtlCode(targetLang);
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

    translating = false;
    progress = 1.0;
    completedBlocksCount = cp.totalBlocks;
    totalBlocksCount = cp.totalBlocks;
    translatedLayout = DocumentLayout(
      pages: finalPages,
      title: cp.title,
      author: cp.author,
      sourceFormat: cp.sourceFormat,
      defaultDirection: targetIsRtl ? 'rtl' : 'ltr',
      extractedImages: List<ExtractedImage>.from(_workingImages, growable: true),
    );
    statusText = 'ترجمه با موفقیت کامل شد! (${cp.totalBlocks} پاراگراف)';
    notifyListeners();
  }

  /// Engine A (Google Translate Free): concurrency = 3 over <= 450-char chunks,
  /// auto-saving checkpoint after every completed batch.
  Future<void> _runGoogleConcurrentLoop({
    required WorkspacePrefsState prefs,
    required CancelToken token,
  }) async {
    int cursor = 0;
    const concurrency = 3;

    Future<void> worker() async {
      while (true) {
        if (token.isCancelled) return;
        final batchIdx = cursor++;
        if (batchIdx >= _batches.length) return;

        final batch = _batches[batchIdx];
        final inputParagraphs = batch.refs.map((r) => r.text).toList();

        final translatedParagraphs = await _googleClient.translateParagraphs(
          inputParagraphs,
          sourceLang: prefs.docsSourceLang,
          targetLang: prefs.docsTargetLang,
          concurrency: 1,
          cancelToken: token,
        );

        if (token.isCancelled) return;
        await _commitBatchOutputs(
          batch: batch,
          outputs: translatedParagraphs,
          targetLang: prefs.docsTargetLang,
        );
      }
    }

    final workerCount = math.min(concurrency, _batches.length);
    if (workerCount > 0) {
      await Future.wait(List.generate(workerCount, (_) => worker()));
    }
  }

  /// Engine B (BYOK AI API): <= 4,200-char batches, minimal prompt, 800ms pacing,
  /// smart 429 backoff (8s -> 15s -> 25s), auto-saving strictly by blockIndex after every batch.
  Future<void> _runAiSequentialLoop({
    required WorkspacePrefsState prefs,
    required String baseUrl,
    required String apiKey,
    required String model,
    required String customPrompt,
    required CancelToken token,
  }) async {
    final provider = prefs.docsProvider;
    final targetLang = prefs.docsTargetLang;
    final sourceLang = prefs.docsSourceLang;

    final targetName = Languages.findByCode(targetLang)?.name ?? targetLang;
    final cp = _activeCheckpoint!;
    final isSrtJob = cp.sourceFormat == 'srt' || cp.sourceFormat == 'vtt';
    final aiInlineByBlock = <int, List<String>>{};
    final aiPreStoryByBlock0 = <String>[];
    if (!isSrtJob && _workingImages.isNotEmpty && cp.sourceBlocks.isNotEmpty) {
      final maxBlockIdx = cp.sourceBlocks.length - 1;
      for (int idx = 0; idx < _workingImages.length; idx++) {
        final im = _workingImages[idx];
        if (im.isCover ||
            ExtractedImage.isJunkImage(
              im.name,
              im.bytes.length,
              width: im.width,
              height: im.height,
            )) {
          continue;
        }
        final tokenId = im.numericId ?? idx;
        final placeholder = '[[IMAGE_$tokenId]]';
        if (im.afterBlockIndex < 0) {
          aiPreStoryByBlock0.add(placeholder);
        } else {
          final targetIdx = im.afterBlockIndex.clamp(0, maxBlockIdx);
          aiInlineByBlock.putIfAbsent(targetIdx, () => []).add(placeholder);
        }
      }
    }

    final isRtlTarget = Languages.isRtlCode(targetLang);
    final systemPrompt = SimpleAiClient.buildDefaultSystemPrompt(
      targetLang: targetLang,
      targetName: targetName,
      customPrompt: customPrompt,
      hasImagePlaceholders:
          aiInlineByBlock.isNotEmpty || aiPreStoryByBlock0.isNotEmpty,
    );
    final baseStatusText =
        _uiStrings.docsTranslatingAiStatus(provider.displayName, model);

    // Adaptive concurrency: safe (2) for free-tier models, fast (4) for paid/high-RPM models.
    final bool isLikelyFreeModel = model.toLowerCase().contains(':free') ||
        (provider.name.toLowerCase().contains('gemini') &&
            !model.toLowerCase().contains('pro'));
    final int maxConcurrency = isLikelyFreeModel ? 2 : 4;

    Future<void> processBatch(int bIdx) async {
      if (token.isCancelled) return;
      final batch = _batches[bIdx];
      final inputs = <String>[
        for (final r in batch.refs)
          () {
            var txt = r.text;
            if (!batch.isSrt) {
              if (r.blockIndex == 0 && aiPreStoryByBlock0.isNotEmpty) {
                txt = '${aiPreStoryByBlock0.join('\n')}\n$txt';
              }
              final trailingImgs = aiInlineByBlock[r.blockIndex];
              if (trailingImgs != null && trailingImgs.isNotEmpty) {
                txt = '$txt\n${trailingImgs.join('\n')}';
              }
            }
            return txt;
          }(),
      ];

      List<String> outputs;
      if (inputs.length == 1 &&
          inputs.first.length > SimpleAiClient.defaultBatchMaxChars) {
        final parts = GoogleTranslateDirectClient.splitIntoBoundedChunks(
          inputs.first,
          SimpleAiClient.defaultBatchMaxChars,
        );
        final outParts = <String>[];
        for (int partIdx = 0; partIdx < parts.length; partIdx++) {
          if (token.isCancelled) return;
          if (partIdx > 0) {
            await _cancellableDelay(SimpleAiClient.interBatchDelay, token);
            if (token.isCancelled) return;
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
            cleanExportText(
              translated,
              isRtl: isRtlTarget,
              isSubtitle: batch.isSrt,
              targetLang: targetLang,
            ),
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
          cleanExportText(
            translated,
            isRtl: isRtlTarget,
            isSubtitle: batch.isSrt,
            targetLang: targetLang,
          ),
        ];
      } else if (batch.isSrt) {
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
              .map(
                (s) => cleanExportText(
                  s,
                  isRtl: isRtlTarget,
                  isSubtitle: true,
                  targetLang: targetLang,
                ),
              )
              .toList();
        } else {
          outputs = List<String>.filled(inputs.length, '', growable: true);
          for (int cueIdx = 0; cueIdx < inputs.length; cueIdx++) {
            if (token.isCancelled) return;
            await _cancellableDelay(SimpleAiClient.interBatchDelay, token);
            if (token.isCancelled) return;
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
            final polishedOne = cleanExportText(
              one,
              isRtl: isRtlTarget,
              isSubtitle: true,
              targetLang: targetLang,
            );
            outputs[cueIdx] = polishedOne;
            // Save checkpoint after every individual chunk in fallback mode
            await _persistSingleBlockOutput(
              ref: batch.refs[cueIdx],
              rawTranslated: polishedOne,
              targetLang: targetLang,
              isSrt: true,
            );
          }
          completedBatches++;
          return;
        }
      } else {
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
        final polished = cleanExportText(
          rawOut,
          isRtl: isRtlTarget,
          targetLang: targetLang,
        );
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

      // 1. Retry once if any translated block still contains >60% untranslated Latin letters,
      // 2. Also scan line-by-line (excluding parentheticals/footnotes/URLs/code) to catch
      // standalone leaked English lines like 'Into The Twilight', 'Heaven', etc.
      for (int i = 0; i < batch.refs.length && i < outputs.length; i++) {
        if (token.isCancelled) return;
        final srcText = batch.refs[i].text;
        var curOut = outputs[i];
        for (int attempt = 1; attempt <= 3; attempt++) {
          if (!hasExcessiveUntranslatedLatin(
                curOut,
                source: srcText,
                targetLang: targetLang,
              )) {
            break;
          }
          try {
            await _cancellableDelay(
              SimpleAiClient.interBatchDelay * attempt,
              token,
            );
            if (token.isCancelled) return;
            final retriedRaw = await _completeAiWithBackoff(
              provider: provider,
              baseUrl: baseUrl,
              apiKey: apiKey,
              model: model,
              systemPrompt: systemPrompt,
              userPrompt:
                  'Your previous output left untranslated English text. Translate EVERY sentence below completely into $targetName with natural grammar and zero leftover English prose (keep existing [[IMAGE_N]] or genuine footnote markers if present):\n\n${inputs[i]}',
              token: token,
              baseStatusText: baseStatusText,
            );
            final polishedRetry = cleanExportText(
              retriedRaw,
              isRtl: isRtlTarget,
              isSubtitle: batch.isSrt,
              targetLang: targetLang,
            );
            if (polishedRetry.isNotEmpty &&
                !hasExcessiveUntranslatedLatin(
                  polishedRetry,
                  source: srcText,
                  targetLang: targetLang,
                )) {
              curOut = polishedRetry;
              break;
            }
          } catch (_) {}
        }

        if (findUntranslatedLatinLineIndices(curOut, targetLang: targetLang)
            .isNotEmpty) {
          curOut = await _rescueBlockLeakedLines(
            curOut,
            targetLang: targetLang,
            targetName: targetName,
            isAi: true,
            provider: provider,
            baseUrl: baseUrl,
            apiKey: apiKey,
            model: model,
            sourceLang: sourceLang,
            token: token,
            baseStatusText: baseStatusText,
          );
        }
        outputs[i] = curOut;
        await _persistSingleBlockOutput(
          ref: batch.refs[i],
          rawTranslated: curOut,
          targetLang: targetLang,
          isSrt: batch.isSrt,
        );
      }

      if (token.isCancelled) return;
      completedBatches++;
      await BackgroundKeepAliveService.startOrUpdate(
        percent: (progress * 100).round(),
        completedBatches: completedBatches,
        totalBatches: totalBatches,
        completedBlocks: completedBlocksCount,
        totalBlocks: totalBlocksCount,
      );

      if (bIdx + 1 < _batches.length && !token.isCancelled) {
        await _cancellableDelay(
          isLikelyFreeModel
              ? SimpleAiClient.interBatchDelay
              : const Duration(milliseconds: 200),
          token,
        );
      }
    }

    int nextBatchIdx = 0;
    final workerCount = maxConcurrency.clamp(1, _batches.length);
    await Future.wait(
      List.generate(workerCount, (_) async {
        while (true) {
          if (token.isCancelled) return;
          final idx = nextBatchIdx++;
          if (idx >= _batches.length) return;
          await processBatch(idx);
        }
      }),
    );
  }

  Future<String> _rescueBlockLeakedLines(
    String blockText, {
    required String targetLang,
    required String targetName,
    required bool isAi,
    required SimpleProviderType provider,
    required String baseUrl,
    required String apiKey,
    required String model,
    required String sourceLang,
    required CancelToken token,
    required String baseStatusText,
  }) async {
    final leakedIndices =
        findUntranslatedLatinLineIndices(blockText, targetLang: targetLang);
    if (leakedIndices.isEmpty) return blockText;

    final isRtlTarget = Languages.isRtlCode(targetLang);
    final lines = blockText.split('\n');
    final sysPrompt =
        'Translate every line cleanly into natural $targetName. Keep the exact same line count and order. Never leave English sentences or single English lines untranslated. Output ONLY the translated lines.';

    Future<String?> translateLine(String rawLine) async {
      final cleanedInput = rawLine.trim();
      if (cleanedInput.isEmpty) return null;
      try {
        String out;
        if (isAi) {
          out = await _completeAiWithBackoff(
            provider: provider,
            baseUrl: baseUrl,
            apiKey: apiKey,
            model: model,
            systemPrompt: sysPrompt,
            userPrompt:
                'Translate cleanly into $targetName (output ONLY the translation):\n\n$cleanedInput',
            token: token,
            baseStatusText: baseStatusText,
          );
        } else {
          final res = await _googleClient.translateParagraphs(
            [cleanedInput],
            sourceLang: sourceLang,
            targetLang: targetLang,
            concurrency: 1,
            cancelToken: token,
          );
          out = res.isNotEmpty ? res.first : '';
        }
        final formatted = cleanExportText(
          out,
          isRtl: isRtlTarget,
          targetLang: targetLang,
        );
        if (formatted.isNotEmpty &&
            findUntranslatedLatinLineIndices(formatted, targetLang: targetLang, sourceText: cleanedInput)
                .isEmpty) {
          return formatted;
        }
      } catch (_) {}
      return null;
    }

    if (isAi && leakedIndices.length > 1 && leakedIndices.length <= 8) {
      try {
        final payload = leakedIndices.map((idx) => lines[idx].trim()).join('\n');
        final batchOut = await _completeAiWithBackoff(
          provider: provider,
          baseUrl: baseUrl,
          apiKey: apiKey,
          model: model,
          systemPrompt: sysPrompt,
          userPrompt:
              'Translate each of the ${leakedIndices.length} lines below cleanly into $targetName (1 input line = 1 output line):\n\n$payload',
          token: token,
          baseStatusText: baseStatusText,
        );
        final batchLines = batchOut
            .replaceAll('\r', '')
            .split('\n')
            .map(
              (s) => cleanExportText(
                s,
                isRtl: isRtlTarget,
                targetLang: targetLang,
              ),
            )
            .where((s) => s.isNotEmpty)
            .toList();
        if (batchLines.length == leakedIndices.length) {
          bool allClean = true;
          for (int k = 0; k < leakedIndices.length; k++) {
            final cand = batchLines[k];
            if (findUntranslatedLatinLineIndices(cand, targetLang: targetLang, sourceText: lines[leakedIndices[k]].trim())
                .isEmpty) {
              lines[leakedIndices[k]] = cand;
            } else {
              allClean = false;
            }
          }
          if (allClean) {
            return lines.join('\n');
          }
        }
      } catch (_) {}
    }

    final remaining = findUntranslatedLatinLineIndices(
      lines.join('\n'),
      targetLang: targetLang,
      sourceText: blockText,
    );
    for (final li in remaining.take(20)) {
      if (token.isCancelled) break;
      var fixed = await translateLine(lines[li]);
      if (fixed == null && isAi) {
        final cleanedIn = lines[li].trim();
        if (cleanedIn.isNotEmpty) {
          try {
            final res = await _googleClient.translateParagraphs(
              [cleanedIn],
              sourceLang: sourceLang,
              targetLang: targetLang,
              concurrency: 1,
              cancelToken: token,
            );
            if (res.isNotEmpty) {
              final fmt = cleanExportText(
                res.first,
                isRtl: isRtlTarget,
                targetLang: targetLang,
              );
              if (fmt.isNotEmpty &&
                  findUntranslatedLatinLineIndices(fmt, targetLang: targetLang, sourceText: cleanedIn)
                      .isEmpty) {
                fixed = fmt;
              }
            }
          } catch (_) {}
        }
      }
      if (fixed != null) {
        lines[li] = fixed;
      }
    }
    return lines.join('\n');
  }

  /// Translates untranslated Latin book titles (for PDF running headers & cover/EPUB metadata)
  /// and rescues any remaining leaked English lines across translated blocks before finalizing.
  Future<void> _translateBookTitleAndRescueLeakedLines({
    required WorkspacePrefsState prefs,
    required String baseUrl,
    required String apiKey,
    required String modelId,
    required CancelToken token,
  }) async {
    final cp = _activeCheckpoint;
    if (cp == null) return;
    final targetLang = prefs.docsTargetLang;
    final targetName = Languages.findByCode(targetLang)?.name ?? targetLang;
    final isRtlTarget = Languages.isRtlCode(targetLang);
    final isAi = prefs.docsEngine == DocsEngineMode.aiApi;
    final baseStatusText = isAi
        ? 'در حال بازبینی عنوان و خطوط باقیمانده...'
        : 'در حال بازبینی عنوان کتاب...';

    // 1. Translate English/source book title if target is non-Latin (so running header is Persian)
    final cleanedTitle = cp.title
        .replaceAll(
          RegExp(r'\.(pdf|epub|docx?|txt|md|srt|vtt|cbz|cbr)$', caseSensitive: false),
          '',
        )
        .replaceAll('_', ' ')
        .trim();
    if (cleanedTitle.isNotEmpty &&
        findUntranslatedLatinLineIndices(cleanedTitle, targetLang: targetLang)
            .isNotEmpty) {
      try {
        String rawTranslatedTitle = '';
        if (isAi && apiKey.isNotEmpty && baseUrl.isNotEmpty && modelId.isNotEmpty) {
          rawTranslatedTitle = await _completeAiWithBackoff(
            provider: prefs.docsProvider,
            baseUrl: baseUrl,
            apiKey: apiKey,
            model: modelId,
            systemPrompt:
                'Translate the book title cleanly into natural $targetName. Output ONLY the translated book title without quotes or extra text.',
            userPrompt: cleanedTitle,
            token: token,
            baseStatusText: baseStatusText,
          );
        } else if (!isAi) {
          final res = await _googleClient.translateParagraphs(
            [cleanedTitle],
            sourceLang: prefs.docsSourceLang,
            targetLang: targetLang,
            concurrency: 1,
            cancelToken: token,
          );
          if (res.isNotEmpty) rawTranslatedTitle = res.first;
        }
        final finalTitle = cleanExportText(
          rawTranslatedTitle.replaceAll(RegExp(r'[\r\n]+'), ' '),
          isRtl: isRtlTarget,
          targetLang: targetLang,
        ).trim();
        if (finalTitle.isNotEmpty &&
            findUntranslatedLatinLineIndices(finalTitle, targetLang: targetLang)
                .isEmpty) {
          cp.title = finalTitle;
        }
      } catch (_) {}
    }

    // 2. Final safety scan for any standalone English lines missed inside already-committed blocks
    final isSrt = cp.sourceFormat == 'srt' || cp.sourceFormat == 'vtt';
    if (!isSrt &&
        (!isAi || (apiKey.isNotEmpty && baseUrl.isNotEmpty && modelId.isNotEmpty))) {
      for (final ref in _allBlockRefs) {
        if (token.isCancelled || ref.blockIndex >= cp.translatedBlocks.length) {
          break;
        }
        final rawExisting = cp.translatedBlocks[ref.blockIndex];
        final existing = rawExisting.trim().isNotEmpty ? rawExisting : ref.text;
        if (existing.trim().isEmpty) continue;
        if (findUntranslatedLatinLineIndices(
          existing,
          targetLang: targetLang,
          sourceText: ref.text,
        ).isEmpty) {
          continue;
        }
        final rescued = await _rescueBlockLeakedLines(
          existing,
          targetLang: targetLang,
          targetName: targetName,
          isAi: isAi,
          provider: prefs.docsProvider,
          baseUrl: baseUrl,
          apiKey: apiKey,
          model: modelId,
          sourceLang: prefs.docsSourceLang,
          token: token,
          baseStatusText: baseStatusText,
        );
        String finalRescued = rescued;
        // Fallback: if a short/title block is still untranslated, force one direct Google Translate pass
        if (finalRescued == existing &&
            existing.trim().length <= 120 &&
            findUntranslatedLatinLineIndices(
              existing,
              targetLang: targetLang,
              sourceText: ref.text,
            ).isNotEmpty) {
          try {
            final gRes = await _googleClient.translateParagraphs(
              [existing.trim()],
              sourceLang: prefs.docsSourceLang,
              targetLang: targetLang,
              concurrency: 1,
              cancelToken: token,
            );
            if (gRes.isNotEmpty &&
                gRes.first.trim().isNotEmpty &&
                gRes.first.trim().toLowerCase() != existing.trim().toLowerCase()) {
              finalRescued = gRes.first.trim();
            }
          } catch (_) {}
        }
        if (finalRescued != rawExisting) {
          final cleanedOut = cleanExportText(
            finalRescued,
            isRtl: isRtlTarget,
            targetLang: targetLang,
          );
          cp.translatedBlocks[ref.blockIndex] = cleanedOut;
          final pageElems = _workingPageElements[ref.pageIndex];
          final origEl = pageElems[ref.elementIndex];
          if (origEl is TextBlock) {
            pageElems[ref.elementIndex] = DocumentElement.textBlock(
              text: cleanedOut,
              orig: origEl.orig ?? origEl.text,
              x: origEl.x,
              y: origEl.y,
              width: origEl.width,
              height: origEl.height,
              fontSize: origEl.fontSize,
              fontWeight: origEl.fontWeight,
              fontStyle: origEl.fontStyle,
              fontFamily: origEl.fontFamily,
              color: origEl.color,
              language: targetLang,
              label: origEl.label,
              contentLayer: origEl.contentLayer,
              selfRef: origEl.selfRef,
              readingOrder: origEl.readingOrder,
            );
          }
        }
      }
    }
    await _memoryService.saveCheckpoint(cp);
  }

  Future<void> _persistSingleBlockOutput({
    required _BlockRef ref,
    required String rawTranslated,
    required String targetLang,
    required bool isSrt,
  }) async {
    final cp = _activeCheckpoint!;
    final isRtlTarget = Languages.isRtlCode(targetLang);
    final translated = rawTranslated.trim().isEmpty
        ? ''
        : cleanExportText(
            rawTranslated.trim(),
            isRtl: isRtlTarget,
            isSubtitle: isSrt,
            targetLang: targetLang,
          );
    final finalOut = translated.isNotEmpty ? translated : '[ ]';

    if (ref.blockIndex < cp.translatedBlocks.length) {
      cp.translatedBlocks[ref.blockIndex] = translated;
    }
    if (ref.srtIndex != null && ref.srtIndex! < _workingSubtitleCues.length) {
      _workingSubtitleCues[ref.srtIndex!].translatedText = finalOut;
    }
    final pageElems = _workingPageElements[ref.pageIndex];
    final origEl = pageElems[ref.elementIndex];
    if (origEl is TextBlock) {
      pageElems[ref.elementIndex] = DocumentElement.textBlock(
        text: translated.isNotEmpty ? translated : origEl.text,
        orig: origEl.orig ?? origEl.text,
        x: origEl.x,
        y: origEl.y,
        width: origEl.width,
        height: origEl.height,
        fontSize: 11.0,
        fontWeight: origEl.fontWeight == 'bold' &&
                (origEl.label == DocItemLabel.title ||
                    origEl.label == DocItemLabel.sectionHeader)
            ? 'bold'
            : 'normal',
        fontStyle: origEl.fontStyle,
        fontFamily: origEl.fontFamily,
        color: origEl.color,
        language: targetLang,
        label: origEl.label,
        contentLayer: origEl.contentLayer,
        selfRef: origEl.selfRef,
        readingOrder: origEl.readingOrder,
      );
    }
    cp.recountCompleted();
    completedBlocksCount = cp.completedBlocks;
    totalBlocksCount = cp.totalBlocks;
    progress = cp.progress;
    _rebuildLivePreview();

    await _memoryService.saveCheckpoint(cp);
    await BackgroundKeepAliveService.startOrUpdate(
      percent: (progress * 100).round(),
      completedBatches: completedBatches,
      totalBatches: totalBatches,
      completedBlocks: completedBlocksCount,
      totalBlocks: totalBlocksCount,
    );
    notifyListeners();
  }

  Future<void> _commitBatchOutputs({
    required _TranslationBatch batch,
    required List<String> outputs,
    required String targetLang,
  }) async {
    final cp = _activeCheckpoint!;
    final isRtlTarget = Languages.isRtlCode(targetLang);
    for (int i = 0; i < batch.refs.length; i++) {
      final ref = batch.refs[i];
      final rawTranslated = i < outputs.length ? outputs[i].trim() : '';
      final translated = rawTranslated.isEmpty
          ? ''
          : cleanExportText(
              rawTranslated,
              isRtl: isRtlTarget,
              isSubtitle: batch.isSrt,
              targetLang: targetLang,
            );
      final finalOut = translated.isNotEmpty ? translated : '[ ]';

      // Strictly index-aligned write so resuming NEVER duplicates blocks
      if (ref.blockIndex < cp.translatedBlocks.length) {
        cp.translatedBlocks[ref.blockIndex] = translated;
      }

      if (ref.srtIndex != null && ref.srtIndex! < _workingSubtitleCues.length) {
        _workingSubtitleCues[ref.srtIndex!].translatedText = finalOut;
      }

      final pageElems = _workingPageElements[ref.pageIndex];
      final origEl = pageElems[ref.elementIndex];
      if (origEl is TextBlock) {
        pageElems[ref.elementIndex] = DocumentElement.textBlock(
          text: translated.isNotEmpty ? translated : origEl.text,
          orig: origEl.orig ?? origEl.text,
          x: origEl.x,
          y: origEl.y,
          width: origEl.width,
          height: origEl.height,
          fontSize: 11.0,
          fontWeight: origEl.fontWeight == 'bold' &&
                  (origEl.label == DocItemLabel.title ||
                      origEl.label == DocItemLabel.sectionHeader)
              ? 'bold'
              : 'normal',
          fontStyle: origEl.fontStyle,
          fontFamily: origEl.fontFamily,
          color: origEl.color,
          language: targetLang,
          label: origEl.label,
          contentLayer: origEl.contentLayer,
          selfRef: origEl.selfRef,
          readingOrder: origEl.readingOrder,
        );
      }
    }

    completedBatches++;
    cp.recountCompleted();
    completedBlocksCount = cp.completedBlocks;
    totalBlocksCount = cp.totalBlocks;
    progress = cp.progress;
    _rebuildLivePreview();

    await _memoryService.saveCheckpoint(cp);
    await BackgroundKeepAliveService.startOrUpdate(
      percent: (progress * 100).round(),
      completedBatches: completedBatches,
      totalBatches: totalBatches,
      completedBlocks: completedBlocksCount,
      totalBlocks: totalBlocksCount,
    );
    notifyListeners();
  }

  void _rebuildLivePreview() {
    final cp = _activeCheckpoint;
    if (cp == null) {
      livePreviewBlocks = <String>[];
      return;
    }
    final markerRegex = RegExp(
      r'\[\[\s*IMAGE[_\-\s]*[0-9۰-۹٠-٩]+\s*\]\]',
      caseSensitive: false,
    );
    livePreviewBlocks = <String>[
      for (final t in cp.translatedBlocks)
        if (t.replaceAll(markerRegex, '').trim().isNotEmpty)
          t.replaceAll(markerRegex, '').trim(),
    ];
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
      if (token.isCancelled) {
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
        final bool isRate = SimpleAiClient.isRateLimitError(error);
        final bool isOverload = SimpleAiClient.isTransientOverloadError(error);
        if (token.isCancelled ||
            retry >= backoffSeconds.length ||
            (!isRate && !isOverload)) {
          rethrow;
        }
        final waitSec = isOverload
            ? const [4, 10, 20][retry]
            : backoffSeconds[retry];
        statusText = isOverload
            ? _uiStrings.docsWaitOverloadStatus(waitSec)
            : _uiStrings.docsWaitRateLimitStatus(waitSec);
        notifyListeners();
        final cpCur = _activeCheckpoint;
        if (cpCur != null) {
          await BackgroundKeepAliveService.startOrUpdate(
            percent: (cpCur.progress * 100).round(),
            completedBatches: completedBatches,
            totalBatches: totalBatches,
            completedBlocks: cpCur.completedBlocks,
            totalBlocks: cpCur.totalBlocks,
            title: isOverload
                ? _uiStrings.notifWaitOverloadTitle
                : _uiStrings.notifWaitRateLimitTitle,
            strings: _uiStrings,
          );
        }
        await _cancellableDelay(Duration(seconds: waitSec), token);
        if (token.isCancelled) {
          throw DioException.requestCancelled(
            requestOptions: RequestOptions(path: baseUrl),
            reason: 'Cancelled by user',
          );
        }
        statusText = baseStatusText;
        notifyListeners();
      }
    }
  }

  Future<void> _cancellableDelay(Duration duration, CancelToken token) async {
    const step = Duration(milliseconds: 100);
    var remaining = duration;
    while (remaining > Duration.zero) {
      if (token.isCancelled) return;
      final slice = remaining < step ? remaining : step;
      await Future<void>.delayed(slice);
      remaining -= slice;
    }
  }

  String _buildAiUserPrompt(
    String text, {
    required String sourceLang,
    required String targetName,
    required int paragraphCount,
  }) {
    final cleanSrc = dehyphenateText(text);
    final srcHint =
        'all text (including foreign quotes)';
    if (paragraphCount <= 1) {
      return srcHint.isEmpty
          ? cleanSrc
          : 'Translate $srcHint to $targetName:\n\n$cleanSrc';
    }
    return 'Translate all $paragraphCount paragraphs (including any German/French/Italian quotes) to $targetName; keep blank lines:\n\n$cleanSrc';
  }

  static String _firstStackFrame(StackTrace stackTrace) {
    final lines = stackTrace
        .toString()
        .split('\n')
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();
    if (lines.isEmpty) return '';
    return lines.firstWhere(
      (l) => l.contains('package:holkimanyus/'),
      orElse: () => lines.first,
    );
  }
}
