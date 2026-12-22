import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/providers/storage_provider.dart';
import '../../../../core/services/export_storage_helper.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../settings/presentation/providers/settings_provider.dart';
import '../../../translation/domain/entities/ai_provider.dart';
import '../../../translation/presentation/providers/ai_providers_provider.dart';
import '../../data/manga_cleaner_service.dart';
import '../../data/manga_export_service.dart';
import '../../data/manga_loader_service.dart';
import '../../data/manga_typesetter_service.dart';
import '../../data/manga_vision_service.dart';
import '../../domain/models/manga_models.dart';

/// Standalone 5-Stage BYOK Cloud-AI Manga & Comic Translation Studio.
/// 100% isolated under `lib/features/manga_translation/`.
class MangaStudioScreen extends ConsumerStatefulWidget {
  const MangaStudioScreen({super.key});

  @override
  ConsumerState<MangaStudioScreen> createState() => _MangaStudioScreenState();
}

class _MangaStudioScreenState extends ConsumerState<MangaStudioScreen> {
  static const _kInpaintEngineKey = 'manga_inpaint_engine';
  static const _kInpaintApiKeyKey = 'manga_inpaint_api_key';
  static const _kInpaintEndpointKey = 'manga_inpaint_endpoint';
  static const _kVisionProviderIdKey = 'manga_vision_provider_id';
  static const _kVisionModelOverrideKey = 'manga_vision_model_override';

  final _loader = MangaLoaderService();
  final _vision = MangaVisionService();
  final _cleaner = MangaCleanerService();
  final _typesetter = MangaTypesetterService();
  final _exporter = MangaExportService();
  final _pageController = PageController();

  MangaStudioConfig _config = const MangaStudioConfig();
  String _chapterTitle = 'manga_chapter';
  List<MangaPageItem> _pages = [];
  int _currentPageIndex = 0;

  bool _loadingFiles = false;
  bool _runningPipeline = false;
  bool _isCancelled = false;
  bool _exporting = false;
  bool _showOriginal = false;
  String _activeStage = '';
  String _statusLine = '';
  int _processedCount = 0;
  CancelToken? _cancelToken;

  @override
  void initState() {
    super.initState();
    _loadSavedConfig();
  }

  @override
  void dispose() {
    _cancelToken?.cancel('Screen disposed');
    _pageController.dispose();
    super.dispose();
  }

  void _loadSavedConfig() {
    try {
      final storage = ref.read(localStorageServiceProvider);
      final engineName = storage.getString(_kInpaintEngineKey) ?? '';
      final engine = InpaintEngineType.values.firstWhere(
        (e) => e.name == engineName,
        orElse: () => InpaintEngineType.geminiAuto,
      );
      _config = _config.copyWith(
        inpaintEngine: engine,
        inpaintApiKey: storage.getString(_kInpaintApiKeyKey) ?? '',
        inpaintEndpoint: storage.getString(_kInpaintEndpointKey) ?? '',
        selectedVisionProviderId: storage.getString(_kVisionProviderIdKey),
        customVisionModel: storage.getString(_kVisionModelOverrideKey),
      );
    } catch (e) {
      debugPrint('[MangaStudio] Failed reading saved config: $e');
    }
  }

  Future<void> _saveConfig(MangaStudioConfig next) async {
    setState(() => _config = next);
    try {
      final storage = ref.read(localStorageServiceProvider);
      await storage.setString(_kInpaintEngineKey, next.inpaintEngine.name);
      await storage.setString(_kInpaintApiKeyKey, next.inpaintApiKey);
      await storage.setString(_kInpaintEndpointKey, next.inpaintEndpoint);
      await storage.setString(
        _kVisionProviderIdKey,
        next.selectedVisionProviderId ?? '',
      );
      await storage.setString(
        _kVisionModelOverrideKey,
        next.customVisionModel ?? '',
      );
    } catch (e) {
      debugPrint('[MangaStudio] Failed saving config: $e');
    }
  }

