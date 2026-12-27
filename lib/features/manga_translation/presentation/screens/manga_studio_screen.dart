import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

import '../../../../core/providers/nav_shell_provider.dart';
import '../../../../core/services/export_storage_helper.dart';
import '../../../../core/services/simple_translation_engine.dart';
import '../../../../core/services/workspace_prefs_provider.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../settings/presentation/providers/settings_provider.dart';
import '../../../settings/presentation/screens/settings_screen.dart';
import '../../data/manga_cleaner_service.dart';
import '../../data/manga_export_service.dart';
import '../../data/manga_loader_service.dart';
import '../../data/manga_memory_service.dart';
import '../../data/manga_typesetter_service.dart';
import '../../data/manga_vision_service.dart';
import '../../domain/models/manga_models.dart';

/// Screen 3: Simple BYOK Manga & Comic Translation Studio.
/// - Universal provider support (OpenRouter, Gemini, Groq, Mistral, Custom, etc.)
/// - Dedicated inline Vision API Key & Vision Model ID persisted in SharedPreferences
/// - Local bubble fill + strong text outline stroke (optional AI Inpainting toggle)
/// - Full-resolution Canvas RTL Persian auto-typesetter & tap-to-edit bubbles
class MangaStudioScreen extends ConsumerStatefulWidget {
  const MangaStudioScreen({super.key});

  @override
  ConsumerState<MangaStudioScreen> createState() => _MangaStudioScreenState();
}