  AiProvider? _resolveVisionProvider() {
    final providers = ref.read(activeProvidersProvider);
    final aiOnly = providers
        .where((p) => p.type != ProviderType.googleFree && p.apiKey.trim().isNotEmpty)
        .toList();
    if (aiOnly.isEmpty) return null;

    if (_config.selectedVisionProviderId != null &&
        _config.selectedVisionProviderId!.isNotEmpty) {
      for (final p in aiOnly) {
        if (p.id == _config.selectedVisionProviderId) return p;
      }
    }
    // Prefer Gemini first (best native Vision + free Image Editing inpaint)
    for (final p in aiOnly) {
      if (p.type == ProviderType.gemini || p.type == ProviderType.googleAI) {
        return p;
      }
    }
    return aiOnly.first;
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
        _currentPageIndex = 0;
        _processedCount = 0;
        _activeStage = '';
        _loadingFiles = false;
        _statusLine = '${loaded.pages.length} صفحه آماده ترجمه است.';
      });
      if (_pageController.hasClients) {
        _pageController.jumpToPage(0);
      }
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

  Future<void> _startPipeline() async {
    if (_pages.isEmpty || _runningPipeline) return;
    final provider = _resolveVisionProvider();
    if (provider == null) {
      _showApiSettingsModal();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'هیچ کلید API بینایی (Gemini / OpenRouter / OpenAI) فعال نیست. لطفاً در تنظیمات یا تب Providers کلید خود را وارد کنید.',
          ),
          backgroundColor: AppTheme.warning,
        ),
      );
      return;
    }

    _cancelToken?.cancel('Restarted');
    final token = CancelToken();
    _cancelToken = token;

    setState(() {
      _runningPipeline = true;
      _isCancelled = false;
      _processedCount = 0;
      _activeStage = MangaPageStatus.detecting;
      _statusLine = 'شروع پایپ‌لاین ۵ مرحله‌ای با ${provider.name}...';
    });

    try {
      for (int i = 0; i < _pages.length; i++) {
        if (_isCancelled || token.isCancelled || !mounted) break;
        final page = _pages[i];

        try {
          // Stage 2: Cloud Vision Detection + Persian Translation + Style Extraction
          setState(() {
            page.status = MangaPageStatus.detecting;
            page.errorMessage = null;
            _activeStage = MangaPageStatus.detecting;
            _statusLine = 'صفحه ${i + 1}/${_pages.length}: تشخیص متن و ترجمه فارسی...';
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
            readingDirection: _config.readingDirection,
            modelOverride: _config.customVisionModel,
            cancelToken: token,
            onStatus: (msg) {
              if (!mounted || _isCancelled) return;
              setState(() => _statusLine = 'صفحه ${i + 1}: $msg');
            },
          );
          page.regions = regions;

          if (_isCancelled || token.isCancelled || !mounted) break;

          // Stage 3: Path A (Smart Bubble Cleaning) + Path B (AI Artwork Inpainting)
          setState(() {
            page.status = MangaPageStatus.cleaning;
            _activeStage = MangaPageStatus.cleaning;
            _statusLine = 'صفحه ${i + 1}/${_pages.length}: کلین هوشمند بالن‌ها...';
          });

          final hasArtText = regions.any((r) => r.type.needsArtworkInpaint);
          if (_config.enableAiInpainting && hasArtText) {
            setState(() {
              page.status = MangaPageStatus.inpainting;
              _activeStage = MangaPageStatus.inpainting;
            });
          }

          final cleaned = await _cleaner.cleanPage(
            originalBytes: page.originalBytes,
            regions: regions,
            enableAiInpainting: _config.enableAiInpainting,
            inpaintEngine: _config.inpaintEngine,
            inpaintApiKey: _config.inpaintApiKey,
            inpaintEndpoint: _config.inpaintEndpoint,
            activeVisionProvider: provider,
            cancelToken: token,
            onStatus: (msg) {
              if (!mounted || _isCancelled) return;
              setState(() => _statusLine = 'صفحه ${i + 1}: $msg');
            },
          );
          page.cleanedBytes = cleaned;

          if (_isCancelled || token.isCancelled || !mounted) break;

          // Stage 4: Full-Res Flutter Canvas Persian RTL Auto-Typesetter
          setState(() {
            page.status = MangaPageStatus.typesetting;
            _activeStage = MangaPageStatus.typesetting;
            _statusLine = 'صفحه ${i + 1}/${_pages.length}: حروف‌چینی فارسی در رزولوشن اصلی...';
          });

          final rendered = await _typesetter.renderPage(
            baseImageBytes: cleaned,
            regions: regions,
          );
          page.renderedBytes = rendered;
          page.status = MangaPageStatus.done;
          _processedCount++;

          if (mounted) setState(() {});
        } catch (e) {
          if (e is DioException && e.type == DioExceptionType.cancel) break;
          if (_isCancelled || token.isCancelled) break;
          page.status = MangaPageStatus.error;
          page.errorMessage = e.toString();
          _processedCount++;
          if (mounted) {
            setState(() {
              _statusLine = 'خطا در صفحه ${i + 1}: $e';
            });
          }
        }
      }

      if (mounted) {
        setState(() {
          _runningPipeline = false;
          _activeStage = _isCancelled ? '' : MangaPageStatus.done;
          _statusLine = _isCancelled
              ? 'پردازش متوقف شد (Cancelled).'
              : 'پایان ترجمه $_processedCount از ${_pages.length} صفحه!';
        });
      }
    } finally {
      if (mounted) setState(() => _runningPipeline = false);
    }
  }

  Future<void> _rerenderPage(MangaPageItem page) async {
    final base = page.cleanedBytes ?? page.originalBytes;
    final rendered = await _typesetter.renderPage(
      baseImageBytes: base,
      regions: page.regions,
    );
    if (!mounted) return;
    setState(() {
      page.renderedBytes = rendered;
    });
  }

  void _onImageTap(TapUpDetails details, BoxConstraints constraints, MangaPageItem page) {
    if (page.regions.isEmpty || _showOriginal) return;
    final imgW = page.width > 0 ? page.width.toDouble() : 1000.0;
    final imgH = page.height > 0 ? page.height.toDouble() : 1400.0;
    final boxW = constraints.maxWidth;
    final boxH = constraints.maxHeight;

    // Account for BoxFit.contain letterboxing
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

  Future<void> _openBubbleEditorSheet(MangaPageItem page, MangaTextRegion region) async {
    final controller = TextEditingController(text: region.translatedText);
    double tempScale = region.fontScaleOverride;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppTheme.surface,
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
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: AppTheme.accentMuted,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      '#${region.order} • ${region.type.labelFa}',
                      style: const TextStyle(
                        color: AppTheme.accent,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    icon: const Icon(Icons.close, color: AppTheme.textMuted),
                    onPressed: () => Navigator.pop(ctx),
                  ),
                ],
              ),
              if (region.originalText.isNotEmpty) ...[
                Text(
                  region.originalText,
                  style: const TextStyle(color: AppTheme.textMuted, fontSize: 11),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 10),
              ],
              Directionality(
                textDirection: TextDirection.rtl,
                child: TextField(
                  controller: controller,
                  maxLines: 3,
                  style: const TextStyle(
                    color: AppTheme.textPrimary,
                    fontFamily: 'NotoSansArabic',
                    fontSize: 15,
                  ),
                  decoration: InputDecoration(
                    labelText: 'متن فارسی بالن',
                    filled: true,
                    fillColor: AppTheme.surfaceElevated,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  const Text(
                    'اندازه فونت:',
                    style: TextStyle(color: AppTheme.textSecondary, fontSize: 12),
                  ),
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
                      style: const TextStyle(
                        color: AppTheme.textPrimary,
                        fontWeight: FontWeight.bold,
                      ),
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

  Future<void> _showApiSettingsModal() async {
    final providers = ref.read(activeProvidersProvider)
        .where((p) => p.type != ProviderType.googleFree)
        .toList();
    String? tempProvId = _config.selectedVisionProviderId ??
        (providers.isNotEmpty ? providers.first.id : null);
    InpaintEngineType tempEngine = _config.inpaintEngine;
    final modelCtrl = TextEditingController(text: _config.customVisionModel ?? '');
    final keyCtrl = TextEditingController(text: _config.inpaintApiKey);
    final endpointCtrl = TextEditingController(text: _config.inpaintEndpoint);

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppTheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => Padding(
          padding: EdgeInsets.fromLTRB(
            18,
            18,
            18,
            MediaQuery.of(ctx).viewInsets.bottom + 20,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'تنظیمات API استودیو مانگا و کمیک',
                  style: AppTheme.titleStyle(size: 16),
                ),
                const SizedBox(height: 14),
                const Text(
                  'ارائه‌دهنده بینایی (Vision OCR + ترجمه):',
                  style: TextStyle(color: AppTheme.textSecondary, fontSize: 12),
                ),
                const SizedBox(height: 6),
                if (providers.isEmpty)
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppTheme.warning.withOpacity(0.12),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Text(
                      'ابتدا در تب Providers یک کلید Gemini یا OpenRouter وارد کنید.',
                      style: TextStyle(color: AppTheme.warning, fontSize: 12),
                    ),
                  )
                else
                  DropdownButtonFormField<String>(
                    value: providers.any((p) => p.id == tempProvId)
                        ? tempProvId
                        : providers.first.id,
                    dropdownColor: AppTheme.surfaceElevated,
                    decoration: const InputDecoration(
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                    items: providers
                        .map(
                          (p) => DropdownMenuItem(
                            value: p.id,
                            child: Text(
                              '${p.name} (${p.selectedModel})',
                              style: const TextStyle(fontSize: 12),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        )
                        .toList(),
                    onChanged: (v) => setSheet(() => tempProvId = v),
                  ),
                const SizedBox(height: 10),
                TextField(
                  controller: modelCtrl,
                  style: const TextStyle(color: AppTheme.textPrimary, fontSize: 13),
                  decoration: const InputDecoration(
                    labelText: 'مدل Vision سفارشی (اختیاری)',
                    hintText: 'مثال: gemini-2.5-flash یا google/gemma-3-27b-it:free',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 16),
                const Text(
                  'موتور بازسازی تصویر (AI Inpainting):',
                  style: TextStyle(color: AppTheme.textSecondary, fontSize: 12),
                ),
                const SizedBox(height: 6),
                DropdownButtonFormField<InpaintEngineType>(
                  value: tempEngine,
                  dropdownColor: AppTheme.surfaceElevated,
                  decoration: const InputDecoration(
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  items: InpaintEngineType.values
                      .map(
                        (e) => DropdownMenuItem(
                          value: e,
                          child: Text(e.labelFa, style: const TextStyle(fontSize: 12)),
                        ),
                      )
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setSheet(() => tempEngine = v);
                  },
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: keyCtrl,
                  obscureText: true,
                  style: const TextStyle(color: AppTheme.textPrimary, fontSize: 13),
                  decoration: const InputDecoration(
                    labelText: 'کلید API بازسازی تصویر (اختیاری — ClipDrop / Stability)',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                if (tempEngine == InpaintEngineType.custom ||
                    tempEngine == InpaintEngineType.clipdrop ||
                    tempEngine == InpaintEngineType.stability) ...[
                  const SizedBox(height: 10),
                  TextField(
                    controller: endpointCtrl,
                    style: const TextStyle(color: AppTheme.textPrimary, fontSize: 13),
                    decoration: const InputDecoration(
                      labelText: 'آدرس Endpoint (اختیاری)',
                      hintText: 'https://clipdrop-api.co/cleanup/v1',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: () async {
                    await _saveConfig(
                      _config.copyWith(
                        selectedVisionProviderId: tempProvId,
                        customVisionModel: modelCtrl.text.trim(),
                        inpaintEngine: tempEngine,
                        inpaintApiKey: keyCtrl.text.trim(),
                        inpaintEndpoint: endpointCtrl.text.trim(),
                      ),
                    );
                    if (ctx.mounted) Navigator.pop(ctx);
                  },
                  icon: const Icon(Icons.save),
                  label: const Text('ذخیره تنظیمات'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    modelCtrl.dispose();
    keyCtrl.dispose();
    endpointCtrl.dispose();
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
        await _exporter.shareSinglePage(_pages[_currentPageIndex], _chapterTitle);
        setState(() => _statusLine = 'صفحه جاری آماده اشتراک‌گذاری شد.');
        return;
      }

      if (mode == 'png') {
        final savedList = await _exporter.savePagesAsPng(
          pages: _pages,
          chapterTitle: _chapterTitle,
          customDirectory: customDir,
          onProgress: (cur, total) {
            if (mounted) {
              setState(() => _statusLine = 'ذخیره تصویر $cur از $total...');
            }
          },
        );
        if (!mounted) return;
        final displayDir = savedList.isNotEmpty
            ? savedList.first.displayPath
            : 'Download/HailMary_Translations';
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('✅ ${savedList.length} تصویر PNG ذخیره شد:\n$displayDir'),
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
              setState(() => _statusLine = 'ساخت PDF مانگا: صفحه $cur از $total...');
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
              setState(() => _statusLine = 'ساخت آرشیو CBZ: صفحه $cur از $total...');
            }
          },
        );
        if (!mounted) return;
        _showSavedDialog(res, 'cbz');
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
        backgroundColor: AppTheme.surface,
        title: const Text('فایل با موفقیت ذخیره شد ✅'),
        content: Text(
          'نام: ${res.fileName}\nمسیر: ${res.displayPath}\nحجم: ${ExportStorageHelper.formatFileSize(res.sizeBytes)}',
          style: const TextStyle(fontSize: 13, color: AppTheme.textSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('بستن'),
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
    final activePage = _pages.isNotEmpty
        ? _pages[_currentPageIndex.clamp(0, _pages.length - 1)]
        : null;

    return Scaffold(
      backgroundColor: AppTheme.background,
      body: SafeArea(
        child: Column(
          children: [
            _buildTopGlassBar(),
            if (_runningPipeline || _statusLine.isNotEmpty)
              _buildPipelineTracker(),
            Expanded(
              child: _loadingFiles
                  ? const Center(child: CircularProgressIndicator())
                  : _pages.isEmpty
                      ? _buildEmptyState()
                      : _buildViewerArea(activePage!),
            ),
            if (_pages.isNotEmpty) _buildBottomActionBar(activePage!),
          ],
        ),
      ),
    );
  }

  Widget _buildTopGlassBar() {
    return ClipRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
        child: Container(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
          decoration: BoxDecoration(
            color: AppTheme.surface.withOpacity(0.82),
            border: const Border(
              bottom: BorderSide(color: AppTheme.border),
            ),
          ),
          child: Column(
            children: [
              Row(
                children: [
                  const Icon(Icons.auto_stories, color: AppTheme.accent, size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'استودیو مانگا و کمیک',
                      style: AppTheme.titleStyle(size: 16, weight: FontWeight.w700),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  FilledButton.tonalIcon(
                    onPressed: _runningPipeline ? null : _importPages,
                    icon: const Icon(Icons.add_photo_alternate_outlined, size: 17),
                    label: const Text('ایمپورت', style: TextStyle(fontSize: 12)),
                    style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      visualDensity: VisualDensity.compact,
                    ),
                  ),
                  const SizedBox(width: 4),
                  IconButton(
                    icon: const Icon(Icons.settings_outlined, color: AppTheme.textSecondary, size: 20),
                    tooltip: 'تنظیمات API مانگا',
                    onPressed: _showApiSettingsModal,
                    visualDensity: VisualDensity.compact,
                  ),
                ],
              ),
              const SizedBox(height: 8),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    ChoiceChip(
                      label: const Text('🇯🇵 مانگا (راست به چپ)', style: TextStyle(fontSize: 11)),
                      selected: _config.readingDirection == ReadingDirection.mangaRtl,
                      onSelected: _runningPipeline
                          ? null
                          : (_) => _saveConfig(
                                _config.copyWith(readingDirection: ReadingDirection.mangaRtl),
                              ),
                      visualDensity: VisualDensity.compact,
                    ),
                    const SizedBox(width: 6),
                    ChoiceChip(
                      label: const Text('🇺🇸 کمیک (چپ به راست)', style: TextStyle(fontSize: 11)),
                      selected: _config.readingDirection == ReadingDirection.comicLtr,
                      onSelected: _runningPipeline
                          ? null
                          : (_) => _saveConfig(
                                _config.copyWith(readingDirection: ReadingDirection.comicLtr),
                              ),
                      visualDensity: VisualDensity.compact,
                    ),
                    const SizedBox(width: 6),
                    FilterChip(
                      label: const Text('✨ بازسازی تصویر (Inpaint)', style: TextStyle(fontSize: 11)),
                      selected: _config.enableAiInpainting,
                      onSelected: _runningPipeline
                          ? null
                          : (v) => _saveConfig(_config.copyWith(enableAiInpainting: v)),
                      visualDensity: VisualDensity.compact,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPipelineTracker() {
    final stages = [
      (MangaPageStatus.detecting, '۱. تشخیص و ترجمه'),
      (MangaPageStatus.cleaning, '۲. کلین بالن'),
      (MangaPageStatus.inpainting, '۳. بازسازی تصویر'),
      (MangaPageStatus.typesetting, '۴. حروف‌چینی فارسی'),
    ];
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: const BoxDecoration(
        color: AppTheme.surfaceElevated,
        border: Border(bottom: BorderSide(color: AppTheme.border)),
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
                return Container(
                  margin: const EdgeInsets.only(right: 6),
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: active
                        ? AppTheme.accent
                        : (done ? AppTheme.success.withOpacity(0.2) : AppTheme.surface),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: active
                          ? AppTheme.accent
                          : (done ? AppTheme.success : AppTheme.border),
                    ),
                  ),
                  child: Text(
                    s.$2,
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: active ? FontWeight.bold : FontWeight.w500,
                      color: active
                          ? Colors.white
                          : (done ? AppTheme.success : AppTheme.textSecondary),
                    ),
                  ),
                );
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
                  style: const TextStyle(color: AppTheme.textSecondary, fontSize: 11),
                  maxLines: 1,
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
                    foregroundColor: AppTheme.error,
                  ),
                  child: const Text('لغو', style: TextStyle(fontSize: 11)),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: AppTheme.accentMuted,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.auto_fix_high_rounded,
                size: 46,
                color: AppTheme.accent,
              ),
            ),
            const SizedBox(height: 18),
            Text(
              'استودیو ترجمه مانگا و کمیک (Cloud AI)',
              style: AppTheme.headingStyle(size: 18),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              'تصاویر (JPG / PNG / WebP) یا فصل کامل (CBZ / ZIP) را وارد کنید تا با کلید API خودتان تشخیص بالن، بازسازی تصویر روی شخصیت و حروف‌چینی فارسی انجام شود.',
              style: AppTheme.bodyStyle(size: 12, color: AppTheme.textSecondary),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 22),
            FilledButton.icon(
              onPressed: _importPages,
              icon: const Icon(Icons.upload_file),
              label: const Text('انتخاب تصاویر یا فایل CBZ'),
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
        // Page counter pill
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
        // Press-and-hold compare button
        if (activePage.renderedBytes != null)
          Positioned(
            top: 10,
            right: 12,
            child: GestureDetector(
              onTapDown: (_) => setState(() => _showOriginal = true),
              onTapUp: (_) => setState(() => _showOriginal = false),
              onTapCancel: () => setState(() => _showOriginal = false),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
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
                    Icon(Icons.visibility_outlined, size: 15, color: Colors.white),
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
        // Quick hint / error overlay
        if (activePage.status == MangaPageStatus.error &&
            activePage.errorMessage != null)
          Positioned(
            bottom: 12,
            left: 12,
            right: 12,
            child: Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppTheme.error.withOpacity(0.9),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                activePage.errorMessage!,
                style: const TextStyle(color: Colors.white, fontSize: 11),
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildBottomActionBar(MangaPageItem activePage) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
      decoration: const BoxDecoration(
        color: AppTheme.surface,
        border: Border(top: BorderSide(color: AppTheme.border)),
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
                  onPressed: _runningPipeline ? null : _startPipeline,
                  icon: const Icon(Icons.play_arrow_rounded, size: 19),
                  label: Text(
                    _runningPipeline ? 'در حال پردازش...' : 'شروع ترجمه مانگا',
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              PopupMenuButton<String>(
                enabled: !_exporting && !_runningPipeline,
                onSelected: _exportAction,
                color: AppTheme.surfaceElevated,
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'png', child: Text('ذخیره PNG')),
                  PopupMenuItem(value: 'pdf', child: Text('ساخت PDF مانگا')),
                  PopupMenuItem(value: 'cbz', child: Text('ساخت CBZ')),
                  PopupMenuDivider(),
                  PopupMenuItem(value: 'share', child: Text('اشتراک‌گذاری صفحه')),
                ],
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(
                    color: AppTheme.surfaceElevated,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: AppTheme.border),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.save_alt, size: 17, color: AppTheme.accent),
                      SizedBox(width: 5),
                      Text('خروجی', style: TextStyle(fontSize: 12, color: AppTheme.textPrimary)),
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