class _MangaStudioScreenState extends ConsumerState<MangaStudioScreen>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  final _loader = MangaLoaderService();
  final _vision = MangaVisionService();
  final _cleaner = MangaCleanerService();
  final _typesetter = MangaTypesetterService();
  final _exporter = MangaExportService();
  final _memoryService = MangaMemoryService();
  final _pageController = PageController();

  String _chapterTitle = 'manga_chapter';
  List<MangaPageItem> _pages = [];
  int _currentPageIndex = 0;
  MangaCheckpoint? _activeCheckpoint;
  List<MangaCheckpoint> _savedCheckpoints = [];

  bool _loadingFiles = false;
  bool _runningPipeline = false;
  bool _isCancelled = false;
  bool _exporting = false;
  bool _showOriginal = false;
  String _activeStage = '';
  String _statusLine = '';
  int _processedCount = 0;
  MangaInpaintStats _runInpaintStats = const MangaInpaintStats();
  CancelToken? _cancelToken;

  @override
  void initState() {
    super.initState();
    _refreshSavedCheckpoints();
  }

  @override
  void dispose() {
    _cancelToken?.cancel('Screen disposed');
    _pageController.dispose();
    super.dispose();
  }

  Future<void> _refreshSavedCheckpoints() async {
    try {
      final list = await _memoryService.listCheckpoints(resumableOnly: true);
      if (!mounted) return;
      setState(() {
        _savedCheckpoints = List<MangaCheckpoint>.from(list, growable: true);
      });
    } catch (e) {
      debugPrint('[MangaStudio] Failed to load checkpoints: $e');
    }
  }

  Future<void> _resumeFromCheckpoint(MangaCheckpoint cp) async {
    if (_runningPipeline) return;
    setState(() {
      _loadingFiles = true;
      _statusLine = 'در حال بازیابی ${cp.sourceFilename} از حافظه مانگا...';
    });
    try {
      final loadedPages = await _memoryService.loadCheckpointPages(cp);
      if (!mounted) return;
      if (loadedPages.isEmpty) {
        await _memoryService.deleteCheckpoint(cp.chapterId);
        await _refreshSavedCheckpoints();
        setState(() {
          _loadingFiles = false;
          _statusLine = 'فایل‌های حافظه مانگا ناقص بود و پاک شد.';
        });
        return;
      }

      final firstPending = loadedPages.indexWhere(
        (p) => p.status != MangaPageStatus.done || p.renderedBytes == null,
      );
      final jumpIdx = firstPending >= 0 ? firstPending : 0;

      setState(() {
        _chapterTitle = cp.sourceFilename;
        _pages = List<MangaPageItem>.from(loadedPages, growable: true);
        _activeCheckpoint = cp;
        _currentPageIndex = jumpIdx;
        _processedCount = loadedPages
            .where((p) => p.status == MangaPageStatus.done)
            .length;
        _runInpaintStats = const MangaInpaintStats();
        _loadingFiles = false;
        _statusLine =
            'فصل بازیابی شد (${cp.completedPages} از ${cp.totalPages} صفحه تکمیل شده).';
      });
      if (_pageController.hasClients) {
        _pageController.jumpToPage(jumpIdx);
      }

      await _startPipeline(resume: true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadingFiles = false;
        _statusLine = 'خطا در بازیابی حافظه مانگا: $e';
      });
    }
  }

  Future<void> _deleteSavedCheckpoint(String chapterId) async {
    if (_activeCheckpoint?.chapterId == chapterId) {
      _activeCheckpoint = null;
    }
    await _memoryService.deleteCheckpoint(chapterId);
    await _refreshSavedCheckpoints();
  }

  Future<void> _importPages() async {
    if (_runningPipeline) return;
    setState(() {
      _loadingFiles = true;
      _statusLine = 'در حال بارگذاری صفحات مانگا/کمیک...';
    });
    try {
      final loaded = await _loader.pickAndLoad();
      if (loaded == null) {
        if (mounted) {
          setState(() {
            _loadingFiles = false;
            _statusLine = '';
          });
        }
        return;
      }
      if (!mounted) return;
      setState(() {
        _chapterTitle = loaded.chapterTitle;
        _pages = loaded.pages;
        _activeCheckpoint = null;
        _currentPageIndex = 0;
        _processedCount = 0;
        _activeStage = '';
        _runInpaintStats = const MangaInpaintStats();
        _loadingFiles = false;
        _statusLine = '${loaded.pages.length} صفحه آماده ترجمه است.';
      });
      if (_pageController.hasClients) {
        _pageController.jumpToPage(0);
      }
    } on UnsupportedComicArchiveException catch (e) {
      if (!mounted) return;
      setState(() {
        _loadingFiles = false;
        _statusLine = 'فرمت آرشیو RAR (.cbr) پشتیبانی نمی‌شود.';
      });
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('آرشیو RAR پشتیبانی نمی‌شود (${e.fileName})'),
          content: Text(e.message),
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('متوجه شدم'),
            ),
          ],
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadingFiles = false;
        _statusLine = 'خطا در ایمپورت: $e';
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('خطا در بارگذاری فایل: $e'),
          backgroundColor: AppTheme.error,
        ),
      );
    }
  }

  Future<void> _startPipeline({bool resume = false}) async {
    if (_pages.isEmpty || _runningPipeline) return;
    var prefs = ref.read(workspacePrefsProvider);
    var provider = prefs.mangaProvider;
    var baseUrl = prefs.mangaBaseUrl.trim();
    var apiKey = SimpleAiClient.sanitizeApiKey(prefs.mangaVisionApiKey);
    var modelId = SimpleAiClient.resolveVisionModelId(
      provider,
      prefs.mangaVisionModelId,
    );
    final keyMismatch =
        SimpleAiClient.validateProviderKeyMismatch(provider, apiKey);

    if (modelId.isEmpty ||
        keyMismatch != null ||
        (provider != SimpleProviderType.custom && apiKey.isEmpty) ||
        (provider == SimpleProviderType.custom && baseUrl.isEmpty)) {
      final saved = await _showApiSettingsModal(initialError: keyMismatch);
      if (!saved || !mounted) return;
      prefs = ref.read(workspacePrefsProvider);
      provider = prefs.mangaProvider;
      baseUrl = prefs.mangaBaseUrl.trim();
      apiKey = SimpleAiClient.sanitizeApiKey(prefs.mangaVisionApiKey);
      modelId = SimpleAiClient.resolveVisionModelId(
        provider,
        prefs.mangaVisionModelId,
      );
      if (modelId.isEmpty ||
          SimpleAiClient.validateProviderKeyMismatch(provider, apiKey) !=
              null ||
          (provider != SimpleProviderType.custom && apiKey.isEmpty) ||
          (provider == SimpleProviderType.custom && baseUrl.isEmpty)) {
        return;
      }
    }

    final sourceLanguage = prefs.mangaSourceLanguage;
    final targetLanguage = prefs.mangaTargetLanguage;
    final customPrompt = prefs.mangaCustomPrompt;

    // Reset done state only when user explicitly starts fresh (not resuming)
    if (!resume) {
      for (final p in _pages) {
        p.status = MangaPageStatus.pending;
        p.errorMessage = null;
        p.regions = <MangaTextRegion>[];
        p.cleanedBytes = null;
        p.renderedBytes = null;
        p.inpaintStats = null;
      }
      _activeCheckpoint = null;
      _runInpaintStats = const MangaInpaintStats();
    }

    // Create or update persistent Manga Memory checkpoint so zero done pages are lost
    if (_activeCheckpoint == null) {
      final chapterId =
          MangaMemoryService.buildChapterId(_chapterTitle, _pages.length);
      final initialRecords =
          await _memoryService.initializeChapterAssets(chapterId, _pages);
      _activeCheckpoint = MangaCheckpoint(
        chapterId: chapterId,
        sourceFilename: _chapterTitle,
        totalPages: _pages.length,
        completedPages: _pages
            .where((p) => p.status == MangaPageStatus.done)
            .length,
        pageStates: initialRecords,
        sourceLanguage: sourceLanguage,
        targetLanguage: targetLanguage,
        readingDirection: prefs.mangaReadingDirection.name,
        provider: provider.name,
        modelId: modelId,
        status: MangaCheckpointStatus.inProgress,
      );
      await _memoryService.saveCheckpoint(_activeCheckpoint!);
      await _refreshSavedCheckpoints();
    } else {
      _activeCheckpoint!.status = MangaCheckpointStatus.inProgress;
      _activeCheckpoint!.lastError = '';
      await _memoryService.saveCheckpoint(_activeCheckpoint!);
    }

    _cancelToken?.cancel('Restarted');
    final token = CancelToken();
    _cancelToken = token;

    final initialDoneCount =
        _pages.where((p) => p.status == MangaPageStatus.done).length;
    setState(() {
      _runningPipeline = true;
      _isCancelled = false;
      _processedCount = initialDoneCount;
      _activeStage = MangaPageStatus.detecting;
      _statusLine = resume && initialDoneCount > 0
          ? 'ادامه پردازش از صفحه ${initialDoneCount + 1}/${_pages.length}...'
          : 'شروع پردازش با ${provider.displayName} ($modelId)...';
    });

    bool pausedByQuota = false;

    try {
      for (int i = 0; i < _pages.length; i++) {
        if (_isCancelled || token.isCancelled || !mounted) break;
        final page = _pages[i];

        // Skip already-completed pages restored from Manga Memory (zero wasted tokens!)
        if (page.status == MangaPageStatus.done &&
            page.renderedBytes != null &&
            page.renderedBytes!.isNotEmpty) {
          continue;
        }

        try {
          setState(() {
            page.status = MangaPageStatus.detecting;
            page.errorMessage = null;
            _activeStage = MangaPageStatus.detecting;
            _statusLine =
                'صفحه ${i + 1}/${_pages.length}: تشخیص متن و ترجمه به ${MangaLanguages.shortCode(targetLanguage)}...';
          });
          if (_pageController.hasClients && _currentPageIndex != i) {
            _pageController.animateToPage(
              i,
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOut,
            );
          }

          final regions = await _vision.detectAndTranslatePage(
            imageBytes: page.originalBytes,
            provider: provider,
            baseUrl: baseUrl,
            apiKey: apiKey,
            modelId: modelId,
            readingDirection: prefs.mangaReadingDirection,
            sourceLanguage: sourceLanguage,
            targetLanguage: targetLanguage,
            customPrompt: customPrompt,
            cancelToken: token,
            onStatus: (msg) {
              if (!mounted || _isCancelled) return;
              setState(() => _statusLine = 'صفحه ${i + 1}: $msg');
            },
          );
          page.regions = regions;

          if (_isCancelled || token.isCancelled || !mounted) break;

          setState(() {
            page.status = prefs.mangaEnableAiInpainting &&
                    regions.any((r) => r.type.needsArtworkInpaint)
                ? MangaPageStatus.inpainting
                : MangaPageStatus.cleaning;
            _activeStage = page.status;
            _statusLine = 'صفحه ${i + 1}/${_pages.length}: پاک‌سازی بالن‌ها...';
          });

          final cleaned = await _cleaner.cleanPage(
            originalBytes: page.originalBytes,
            regions: regions,
            enableAiInpainting: prefs.mangaEnableAiInpainting,
            inpaintEngine: prefs.mangaInpaintEngine,
            inpaintApiKey: prefs.mangaInpaintApiKey,
            inpaintEndpoint: prefs.mangaInpaintEndpoint,
            inpaintModelId: prefs.mangaInpaintModelId,
            visionProvider: provider,
            visionApiKey: apiKey,
            cancelToken: token,
            onStatus: (msg) {
              if (!mounted || _isCancelled) return;
              setState(() => _statusLine = 'صفحه ${i + 1}: $msg');
            },
            onInpaintStats: (pageStats) {
              page.inpaintStats = pageStats;
              if (!mounted || _isCancelled) return;
              setState(() {
                _runInpaintStats = _runInpaintStats.merge(pageStats);
              });
            },
          );
          page.cleanedBytes = cleaned;

          if (_isCancelled || token.isCancelled || !mounted) break;

          setState(() {
            page.status = MangaPageStatus.typesetting;
            _activeStage = MangaPageStatus.typesetting;
            _statusLine =
                'صفحه ${i + 1}/${_pages.length}: حروف‌چینی در رزولوشن اصلی...';
          });

          final rendered = await _typesetter.renderPage(
            baseImageBytes: cleaned,
            regions: regions,
            targetLanguage: targetLanguage,
          );
          page.renderedBytes = rendered;
          page.status = MangaPageStatus.done;
          _processedCount =
              _pages.where((p) => p.status == MangaPageStatus.done).length;

          // Auto-save immediately after EVERY completed page
          if (_activeCheckpoint != null) {
            await _memoryService.saveCompletedPageAndCheckpoint(
              checkpoint: _activeCheckpoint!,
              page: page,
            );
            await _refreshSavedCheckpoints();
          }

          if (mounted) setState(() {});
        } catch (e) {
          if (_isCancelled ||
              token.isCancelled ||
              (e is DioException && e.type == DioExceptionType.cancel)) {
            break;
          }

          if (SimpleAiClient.isRateLimitError(e)) {
            pausedByQuota = true;
            page.status = MangaPageStatus.pending;
            if (_activeCheckpoint != null) {
              _activeCheckpoint!.status = MangaCheckpointStatus.pausedQuota;
              _activeCheckpoint!.recountCompleted();
              final completedPages = _activeCheckpoint!.completedPages;
              final totalPages = _activeCheckpoint!.totalPages;
              final quotaMsg =
                  '⏳ سهمیه رایگان تمام شد — پیشرفت ($completedPages از $totalPages صفحه) در حافظه مانگا ذخیره شد. فردا می‌توانید از صفحه ${completedPages + 1} ادامه دهید.';
              _activeCheckpoint!.lastError = quotaMsg;
              await _memoryService.saveCheckpoint(_activeCheckpoint!);
              await _refreshSavedCheckpoints();
              page.errorMessage = quotaMsg;
              if (mounted) {
                setState(() {
                  _processedCount = completedPages;
                  _statusLine = quotaMsg;
                });
              }
            } else {
              final quotaMsg =
                  '⏳ سهمیه رایگان تمام شد — پیشرفت ($_processedCount از ${_pages.length} صفحه) در حافظه مانگا ذخیره شد. فردا می‌توانید از صفحه ${_processedCount + 1} ادامه دهید.';
              page.errorMessage = quotaMsg;
              if (mounted) setState(() => _statusLine = quotaMsg);
            }
            break;
          }

          final readable = e is DioException
              ? SimpleAiClient.extractHttpError(
                  e.response?.statusCode,
                  e.response?.data,
                  e.message,
                )
              : e.toString().replaceFirst('Exception: ', '');
          page.status = MangaPageStatus.error;
          page.errorMessage = readable;
          if (_activeCheckpoint != null) {
            _activeCheckpoint!.status = MangaCheckpointStatus.error;
            _activeCheckpoint!.lastError = readable;
            await _memoryService.saveCheckpoint(_activeCheckpoint!);
            await _refreshSavedCheckpoints();
          }
          if (mounted) {
            setState(() => _statusLine = 'خطا در صفحه ${i + 1}: $readable');
          }
        }
      }

      if (!pausedByQuota && _activeCheckpoint != null) {
        if (_isCancelled || token.isCancelled) {
          _activeCheckpoint!.status = MangaCheckpointStatus.paused;
          await _memoryService.saveCheckpoint(_activeCheckpoint!);
        } else {
          final allDone = _pages.every((p) => p.status == MangaPageStatus.done);
          _activeCheckpoint!.status = allDone
              ? MangaCheckpointStatus.completed
              : MangaCheckpointStatus.error;
          await _memoryService.saveCheckpoint(_activeCheckpoint!);
        }
        await _refreshSavedCheckpoints();
      }

      if (mounted) {
        setState(() {
          _runningPipeline = false;
          _activeStage = pausedByQuota
              ? MangaPageStatus.pending
              : (_isCancelled ? '' : MangaPageStatus.done);
          if (!pausedByQuota) {
            _processedCount =
                _pages.where((p) => p.status == MangaPageStatus.done).length;
            _statusLine = _isCancelled
                ? 'پردازش متوقف شد — پیشرفت در حافظه ذخیره شد.'
                : 'پایان پردازش $_processedCount از ${_pages.length} صفحه.';
          }
        });
      }
    } finally {
      if (mounted) setState(() => _runningPipeline = false);
    }
  }

  Future<void> _rerenderPage(MangaPageItem page) async {
    final targetLanguage = ref.read(workspacePrefsProvider).mangaTargetLanguage;
    final base = page.cleanedBytes ?? page.originalBytes;
    final rendered = await _typesetter.renderPage(
      baseImageBytes: base,
      regions: page.regions,
      targetLanguage: targetLanguage,
    );
    if (!mounted) return;
    setState(() {
      page.renderedBytes = rendered;
    });
  }

  void _onImageTap(
    TapUpDetails details,
    BoxConstraints constraints,
    MangaPageItem page,
  ) {
    if (page.regions.isEmpty || _showOriginal) return;
    final imgW = page.width > 0 ? page.width.toDouble() : 1000.0;
    final imgH = page.height > 0 ? page.height.toDouble() : 1400.0;
    final boxW = constraints.maxWidth;
    final boxH = constraints.maxHeight;

    final scale = math.min(boxW / imgW, boxH / imgH);
    final displayW = imgW * scale;
    final displayH = imgH * scale;
    final offsetX = (boxW - displayW) / 2.0;
    final offsetY = (boxH - displayH) / 2.0;

    final localX = details.localPosition.dx - offsetX;
    final localY = details.localPosition.dy - offsetY;
    if (localX < 0 || localY < 0 || localX > displayW || localY > displayH) {
      return;
    }

    final normX = (localX / displayW) * 1000.0;
    final normY = (localY / displayH) * 1000.0;

    for (final region in page.regions) {
      if (normX >= region.xmin - 12 &&
          normX <= region.xmax + 12 &&
          normY >= region.ymin - 12 &&
          normY <= region.ymax + 12) {
        _openBubbleEditorSheet(page, region);
        return;
      }
    }
  }

  Future<void> _openBubbleEditorSheet(
    MangaPageItem page,
    MangaTextRegion region,
  ) async {
    final targetLanguage = ref.read(workspacePrefsProvider).mangaTargetLanguage;
    final isRtl = MangaLanguages.isRtlLanguage(targetLanguage);
    final controller = TextEditingController(text: region.translatedText);
    double tempScale = region.fontScaleOverride;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => Padding(
          padding: EdgeInsets.fromLTRB(
            18,
            16,
            18,
            MediaQuery.of(ctx).viewInsets.bottom + 20,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Chip(
                    label: Text('#${region.order} • ${region.type.labelFa}'),
                    visualDensity: VisualDensity.compact,
                  ),
                  const Spacer(),
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.pop(ctx),
                  ),
                ],
              ),
              if (region.originalText.isNotEmpty) ...[
                Text(
                  region.originalText,
                  style: Theme.of(ctx).textTheme.bodySmall,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 10),
              ],
              Directionality(
                textDirection: isRtl ? TextDirection.rtl : TextDirection.ltr,
                child: TextField(
                  controller: controller,
                  maxLines: 3,
                  style: TextStyle(
                    fontFamily: MangaLanguages.fontFamilyForLanguage(targetLanguage),
                    fontSize: 15,
                  ),
                  decoration: InputDecoration(
                    labelText:
                        'متن بالن (${MangaLanguages.shortCode(targetLanguage)})',
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  const Text('اندازه فونت:', style: TextStyle(fontSize: 12)),
                  const Spacer(),
                  IconButton.filledTonal(
                    onPressed: () {
                      setSheet(() {
                        tempScale = (tempScale - 0.1).clamp(0.5, 2.0);
                      });
                    },
                    icon: const Icon(Icons.remove, size: 18),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    child: Text(
                      '${(tempScale * 100).round()}%',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                  IconButton.filledTonal(
                    onPressed: () {
                      setSheet(() {
                        tempScale = (tempScale + 0.1).clamp(0.5, 2.0);
                      });
                    },
                    icon: const Icon(Icons.add, size: 18),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              FilledButton.icon(
                onPressed: () async {
                  region.translatedText = controller.text.trim();
                  region.fontScaleOverride = tempScale;
                  Navigator.pop(ctx);
                  await _rerenderPage(page);
                },
                icon: const Icon(Icons.check),
                label: const Text('اعمال و بازرندر فوری'),
              ),
            ],
          ),
        ),
      ),
    );
    controller.dispose();
  }

  Future<bool> _showApiSettingsModal({String? initialError}) async {
    final prefs = ref.read(workspacePrefsProvider);
    final modalNav = Navigator.of(context);
    final settingsSheet = RepaintBoundary(
      child: _MangaApiSettingsSheet(
        initialPrefs: prefs,
        initialError: initialError,
        cleaner: _cleaner,
        onOpenFreeModels: () {
          modalNav.pop(false);
          ref.read(navigationIndexProvider.notifier).setState(2);
        },
        onSavePrefs: ({
          required SimpleProviderType provider,
          required String baseUrl,
          required String visionApiKey,
          required String visionModelId,
          required String sourceLanguage,
          required String targetLanguage,
          required String customPrompt,
          required bool enableAiInpainting,
          required InpaintEngineType inpaintEngine,
          required String inpaintApiKey,
          required String inpaintModelId,
          required String inpaintEndpoint,
        }) async {
          await ref.read(workspacePrefsProvider.notifier).saveMangaSettings(
                provider: provider,
                baseUrl: baseUrl,
                visionApiKey: visionApiKey,
                visionModelId: visionModelId,
                sourceLanguage: sourceLanguage,
                targetLanguage: targetLanguage,
                customPrompt: customPrompt,
                enableAiInpainting: enableAiInpainting,
                inpaintEngine: inpaintEngine,
                inpaintApiKey: inpaintApiKey,
                inpaintModelId: inpaintModelId,
                inpaintEndpoint: inpaintEndpoint,
              );
          modalNav.pop(true);
        },
      ),
    );
    final didSave = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      elevation: 0,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => _KeyboardInsetContainer(child: settingsSheet),
    );
    return didSave == true;
  }

  Future<void> _exportAction(String mode) async {
    if (_pages.isEmpty || _exporting) return;
    final customDir = ref.read(exportDirectoryProvider);
    setState(() {
      _exporting = true;
      _statusLine = 'در حال آماده‌سازی خروجی ${mode.toUpperCase()}...';
    });

    try {
      if (mode == 'share') {
        await _exporter.shareSinglePage(
          _pages[_currentPageIndex],
          _chapterTitle,
        );
        if (mounted) {
          setState(() => _statusLine = 'صفحه جاری آماده اشتراک‌گذاری شد.');
        }
        return;
      }

      if (mode == 'png' || mode == 'jpg') {
        final savedList = await _exporter.savePagesAsSequence(
          pages: _pages,
          chapterTitle: _chapterTitle,
          format: mode,
          customDirectory: customDir,
          onProgress: (cur, total) {
            if (mounted) {
              setState(() => _statusLine = 'ذخیره تصویر $cur از $total...');
            }
          },
        );
        if (!mounted) return;
        final folderDisplay = savedList.isNotEmpty
            ? savedList.first.displayPath
            : 'Download/HailMary_Translations';
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '✅ ${savedList.length} تصویر ${mode.toUpperCase()} در پوشه ذخیره شد:\n$folderDisplay',
            ),
            backgroundColor: AppTheme.success,
          ),
        );
      } else if (mode == 'pdf') {
        final res = await _exporter.exportFullBleedPdf(
          pages: _pages,
          chapterTitle: _chapterTitle,
          customDirectory: customDir,
          onProgress: (cur, total) {
            if (mounted) {
              setState(
                () => _statusLine = 'ساخت PDF مانگا: صفحه $cur از $total...',
              );
            }
          },
        );
        if (!mounted) return;
        _showSavedDialog(res, 'pdf');
      } else if (mode == 'cbz') {
        final res = await _exporter.exportCbz(
          pages: _pages,
          chapterTitle: _chapterTitle,
          customDirectory: customDir,
          onProgress: (cur, total) {
            if (mounted) {
              setState(
                () => _statusLine = 'ساخت آرشیو CBZ: صفحه $cur از $total...',
              );
            }
          },
        );
        if (!mounted) return;
        _showSavedDialog(res, 'cbz');
      } else if (mode == 'zip') {
        final res = await _exporter.exportZip(
          pages: _pages,
          chapterTitle: _chapterTitle,
          customDirectory: customDir,
          onProgress: (cur, total) {
            if (mounted) {
              setState(
                () => _statusLine = 'ساخت آرشیو ZIP: صفحه $cur از $total...',
              );
            }
          },
        );
        if (!mounted) return;
        _showSavedDialog(res, 'zip');
      }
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
            content: Text('خطا در خروجی: $e'),
            backgroundColor: AppTheme.error,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  void _showSavedDialog(ExportSaveResult res, String ext) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('فایل با موفقیت ذخیره شد ✅'),
        content: Text(
          'نام: ${res.fileName}\nمسیر: ${res.displayPath}\nحجم: ${ExportStorageHelper.formatFileSize(res.sizeBytes)}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('بستن'),
          ),
          if (!res.savedPath.startsWith('content://') &&
              File(res.savedPath).existsSync())
            OutlinedButton.icon(
              onPressed: () async {
                Navigator.pop(ctx);
                await Share.shareXFiles(
                  [XFile(res.savedPath)],
                  subject: res.fileName,
                );
              },
              icon: const Icon(Icons.share, size: 17),
              label: const Text('اشتراک‌گذاری'),
            ),
          FilledButton.icon(
            onPressed: () async {
              Navigator.pop(ctx);
              try {
                await ExportStorageHelper.openFileWithSystem(res.savedPath, ext);
              } catch (e) {
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('خطا در باز کردن فایل: $e'),
                      backgroundColor: AppTheme.error,
                    ),
                  );
                }
              }
            },
            icon: const Icon(Icons.folder_open),
            label: const Text('باز کردن'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final prefs = ref.watch(workspacePrefsProvider);
    final activePage = _pages.isNotEmpty
        ? _pages[_currentPageIndex.clamp(0, _pages.length - 1)]
        : null;

    return Scaffold(
      appBar: AppBar(
        title: const Text('استودیو مانگا و کمیک'),
        actions: [
          IconButton(
            icon: const Icon(Icons.add_photo_alternate_outlined),
            tooltip: 'ایمپورت تصاویر / CBZ / ZIP / PDF',
            onPressed: _runningPipeline ? null : _importPages,
          ),
          IconButton(
            icon: const Icon(Icons.tune_rounded),
            tooltip: 'تنظیمات Vision API مانگا',
            onPressed: _showApiSettingsModal,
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
      body: Column(
        children: [
          _buildTopControlsBar(prefs),
          if (!_runningPipeline && _savedCheckpoints.isNotEmpty)
            _buildMangaMemoryCard(),
          if (_runningPipeline || _statusLine.isNotEmpty)
            _buildPipelineTracker(),
          Expanded(
            child: _loadingFiles
                ? const Center(child: CircularProgressIndicator())
                : _pages.isEmpty
                    ? _buildEmptyState(prefs)
                    : _buildViewerArea(activePage!),
          ),
          if (_pages.isNotEmpty) _buildBottomActionBar(activePage!),
        ],
      ),
    );
  }

  Widget _buildMangaMemoryCard() {
    final colors = Theme.of(context).colorScheme;
    final cp = _savedCheckpoints.first;
    final isQuota = cp.status == MangaCheckpointStatus.pausedQuota;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: isQuota
            ? Colors.orange.withOpacity(0.14)
            : colors.primaryContainer.withOpacity(0.32),
        border: Border(
          bottom: BorderSide(
            color: isQuota
                ? Colors.orange.withOpacity(0.45)
                : colors.primary.withOpacity(0.35),
          ),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(
                Icons.history_rounded,
                size: 16,
                color: isQuota ? Colors.orange.shade800 : colors.primary,
              ),
              const SizedBox(width: 6),
              const Expanded(
                child: Text(
                  'ادامه ترجمه مانگا از حافظه',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
                ),
              ),
              Text(
                '${cp.completedPages} از ${cp.totalPages} صفحه',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: isQuota ? Colors.orange.shade800 : colors.primary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      cp.sourceFilename,
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w500,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 4),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(3),
                      child: LinearProgressIndicator(
                        value: cp.progress,
                        minHeight: 4,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              FilledButton.tonal(
                onPressed:
                    _loadingFiles ? null : () => _resumeFromCheckpoint(cp),
                style: FilledButton.styleFrom(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  visualDensity: VisualDensity.compact,
                ),
                child: const Text('▶ ادامه', style: TextStyle(fontSize: 11.5)),
              ),
              const SizedBox(width: 4),
              OutlinedButton(
                onPressed: _loadingFiles
                    ? null
                    : () => _deleteSavedCheckpoint(cp.chapterId),
                style: OutlinedButton.styleFrom(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                  visualDensity: VisualDensity.compact,
                ),
                child: const Text('🗑 حذف', style: TextStyle(fontSize: 11.5)),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildTopControlsBar(WorkspacePrefsState prefs) {
    final colors = Theme.of(context).colorScheme;
    final effectiveModel = prefs.mangaVisionModelId.trim().isNotEmpty
        ? prefs.mangaVisionModelId.trim()
        : prefs.mangaProvider.defaultVisionModelId;
    final hasVisionReady = effectiveModel.isNotEmpty &&
        (prefs.mangaProvider == SimpleProviderType.custom ||
            prefs.mangaVisionApiKey.trim().isNotEmpty);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 8),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        border: Border(bottom: BorderSide(color: colors.outlineVariant)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: _showApiSettingsModal,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              decoration: BoxDecoration(
                color: hasVisionReady
                    ? colors.primaryContainer.withOpacity(0.45)
                    : colors.errorContainer.withOpacity(0.45),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                children: [
                  Icon(
                    hasVisionReady
                        ? Icons.remove_red_eye_outlined
                        : Icons.vpn_key_outlined,
                    size: 16,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      hasVisionReady
                          ? '${prefs.mangaProvider.displayName} • $effectiveModel'
                          : 'کلید و مدل Vision مانگا را اینجا تنظیم کنید',
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const Text('تنظیم API', style: TextStyle(fontSize: 11)),
                ],
              ),
            ),
          ),
          const SizedBox(height: 6),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                ActionChip(
                  avatar: const Icon(Icons.translate_rounded, size: 14),
                  label: Text(
                    '${MangaLanguages.shortCode(prefs.mangaSourceLanguage)} ← ${MangaLanguages.shortCode(prefs.mangaTargetLanguage)}'
                    '${prefs.mangaCustomPrompt.trim().isNotEmpty ? ' • پرامپت' : ''}',
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  onPressed: _runningPipeline ? null : _showApiSettingsModal,
                  visualDensity: VisualDensity.compact,
                ),
                const SizedBox(width: 6),
                ChoiceChip(
                  label: const Text('🇯🇵 مانگا (راست به چپ)',
                      style: TextStyle(fontSize: 11)),
                  selected:
                      prefs.mangaReadingDirection == ReadingDirection.mangaRtl,
                  onSelected: _runningPipeline
                      ? null
                      : (_) => ref
                          .read(workspacePrefsProvider.notifier)
                          .saveMangaSettings(
                            readingDirection: ReadingDirection.mangaRtl,
                          ),
                  visualDensity: VisualDensity.compact,
                ),
                const SizedBox(width: 6),
                ChoiceChip(
                  label: const Text('🇺🇸 کمیک (چپ به راست)',
                      style: TextStyle(fontSize: 11)),
                  selected:
                      prefs.mangaReadingDirection == ReadingDirection.comicLtr,
                  onSelected: _runningPipeline
                      ? null
                      : (_) => ref
                          .read(workspacePrefsProvider.notifier)
                          .saveMangaSettings(
                            readingDirection: ReadingDirection.comicLtr,
                          ),
                  visualDensity: VisualDensity.compact,
                ),
                const SizedBox(width: 6),
                FilterChip(
                  label: const Text('✨ AI Inpaint',
                      style: TextStyle(fontSize: 11)),
                  selected: prefs.mangaEnableAiInpainting,
                  onSelected: _runningPipeline
                      ? null
                      : (v) => ref
                          .read(workspacePrefsProvider.notifier)
                          .saveMangaSettings(enableAiInpainting: v),
                  visualDensity: VisualDensity.compact,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _showInpaintStatsDialog(MangaInpaintStats stats) {
    final prefs = ref.read(workspacePrefsProvider);
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text(
          'گزارش مرحله ۳: بازسازی تصویر',
          style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
        ),
        content: SelectableText(
          'موتور: ${prefs.mangaInpaintEngine.labelFa}\n'
          'مدل سفارشی: ${prefs.mangaInpaintModelId.trim().isNotEmpty ? prefs.mangaInpaintModelId.trim() : 'پیش‌فرض (${MangaCleanerService.geminiImageModels.first})'}\n'
          'مدل‌های Gemini: ${MangaCleanerService.geminiImageModels.join(' -> ')}\n'
          'کل نواحی SFX / شناور / عنوان: ${stats.totalArtRegions}\n'
          'موفق با AI: ${stats.aiSucceeded}\n'
          'فالبک نرم محلی: ${stats.localFallback}'
          '${stats.modelUsed != null ? '\nمدل استفاده‌شده: ${stats.modelUsed}' : ''}'
          '${stats.lastErrorCode != null ? '\nآخرین کد خطا: HTTP ${stats.lastErrorCode}' : ''}'
          '${stats.lastErrorMessage?.isNotEmpty == true ? '\nجزئیات: ${stats.lastErrorMessage}' : ''}',
          style: const TextStyle(fontSize: 12.5, height: 1.5),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('بستن'),
          ),
        ],
      ),
    );
  }

  String _formatInpaintBadge(MangaInpaintStats stats) {
    if (stats.aiSucceeded > 0 && stats.localFallback == 0) {
      return '${stats.aiSucceeded} AI';
    }
    final base = '${stats.aiSucceeded} AI / ${stats.localFallback} محلی';
    if (stats.lastErrorCode != null) {
      return '$base • ${stats.lastErrorCode}';
    }
    if (stats.skippedNoKey) {
      return '$base • بدون کلید';
    }
    return base;
  }

  Widget _buildPipelineTracker() {
    final colors = Theme.of(context).colorScheme;
    final stages = [
      (MangaPageStatus.detecting, '۱. Vision OCR و ترجمه'),
      (MangaPageStatus.cleaning, '۲. پاک‌سازی بالن'),
      (MangaPageStatus.inpainting, '۳. بازسازی تصویر'),
      (MangaPageStatus.typesetting, '۴. حروف‌چینی فارسی'),
    ];
    final hasInpaintSummary = _runInpaintStats.totalArtRegions > 0;
    final hasInpaintWarn = _runInpaintStats.lastErrorCode != null ||
        _runInpaintStats.skippedNoKey;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHighest.withOpacity(0.5),
        border: Border(bottom: BorderSide(color: colors.outlineVariant)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: stages.map((s) {
                final active = _activeStage == s.$1;
                final done = _activeStage == MangaPageStatus.done;
                final isInpaintStep = s.$1 == MangaPageStatus.inpainting;
                final showStepBadge = isInpaintStep && hasInpaintSummary;

                final pill = Container(
                  margin: const EdgeInsets.only(right: 6),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: active
                        ? colors.primary
                        : (done
                            ? (showStepBadge && hasInpaintWarn
                                ? Colors.orange.withOpacity(0.16)
                                : Colors.green.withOpacity(0.2))
                            : colors.surface),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: active
                          ? colors.primary
                          : (done
                              ? (showStepBadge && hasInpaintWarn
                                  ? Colors.orange
                                  : Colors.green)
                              : colors.outlineVariant),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        s.$2,
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight:
                              active ? FontWeight.bold : FontWeight.w500,
                          color: active
                              ? colors.onPrimary
                              : (done ? Colors.greenAccent : colors.onSurface),
                        ),
                      ),
                      if (showStepBadge) ...[
                        const SizedBox(width: 5),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 5,
                            vertical: 1,
                          ),
                          decoration: BoxDecoration(
                            color: active
                                ? colors.onPrimary.withOpacity(0.2)
                                : (hasInpaintWarn
                                    ? Colors.orange.withOpacity(0.22)
                                    : Colors.green.withOpacity(0.22)),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            _formatInpaintBadge(_runInpaintStats),
                            style: TextStyle(
                              fontSize: 9.5,
                              fontWeight: FontWeight.bold,
                              color: active
                                  ? colors.onPrimary
                                  : (hasInpaintWarn
                                      ? Colors.orange.shade300
                                      : Colors.greenAccent),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                );

                if (showStepBadge) {
                  return InkWell(
                    borderRadius: BorderRadius.circular(20),
                    onTap: () => _showInpaintStatsDialog(_runInpaintStats),
                    child: pill,
                  );
                }
                return pill;
              }).toList(),
            ),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              if (_runningPipeline)
                const Padding(
                  padding: EdgeInsets.only(right: 8),
                  child: SizedBox(
                    width: 12,
                    height: 12,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                ),
              Expanded(
                child: Text(
                  _statusLine,
                  style: TextStyle(color: colors.onSurfaceVariant, fontSize: 11),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (_runningPipeline)
                TextButton(
                  onPressed: () {
                    _isCancelled = true;
                    _cancelToken?.cancel('Cancelled by user');
                  },
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    foregroundColor: Colors.redAccent,
                  ),
                  child: const Text('لغو', style: TextStyle(fontSize: 11)),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState(WorkspacePrefsState prefs) {
    final colors = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.auto_fix_high_rounded,
              size: 48,
              color: colors.primary,
            ),
            const SizedBox(height: 16),
            const Text(
              'استودیو ترجمه مانگا و کمیک',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              'تصاویر (JPG, PNG, WebP, BMP, GIF)، آرشیو (CBZ, ZIP, CBR) یا PDF مانگا را انتخاب کنید. با هر ارائه‌دهنده Vision (OpenRouter، Gemini، Groq، Mistral، Custom و...) کار می‌کند.',
              style: TextStyle(color: colors.onSurfaceVariant, fontSize: 12.5),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: _importPages,
              icon: const Icon(Icons.upload_file),
              label: const Text('انتخاب تصاویر، CBZ/ZIP یا PDF'),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: _showApiSettingsModal,
              icon: const Icon(Icons.vpn_key_outlined, size: 17),
              label: const Text('تنظیم کلید و مدل Vision'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildViewerArea(MangaPageItem activePage) {
    return Stack(
      children: [
        PageView.builder(
          controller: _pageController,
          itemCount: _pages.length,
          onPageChanged: (idx) => setState(() {
            _currentPageIndex = idx;
            _showOriginal = false;
          }),
          itemBuilder: (context, idx) {
            final page = _pages[idx];
            final bytesToShow =
                _showOriginal ? page.originalBytes : page.displayBytes;
            return LayoutBuilder(
              builder: (context, constraints) => GestureDetector(
                onTapUp: (details) => _onImageTap(details, constraints, page),
                child: InteractiveViewer(
                  minScale: 1.0,
                  maxScale: 4.5,
                  child: Center(
                    child: Image.memory(
                      bytesToShow,
                      fit: BoxFit.contain,
                      gaplessPlayback: true,
                    ),
                  ),
                ),
              ),
            );
          },
        ),
        Positioned(
          top: 10,
          left: 12,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: Colors.black.withOpacity(0.65),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Text(
              '${_currentPageIndex + 1} / ${_pages.length}'
              '${_showOriginal ? ' • اصلی' : ''}',
              style: const TextStyle(color: Colors.white, fontSize: 11),
            ),
          ),
        ),
        if (activePage.renderedBytes != null)
          Positioned(
            top: 10,
            right: 12,
            child: GestureDetector(
              onTapDown: (_) => setState(() => _showOriginal = true),
              onTapUp: (_) => setState(() => _showOriginal = false),
              onTapCancel: () => setState(() => _showOriginal = false),
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: _showOriginal
                      ? AppTheme.accent
                      : Colors.black.withOpacity(0.7),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: Colors.white24),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.visibility_outlined,
                        size: 15, color: Colors.white),
                    SizedBox(width: 5),
                    Text(
                      'نگه‌دار برای مقایسه',
                      style: TextStyle(color: Colors.white, fontSize: 11),
                    ),
                  ],
                ),
              ),
            ),
          ),
        if (activePage.status == MangaPageStatus.error &&
            activePage.errorMessage != null)
          Positioned(
            bottom: 12,
            left: 12,
            right: 12,
            child: Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppTheme.error.withOpacity(0.92),
                borderRadius: BorderRadius.circular(10),
              ),
              child: SelectableText(
                activePage.errorMessage!,
                style: const TextStyle(color: Colors.white, fontSize: 11.5),
                maxLines: 4,
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildBottomActionBar(MangaPageItem activePage) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border(top: BorderSide(color: colors.outlineVariant)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (activePage.regions.isNotEmpty) ...[
            SizedBox(
              height: 30,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: activePage.regions.length,
                separatorBuilder: (_, __) => const SizedBox(width: 6),
                itemBuilder: (_, idx) {
                  final r = activePage.regions[idx];
                  return ActionChip(
                    label: Text(
                      '#${r.order} ${r.type.labelFa}',
                      style: const TextStyle(fontSize: 10),
                    ),
                    visualDensity: VisualDensity.compact,
                    onPressed: () => _openBubbleEditorSheet(activePage, r),
                  );
                },
              ),
            ),
            const SizedBox(height: 8),
          ],
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: _runningPipeline
                      ? null
                      : () => _startPipeline(resume: false),
                  icon: const Icon(Icons.play_arrow_rounded, size: 19),
                  label: Text(
                    _runningPipeline ? 'در حال پردازش...' : 'شروع ترجمه مانگا',
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
              ),
              if (!_runningPipeline &&
                  _pages.any((p) => p.status == MangaPageStatus.done) &&
                  _pages.any((p) => p.status != MangaPageStatus.done)) ...[
                const SizedBox(width: 6),
                FilledButton.tonalIcon(
                  onPressed: () => _startPipeline(resume: true),
                  icon: const Icon(Icons.fast_forward_rounded, size: 18),
                  label: Text(
                    'ادامه (${_pages.where((p) => p.status == MangaPageStatus.done).length}/${_pages.length})',
                    style: const TextStyle(fontSize: 11.5),
                  ),
                ),
              ],
              const SizedBox(width: 8),
              PopupMenuButton<String>(
                enabled: !_exporting && !_runningPipeline,
                onSelected: _exportAction,
                itemBuilder: (_) => const [
                  PopupMenuItem(
                    value: 'pdf',
                    child: Text('ساخت PDF مانگا (.pdf)'),
                  ),
                  PopupMenuItem(
                    value: 'cbz',
                    child: Text('ساخت آرشیو CBZ (.cbz)'),
                  ),
                  PopupMenuItem(
                    value: 'zip',
                    child: Text('ساخت آرشیو ZIP (.zip)'),
                  ),
                  PopupMenuItem(
                    value: 'png',
                    child: Text('ذخیره تصاویر PNG (پوشه)'),
                  ),
                  PopupMenuItem(
                    value: 'jpg',
                    child: Text('ذخیره تصاویر JPG (پوشه)'),
                  ),
                  PopupMenuDivider(),
                  PopupMenuItem(
                    value: 'share',
                    child: Text('اشتراک‌گذاری صفحه جاری'),
                  ),
                ],
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(
                    color: colors.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: colors.outlineVariant),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.save_alt, size: 17),
                      SizedBox(width: 5),
                      Text('خروجی', style: TextStyle(fontSize: 12)),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _KeyboardInsetContainer extends StatelessWidget {
  final Widget child;
  const _KeyboardInsetContainer({required this.child});

  @override
  Widget build(BuildContext context) {
    final inset = MediaQuery.viewInsetsOf(context).bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(18, 18, 18, inset + 20),
      child: child,
    );
  }
}

class _MangaApiSettingsSheet extends StatefulWidget {
  final WorkspacePrefsState initialPrefs;
  final String? initialError;
  final MangaCleanerService cleaner;
  final VoidCallback onOpenFreeModels;
  final Future<void> Function({
    required SimpleProviderType provider,
    required String baseUrl,
    required String visionApiKey,
    required String visionModelId,
    required String sourceLanguage,
    required String targetLanguage,
    required String customPrompt,
    required bool enableAiInpainting,
    required InpaintEngineType inpaintEngine,
    required String inpaintApiKey,
    required String inpaintModelId,
    required String inpaintEndpoint,
  }) onSavePrefs;

  const _MangaApiSettingsSheet({
    required this.initialPrefs,
    required this.initialError,
    required this.cleaner,
    required this.onOpenFreeModels,
    required this.onSavePrefs,
  });

  @override
  State<_MangaApiSettingsSheet> createState() => _MangaApiSettingsSheetState();
}

class _MangaApiSettingsSheetState extends State<_MangaApiSettingsSheet> {
  late SimpleProviderType _provider;
  late String _sourceLang;
  late String _targetLang;
  late bool _enableInpaint;
  late InpaintEngineType _inpaintEngine;

  late final TextEditingController _baseUrlCtrl;
  late final TextEditingController _visionKeyCtrl;
  late final TextEditingController _visionModelCtrl;
  late final TextEditingController _customPromptCtrl;
  late final TextEditingController _inpaintKeyCtrl;
  late final TextEditingController _inpaintModelCtrl;
  late final TextEditingController _inpaintEndpointCtrl;

  late final ScrollController _scrollCtrl;
  late final FocusNode _baseUrlFocus;
  late final FocusNode _visionKeyFocus;
  late final FocusNode _visionModelFocus;
  late final FocusNode _customPromptFocus;
  late final FocusNode _inpaintKeyFocus;
  late final FocusNode _inpaintModelFocus;
  late final FocusNode _inpaintEndpointFocus;

  final ValueNotifier<bool> _obscureVisionNotifier = ValueNotifier<bool>(true);
  final ValueNotifier<bool> _obscureInpaintNotifier = ValueNotifier<bool>(true);
  final ValueNotifier<bool> _testingVisionNotifier = ValueNotifier<bool>(false);
  final ValueNotifier<bool> _testingInpaintNotifier = ValueNotifier<bool>(false);
  late final ValueNotifier<({String? error, String? success})> _statusNotifier;

  final SimpleAiClient _testClient = SimpleAiClient();
  CancelToken? _visionTestToken;
  CancelToken? _inpaintTestToken;

  @override
  void initState() {
    super.initState();
    final prefs = widget.initialPrefs;
    _provider = prefs.mangaProvider;
    final initialModel = SimpleAiClient.resolveVisionModelId(
      _provider,
      prefs.mangaVisionModelId,
    );
    _sourceLang =
        MangaLanguages.sourceOptions.contains(prefs.mangaSourceLanguage)
            ? prefs.mangaSourceLanguage
            : 'Auto Detect';
    _targetLang =
        MangaLanguages.targetOptions.contains(prefs.mangaTargetLanguage)
            ? prefs.mangaTargetLanguage
            : 'Persian';
    _enableInpaint = prefs.mangaEnableAiInpainting;
    _inpaintEngine = prefs.mangaInpaintEngine;

    _baseUrlCtrl = TextEditingController(text: prefs.mangaBaseUrl.trim());
    _visionKeyCtrl = TextEditingController(
      text: SimpleAiClient.sanitizeApiKey(prefs.mangaVisionApiKey),
    );
    _visionModelCtrl = TextEditingController(text: initialModel);
    _customPromptCtrl = TextEditingController(text: prefs.mangaCustomPrompt);
    _inpaintKeyCtrl = TextEditingController(
      text: SimpleAiClient.sanitizeApiKey(prefs.mangaInpaintApiKey),
    );
    _inpaintModelCtrl =
        TextEditingController(text: prefs.mangaInpaintModelId.trim());
    _inpaintEndpointCtrl =
        TextEditingController(text: prefs.mangaInpaintEndpoint.trim());
    _scrollCtrl = ScrollController();
    _baseUrlFocus = FocusNode();
    _visionKeyFocus = FocusNode();
    _visionModelFocus = FocusNode();
    _customPromptFocus = FocusNode();
    _inpaintKeyFocus = FocusNode();
    _inpaintModelFocus = FocusNode();
    _inpaintEndpointFocus = FocusNode();
    _statusNotifier = ValueNotifier<({String? error, String? success})>((
      error: widget.initialError,
      success: null,
    ));
  }

  @override
  void dispose() {
    _visionTestToken?.cancel('Modal closed');
    _inpaintTestToken?.cancel('Modal closed');
    _scrollCtrl.dispose();
    _baseUrlFocus.dispose();
    _visionKeyFocus.dispose();
    _visionModelFocus.dispose();
    _customPromptFocus.dispose();
    _inpaintKeyFocus.dispose();
    _inpaintModelFocus.dispose();
    _inpaintEndpointFocus.dispose();
    _baseUrlCtrl.dispose();
    _visionKeyCtrl.dispose();
    _visionModelCtrl.dispose();
    _customPromptCtrl.dispose();
    _inpaintKeyCtrl.dispose();
    _inpaintModelCtrl.dispose();
    _inpaintEndpointCtrl.dispose();
    _obscureVisionNotifier.dispose();
    _obscureInpaintNotifier.dispose();
    _testingVisionNotifier.dispose();
    _testingInpaintNotifier.dispose();
    _statusNotifier.dispose();
    super.dispose();
  }

  void _clearStatusIfVisible() {
    final cur = _statusNotifier.value;
    if (cur.error != null || cur.success != null) {
      _statusNotifier.value = (error: null, success: null);
    }
  }

  void _setStatus({String? error, String? success}) {
    _statusNotifier.value = (error: error, success: success);
  }

  Future<void> _testVisionKey() async {
    final cleanUrl = _baseUrlCtrl.text.trim();
    final cleanKey = SimpleAiClient.sanitizeApiKey(_visionKeyCtrl.text);
    _visionKeyCtrl.text = cleanKey;
    final testedModel = SimpleAiClient.resolveVisionModelId(
      _provider,
      _visionModelCtrl.text,
    );
    if (_visionModelCtrl.text.trim().isEmpty && testedModel.isNotEmpty) {
      _visionModelCtrl.text = testedModel;
    }

    if (_provider == SimpleProviderType.custom && cleanUrl.isEmpty) {
      _setStatus(error: 'آدرس Base URL برای ارائه‌دهنده Custom الزامی است.');
      return;
    }
    if (_provider != SimpleProviderType.custom && cleanKey.isEmpty) {
      _setStatus(
        error:
            'لطفاً کلید Vision API برای ${_provider.displayName} را وارد کنید.',
      );
      return;
    }
    final mismatch = SimpleAiClient.validateProviderKeyMismatch(
      _provider,
      cleanKey,
    );
    if (mismatch != null) {
      _setStatus(error: mismatch);
      return;
    }
    if (testedModel.isEmpty) {
      _setStatus(
        error: 'لطفاً شناسه مدل بینایی (Vision Model ID) را وارد کنید.',
      );
      return;
    }

    _visionTestToken?.cancel();
    _visionTestToken = CancelToken();
    _testingVisionNotifier.value = true;
    _clearStatusIfVisible();
    try {
      await _testClient.completeText(
        provider: _provider,
        baseUrl:
            cleanUrl.isEmpty && _provider != SimpleProviderType.custom
                ? _provider.defaultBaseUrl
                : cleanUrl,
        apiKey: cleanKey,
        model: testedModel,
        systemPrompt: 'Reply with OK only.',
        userPrompt: 'OK',
        temperature: 0.0,
        cancelToken: _visionTestToken,
      );
      if (!mounted) return;
      _testingVisionNotifier.value = false;
      _setStatus(
        success: '✅ کلید و مدل ($testedModel) معتبر هستند و پاسخ دادند!',
      );
    } catch (e) {
      if (!mounted || (_visionTestToken?.isCancelled ?? false)) return;
      _testingVisionNotifier.value = false;
      _setStatus(error: e.toString().replaceFirst('Exception: ', ''));
    }
  }

  Future<void> _testInpaintingKey() async {
    final cleanInpaintKey = SimpleAiClient.sanitizeApiKey(_inpaintKeyCtrl.text);
    _inpaintKeyCtrl.text = cleanInpaintKey;
    final cleanVisionKey = SimpleAiClient.sanitizeApiKey(_visionKeyCtrl.text);

    _inpaintTestToken?.cancel();
    _inpaintTestToken = CancelToken();
    _testingInpaintNotifier.value = true;
    _clearStatusIfVisible();
    try {
      final okMsg = await widget.cleaner.testInpaintingConnection(
        inpaintEngine: _inpaintEngine,
        inpaintApiKey: cleanInpaintKey,
        inpaintEndpoint: _inpaintEndpointCtrl.text.trim(),
        inpaintModelId: _inpaintModelCtrl.text.trim(),
        visionProvider: _provider,
        visionApiKey: cleanVisionKey,
        cancelToken: _inpaintTestToken,
      );
      if (!mounted) return;
      _testingInpaintNotifier.value = false;
      _setStatus(success: okMsg);
    } catch (e) {
      if (!mounted || (_inpaintTestToken?.isCancelled ?? false)) return;
      _testingInpaintNotifier.value = false;
      _setStatus(error: e.toString().replaceFirst('Exception: ', ''));
    }
  }

  Future<void> _handleSave() async {
    final cleanUrl = _baseUrlCtrl.text.trim();
    final cleanKey = SimpleAiClient.sanitizeApiKey(_visionKeyCtrl.text);
    _visionKeyCtrl.text = cleanKey;
    final cleanModel = SimpleAiClient.resolveVisionModelId(
      _provider,
      _visionModelCtrl.text,
    );
    if (_visionModelCtrl.text.trim().isEmpty && cleanModel.isNotEmpty) {
      _visionModelCtrl.text = cleanModel;
    }

    if (_provider == SimpleProviderType.custom && cleanUrl.isEmpty) {
      _setStatus(error: 'آدرس Base URL برای ارائه‌دهنده Custom الزامی است.');
      return;
    }
    if (_provider != SimpleProviderType.custom && cleanKey.isEmpty) {
      _setStatus(
        error:
            'لطفاً کلید Vision API برای ${_provider.displayName} را وارد کنید.',
      );
      return;
    }
    final mismatch = SimpleAiClient.validateProviderKeyMismatch(
      _provider,
      cleanKey,
    );
    if (mismatch != null) {
      _setStatus(error: mismatch);
      return;
    }
    if (cleanModel.isEmpty) {
      _setStatus(
        error: 'لطفاً شناسه مدل بینایی (Vision Model ID) را وارد کنید.',
      );
      return;
    }

    await widget.onSavePrefs(
      provider: _provider,
      baseUrl: cleanUrl.isEmpty && _provider != SimpleProviderType.custom
          ? _provider.defaultBaseUrl
          : cleanUrl,
      visionApiKey: cleanKey,
      visionModelId: cleanModel,
      sourceLanguage: _sourceLang,
      targetLanguage: _targetLang,
      customPrompt: _customPromptCtrl.text.trim(),
      enableAiInpainting: _enableInpaint,
      inpaintEngine: _inpaintEngine,
      inpaintApiKey: SimpleAiClient.sanitizeApiKey(_inpaintKeyCtrl.text),
      inpaintModelId: _inpaintModelCtrl.text.trim(),
      inpaintEndpoint: _inpaintEndpointCtrl.text.trim(),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      controller: _scrollCtrl,
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.manual,
      child: RepaintBoundary(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'تنظیمات API و زبان استودیو مانگا',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                TextButton.icon(
                  onPressed: widget.onOpenFreeModels,
                  icon: const Icon(Icons.search, size: 16),
                  label: const Text(
                    'مدل‌های رایگان',
                    style: TextStyle(fontSize: 11),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<SimpleProviderType>(
              value: _provider,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'ارائه‌دهنده بینایی (Any Provider)',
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
              onChanged: (v) {
                if (v == null) return;
                setState(() {
                  final prevDefault = _provider.defaultVisionModelId;
                  final curModel = _visionModelCtrl.text.trim();
                  _provider = v;
                  if (v != SimpleProviderType.custom) {
                    _baseUrlCtrl.text = v.defaultBaseUrl;
                  }
                  if (curModel.isEmpty || curModel == prevDefault) {
                    _visionModelCtrl.text = v.defaultVisionModelId;
                  }
                });
                _clearStatusIfVisible();
              },
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _baseUrlCtrl,
              focusNode: _baseUrlFocus,
              decoration: InputDecoration(
                labelText: 'Base URL',
                hintText: _provider.defaultBaseUrl,
                isDense: true,
              ),
              onChanged: (_) => _clearStatusIfVisible(),
            ),
            const SizedBox(height: 10),
            ValueListenableBuilder<bool>(
              valueListenable: _obscureVisionNotifier,
              builder: (_, obscure, __) => TextField(
                controller: _visionKeyCtrl,
                focusNode: _visionKeyFocus,
                obscureText: obscure,
                decoration: InputDecoration(
                  labelText: 'Vision API Key (ذخیره مستقل)',
                  hintText: _provider.keyHint,
                  isDense: true,
                  prefixIcon: const Icon(Icons.key_outlined, size: 18),
                  suffixIcon: IconButton(
                    icon: Icon(
                      obscure
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                      size: 18,
                    ),
                    onPressed: () =>
                        _obscureVisionNotifier.value = !obscure,
                  ),
                ),
                onChanged: (_) => _clearStatusIfVisible(),
              ),
            ),
            const SizedBox(height: 10),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: TextField(
                    controller: _visionModelCtrl,
                    focusNode: _visionModelFocus,
                    decoration: InputDecoration(
                      labelText: 'Vision Model ID (هر مدل دلخواه)',
                      hintText: _provider.defaultVisionModelId.isNotEmpty
                          ? _provider.defaultVisionModelId
                          : 'مثال: google/gemma-3-27b-it:free یا gemini-2.5-flash',
                      isDense: true,
                    ),
                    onChanged: (_) => _clearStatusIfVisible(),
                  ),
                ),
                const SizedBox(width: 8),
                ValueListenableBuilder<bool>(
                  valueListenable: _testingVisionNotifier,
                  builder: (_, testing, __) => OutlinedButton.icon(
                    onPressed: testing ? null : _testVisionKey,
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 12,
                      ),
                    ),
                    icon: testing
                        ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.verified_user_outlined, size: 16),
                    label: const Text(
                      'تست کلید Vision',
                      style: TextStyle(fontSize: 11.5),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<String>(
                    value: _sourceLang,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'زبان مبدا (Source)',
                      isDense: true,
                    ),
                    items: MangaLanguages.sourceOptions
                        .map(
                          (lang) => DropdownMenuItem(
                            value: lang,
                            child: Text(
                              MangaLanguages.displayLabel(lang),
                              style: const TextStyle(fontSize: 12),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        )
                        .toList(),
                    onChanged: (v) {
                      if (v != null) _sourceLang = v;
                    },
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: DropdownButtonFormField<String>(
                    value: _targetLang,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'زبان مقصد (Target)',
                      isDense: true,
                    ),
                    items: MangaLanguages.targetOptions
                        .map(
                          (lang) => DropdownMenuItem(
                            value: lang,
                            child: Text(
                              MangaLanguages.displayLabel(lang),
                              style: const TextStyle(fontSize: 12),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        )
                        .toList(),
                    onChanged: (v) {
                      if (v != null) _targetLang = v;
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _customPromptCtrl,
              focusNode: _customPromptFocus,
              maxLines: 2,
              scrollPadding: const EdgeInsets.only(bottom: 96),
              decoration: const InputDecoration(
                labelText: 'پرامپت دلخواه مانگا (Custom Prompt — اختیاری)',
                hintText:
                    'مثال: لحن محاوره‌ای، بدون سانسور، نام شخصیت‌ها انگلیسی بماند...',
                isDense: true,
              ),
            ),
            const SizedBox(height: 12),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text(
                'بازسازی تصویر با AI (AI Inpainting)',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
              ),
              subtitle: Text(
                _inpaintEngine == InpaintEngineType.geminiAuto
                    ? 'مدل پیش‌فرض Gemini Image Edit (${MangaCleanerService.geminiImageModels.first}). در نبود کلید یا خطای رایگان/سهمیه، خودکار به پاک‌سازی نرم محلی می‌رود.'
                    : 'در صورت خاموش بودن یا نبود کلید اختصاصی، پاک‌سازی نرم محلی + حاشیه پرکنتراست اعمال می‌شود.',
                style: const TextStyle(fontSize: 11),
              ),
              value: _enableInpaint,
              onChanged: (v) => setState(() => _enableInpaint = v),
            ),
            if (_enableInpaint) ...[
              const SizedBox(height: 8),
              DropdownButtonFormField<InpaintEngineType>(
                value: _inpaintEngine,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'موتور بازسازی تصویر',
                  isDense: true,
                ),
                items: InpaintEngineType.values
                    .map(
                      (e) => DropdownMenuItem(
                        value: e,
                        child: Text(
                          e.labelFa,
                          style: const TextStyle(fontSize: 12),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    )
                    .toList(),
                onChanged: (v) {
                  if (v != null) setState(() => _inpaintEngine = v);
                },
              ),
              const SizedBox(height: 10),
              ValueListenableBuilder<bool>(
                valueListenable: _obscureInpaintNotifier,
                builder: (_, obscure, __) => TextField(
                  controller: _inpaintKeyCtrl,
                  focusNode: _inpaintKeyFocus,
                  obscureText: obscure,
                  scrollPadding: const EdgeInsets.only(bottom: 96),
                  decoration: InputDecoration(
                    labelText: 'کلید API بازسازی تصویر (اختیاری)',
                    hintText: _inpaintEngine == InpaintEngineType.geminiAuto
                        ? 'خالی بماند = استفاده خودکار از کلید Gemini بینایی'
                        : 'کلید اختصاصی موتور انتخاب‌شده',
                    isDense: true,
                    prefixIcon: const Icon(Icons.auto_fix_high, size: 18),
                    suffixIcon: IconButton(
                      icon: Icon(
                        obscure
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined,
                        size: 18,
                      ),
                      onPressed: () =>
                          _obscureInpaintNotifier.value = !obscure,
                    ),
                  ),
                  onChanged: (_) => _clearStatusIfVisible(),
                ),
              ),
              const SizedBox(height: 10),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: TextField(
                      controller: _inpaintModelCtrl,
                      focusNode: _inpaintModelFocus,
                      scrollPadding: const EdgeInsets.only(bottom: 96),
                      decoration: InputDecoration(
                        labelText: 'Inpainting Model ID (هر مدل دلخواه)',
                        hintText:
                            'خالی = ${MangaCleanerService.geminiImageModels.first}',
                        isDense: true,
                      ),
                      onChanged: (_) => _clearStatusIfVisible(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  ValueListenableBuilder<bool>(
                    valueListenable: _testingInpaintNotifier,
                    builder: (_, testing, __) => OutlinedButton.icon(
                      onPressed: testing ? null : _testInpaintingKey,
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 12,
                        ),
                      ),
                      icon: testing
                          ? const SizedBox(
                              width: 14,
                              height: 14,
                              child:
                                  CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.brush_outlined, size: 16),
                      label: const Text(
                        'تست کلید Inpainting',
                        style: TextStyle(fontSize: 11.5),
                      ),
                    ),
                  ),
                ],
              ),
              if (_inpaintEngine != InpaintEngineType.geminiAuto) ...[
                const SizedBox(height: 10),
                TextField(
                  controller: _inpaintEndpointCtrl,
                  focusNode: _inpaintEndpointFocus,
                  scrollPadding: const EdgeInsets.only(bottom: 96),
                  decoration: const InputDecoration(
                    labelText: 'آدرس Endpoint بازسازی (اختیاری)',
                    hintText: 'https://clipdrop-api.co/cleanup/v1',
                    isDense: true,
                  ),
                  onChanged: (_) => _clearStatusIfVisible(),
                ),
              ],
            ],
            ValueListenableBuilder<({String? error, String? success})>(
              valueListenable: _statusNotifier,
              builder: (_, status, __) {
                if (status.error == null && status.success == null) {
                  return const SizedBox.shrink();
                }
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (status.success != null) ...[
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.green.withOpacity(0.12),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: Colors.green.withOpacity(0.5),
                          ),
                        ),
                        child: Text(
                          status.success!,
                          style: const TextStyle(
                            color: Colors.green,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                    if (status.error != null) ...[
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.red.withOpacity(0.12),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: Colors.red.withOpacity(0.5),
                          ),
                        ),
                        child: Text(
                          status.error!,
                          style: const TextStyle(
                            color: Colors.redAccent,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ],
                );
              },
            ),
            const SizedBox(height: 14),
            FilledButton.icon(
              onPressed: _handleSave,
              icon: const Icon(Icons.save),
              label: const Text('ذخیره تنظیمات'),
            ),
          ],
        ),
      ),
    );
  }
}
