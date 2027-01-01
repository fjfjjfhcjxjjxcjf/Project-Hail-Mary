import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:image/image.dart' as img;

import '../../../core/services/persian_typography_engine.dart'
    show PersianTypographyEngine, dehyphenateText;
import '../../../core/services/simple_translation_engine.dart';
import '../../../core/services/workspace_prefs_provider.dart';
import '../../document_import/data/parsers/pdf_layout_parser.dart'
    show cleanPdfKerning;
import '../../document_import/domain/entities/document_element.dart';

typedef PdfPageRenderLoader = Future<Map<int, Uint8List>> Function(
  String filePath,
  List<int> pageIndices0Based,
);

typedef VisionOcrCaller = Future<String> Function({
  required ResolvedVisionConfig config,
  required String prompt,
  required String base64Jpeg,
  CancelToken? cancelToken,
});

/// Thrown when a scanned / image-only PDF needs OCR fallback, but no Vision API key exists.
class MissingVisionKeyException implements Exception {
  final String message;

  const MissingVisionKeyException([
    this.message =
        'این PDF اسکن‌شده یا بدون لایه متن قابل استخراج است. برای استخراج متن با هوش مصنوعی (OCR)، لطفاً یک کلید Vision API (مانند Gemini یا OpenRouter Vision) در تنظیمات استودیو مانگا یا اسناد وارد کنید.',
  ]);

  @override
  String toString() => message;
}

/// Active Vision endpoint configuration resolved from workspace settings.
class ResolvedVisionConfig {
  final SimpleProviderType provider;
  final String baseUrl;
  final String apiKey;
  final String modelId;
  final String sourceLabel;

  const ResolvedVisionConfig({
    required this.provider,
    required this.baseUrl,
    required this.apiKey,
    required this.modelId,
    required this.sourceLabel,
  });
}

/// Summary of a smart OCR pass over sparse / scanned PDF pages.
class PdfOcrResult {
  final DocumentLayout layout;
  final int ocrPagesAttempted;
  final int ocrPagesSucceeded;
  final int extractedBlockCount;
  final List<int> failedPageNumbers;
  final String visionModelUsed;

  const PdfOcrResult({
    required this.layout,
    required this.ocrPagesAttempted,
    required this.ocrPagesSucceeded,
    required this.extractedBlockCount,
    required this.failedPageNumbers,
    required this.visionModelUsed,
  });
}

class OcrIllustrationBox {
  /// Normalized `[ymin, xmin, ymax, xmax]` in `0..1000` page coordinates.
  final List<int> box2d;
  final String caption;

  const OcrIllustrationBox({
    required this.box2d,
    this.caption = '',
  });
}

class OcrParsedBlock {
  final DocItemLabel label;
  final String text;

  const OcrParsedBlock({required this.label, required this.text});
}

class OcrParsedPage {
  final bool hasIllustration;
  final String illustrationCaption;
  final List<OcrIllustrationBox> illustrations;
  final List<OcrParsedBlock> blocks;

  const OcrParsedPage({
    required this.hasIllustration,
    required this.illustrationCaption,
    this.illustrations = const <OcrIllustrationBox>[],
    required this.blocks,
  });
}

class _CroppedOcrIllustration {
  final Uint8List bytes;
  final int width;
  final int height;
  final List<int> box2d;
  final String caption;

  const _CroppedOcrIllustration({
    required this.bytes,
    required this.width,
    required this.height,
    required this.box2d,
    required this.caption,
  });
}

/// Smart Vision-AI OCR fallback for scanned / non-extractable PDF documents.
///
/// Automatically detects PDF pages lacking extractable text (<20 readable chars),
/// renders those pages cleanly to JPEG, transcribes structured paragraphs,
/// headings, captions, and footnotes in any language via configured Vision models,
/// and preserves genuine artwork/illustrations cleanly as `[[IMAGE_N]]` anchors.
class PdfOcrFallbackService {
  PdfOcrFallbackService({
    SimpleAiClient? aiClient,
    PdfPageRenderLoader? pageRenderer,
    VisionOcrCaller? visionCaller,
  })  : _aiClient = aiClient ?? SimpleAiClient(),
        _pageRenderer = pageRenderer,
        _visionCaller = visionCaller;

  static const MethodChannel _pdfRendererChannel = MethodChannel(
    'com.holkimanyus/pdf_renderer',
  );

  static const int defaultMinReadableChars = 20;

  static final RegExp _readableCharRegex =
      RegExp(r'[\p{L}\p{N}]', unicode: true);

  final SimpleAiClient _aiClient;
  final PdfPageRenderLoader? _pageRenderer;
  final VisionOcrCaller? _visionCaller;

  /// Counts alphanumeric / Unicode letter characters inside [page]'s text blocks.
  static int countReadableChars(PageLayout page) {
    int total = 0;
    for (final tb in page.textBlocks) {
      total += _readableCharRegex.allMatches(tb.text).length;
    }
    return total;
  }

  /// Counts readable characters across the entire [layout].
  static int countLayoutReadableChars(DocumentLayout layout) {
    int total = 0;
    for (final p in layout.pages) {
      total += countReadableChars(p);
    }
    return total;
  }

  /// Ensures a PDF layout with `pages.isEmpty` but positive `totalPages` has placeholder pages.
  static DocumentLayout ensurePagesForTotal(DocumentLayout layout) {
    if (layout.pages.isNotEmpty || layout.totalPages <= 0) return layout;
    return DocumentLayout(
      pages: [
        for (int i = 0; i < layout.totalPages; i++)
          PageLayout(
            pageNumber: i + 1,
            elements: const <DocumentElement>[],
          ),
      ],
      title: layout.title,
      author: layout.author,
      defaultDirection: layout.defaultDirection,
      totalPages: layout.totalPages,
      sourceFormat: layout.sourceFormat,
      extractedImages: layout.extractedImages,
    );
  }

  /// Returns 0-based indices of pages within `[startPage1Based..endPage1Based]`
  /// whose extracted text yields fewer than [minReadableChars] readable chars.
  static List<int> findSparsePdfPageIndices(
    DocumentLayout layout, {
    int minReadableChars = defaultMinReadableChars,
    int? startPage1Based,
    int? endPage1Based,
  }) {
    final normalized = ensurePagesForTotal(layout);
    if (normalized.pages.isEmpty) return const <int>[];
    final startIdx =
        ((startPage1Based ?? 1) - 1).clamp(0, normalized.pages.length - 1);
    final endIdx = ((endPage1Based ?? normalized.pages.length) - 1)
        .clamp(startIdx, normalized.pages.length - 1);

    final out = <int>[];
    for (int i = startIdx; i <= endIdx; i++) {
      if (countReadableChars(normalized.pages[i]) < minReadableChars) {
        out.add(i);
      }
    }
    return out;
  }

  /// Resolves the best available Vision-capable API configuration from settings.
  static ResolvedVisionConfig? resolveVisionConfig(
    WorkspacePrefsState prefs, {
    SimpleProviderType? activeDocsProvider,
    String? activeDocsBaseUrl,
    String? activeDocsApiKey,
    String? activeDocsModelId,
  }) {
    // 1. Dedicated Manga Studio Vision configuration
    final mangaKey = SimpleAiClient.sanitizeApiKey(prefs.mangaVisionApiKey);
    if (_isUsableKey(prefs.mangaProvider, mangaKey)) {
      final model = _resolveCompatibleVisionModel(
        prefs.mangaProvider,
        prefs.mangaVisionModelId,
      );
      if (model.isNotEmpty) {
        final baseUrl = _resolveCompatibleBaseUrl(
          prefs.mangaProvider,
          prefs.mangaBaseUrl,
          prefs,
        );
        return ResolvedVisionConfig(
          provider: prefs.mangaProvider,
          baseUrl: baseUrl,
          apiKey: mangaKey,
          modelId: model,
          sourceLabel: 'Manga Vision (${prefs.mangaProvider.displayName})',
        );
      }
    }

    // 2. Active Docs AI provider & key (if multimodal / vision-capable)
    final dProv = activeDocsProvider ?? prefs.docsProvider;
    final dKey = _firstUsableKey(dProv, [
      activeDocsApiKey ?? '',
      prefs.docsApiKey,
      prefs.docsKeyFor(dProv),
      prefs.finderKeyFor(dProv),
    ]);
    if (dKey != null) {
      final resolvedModel = _resolveCompatibleVisionModel(
        dProv,
        activeDocsModelId ?? prefs.docsModelId,
        requireVisionDetection: dProv != SimpleProviderType.custom,
      );
      if (resolvedModel.isNotEmpty) {
        final rawUrl = (activeDocsBaseUrl ?? '').trim().isNotEmpty
            ? activeDocsBaseUrl!.trim()
            : prefs.docsBaseUrl;
        final baseUrl = _resolveCompatibleBaseUrl(dProv, rawUrl, prefs);
        return ResolvedVisionConfig(
          provider: dProv,
          baseUrl: baseUrl,
          apiKey: dKey,
          modelId: resolvedModel,
          sourceLabel: 'Docs AI (${dProv.displayName})',
        );
      }
    }

    // 3. Manga selected provider key stored in Finder / Docs key maps
    final mangaFallbackKey = _firstUsableKey(prefs.mangaProvider, [
      prefs.finderKeyFor(prefs.mangaProvider),
      prefs.docsKeyFor(prefs.mangaProvider),
    ]);
    if (mangaFallbackKey != null) {
      final model = _resolveCompatibleVisionModel(
        prefs.mangaProvider,
        prefs.mangaVisionModelId,
      );
      if (model.isNotEmpty) {
        final baseUrl = _resolveCompatibleBaseUrl(
          prefs.mangaProvider,
          prefs.mangaBaseUrl,
          prefs,
        );
        return ResolvedVisionConfig(
          provider: prefs.mangaProvider,
          baseUrl: baseUrl,
          apiKey: mangaFallbackKey,
          modelId: model,
          sourceLabel: 'Finder (${prefs.mangaProvider.displayName})',
        );
      }
    }

    // 4. Any saved multimodal provider key in Finder / Docs key maps
    const priorityProviders = <SimpleProviderType>[
      SimpleProviderType.gemini,
      SimpleProviderType.openrouter,
      SimpleProviderType.groq,
      SimpleProviderType.mistral,
      SimpleProviderType.github,
      SimpleProviderType.together,
      SimpleProviderType.nvidia,
      SimpleProviderType.cohere,
      SimpleProviderType.huggingface,
    ];
    for (final p in priorityProviders) {
      final candidateKey = _firstUsableKey(p, [
        prefs.docsKeyFor(p),
        prefs.finderKeyFor(p),
      ]);
      final model = p.defaultVisionModelId;
      if (candidateKey != null && model.isNotEmpty) {
        return ResolvedVisionConfig(
          provider: p,
          baseUrl: prefs.finderUrlFor(p),
          apiKey: candidateKey,
          modelId: model,
          sourceLabel: 'Saved Key (${p.displayName})',
        );
      }
    }

    return null;
  }

  static String _resolveCompatibleVisionModel(
    SimpleProviderType provider,
    String rawModel, {
    bool requireVisionDetection = false,
  }) {
    final clean = rawModel.trim();
    if (_isModelCompatibleWithProvider(provider, clean) &&
        (!requireVisionDetection ||
            SimpleAiClient.detectVisionModel(clean, clean))) {
      return clean;
    }
    return provider.defaultVisionModelId;
  }

  static bool _isModelCompatibleWithProvider(
    SimpleProviderType provider,
    String modelId,
  ) {
    final m = modelId.trim().toLowerCase();
    if (m.isEmpty) return false;
    // Reject leftover OpenRouter slash/`:free` model defaults on non-OpenRouter providers
    if (provider == SimpleProviderType.gemini) {
      return !m.contains('/') && !m.endsWith(':free');
    }
    if (provider != SimpleProviderType.openrouter &&
        provider != SimpleProviderType.custom &&
        m.endsWith(':free')) {
      return false;
    }
    return true;
  }

  static String _resolveCompatibleBaseUrl(
    SimpleProviderType provider,
    String configuredUrl,
    WorkspacePrefsState prefs,
  ) {
    final clean = configuredUrl.trim();
    if (clean.isEmpty) return prefs.finderUrlFor(provider);
    if (provider != SimpleProviderType.custom &&
        provider != SimpleProviderType.openrouter &&
        clean.contains('openrouter.ai')) {
      return prefs.finderUrlFor(provider);
    }
    return clean;
  }

  static bool _isUsableKey(SimpleProviderType provider, String sanitizedKey) {
    if (provider == SimpleProviderType.custom) {
      return sanitizedKey.isNotEmpty;
    }
    if (sanitizedKey.isEmpty) return false;
    return SimpleAiClient.validateProviderKeyMismatch(provider, sanitizedKey) ==
        null;
  }

  static String? _firstUsableKey(
    SimpleProviderType provider,
    List<String> candidates,
  ) {
    for (final raw in candidates) {
      final clean = SimpleAiClient.sanitizeApiKey(raw);
      if (_isUsableKey(provider, clean)) return clean;
    }
    return null;
  }

  /// Runs Vision OCR over every sparse page in [layout] (restricted to [startPage1Based..endPage1Based] if set).
  ///
  /// Throws [MissingVisionKeyException] if sparse pages require OCR and no Vision API key is configured.
  Future<PdfOcrResult> ocrSparsePages({
    required DocumentLayout layout,
    required WorkspacePrefsState prefs,
    String sourceFilePath = '',
    SimpleProviderType? activeDocsProvider,
    String? activeDocsBaseUrl,
    String? activeDocsApiKey,
    String? activeDocsModelId,
    int minReadableChars = defaultMinReadableChars,
    int? startPage1Based,
    int? endPage1Based,
    CancelToken? cancelToken,
    void Function(int completedPages, int totalPages, String statusMessage)?
        onProgress,
  }) async {
    final normalizedLayout = ensurePagesForTotal(layout);
    final sparseIndices = findSparsePdfPageIndices(
      normalizedLayout,
      minReadableChars: minReadableChars,
      startPage1Based: startPage1Based,
      endPage1Based: endPage1Based,
    );
    if (sparseIndices.isEmpty) {
      return PdfOcrResult(
        layout: normalizedLayout,
        ocrPagesAttempted: 0,
        ocrPagesSucceeded: 0,
        extractedBlockCount: 0,
        failedPageNumbers: const <int>[],
        visionModelUsed: '',
      );
    }

    final config = resolveVisionConfig(
      prefs,
      activeDocsProvider: activeDocsProvider,
      activeDocsBaseUrl: activeDocsBaseUrl,
      activeDocsApiKey: activeDocsApiKey,
      activeDocsModelId: activeDocsModelId,
    );
    if (config == null) {
      throw const MissingVisionKeyException();
    }

    // Reuse existing rendered plates when available; ask native renderer for missing pages.
    final pageBytesMap = <int, Uint8List>{};
    final indicesNeedingRender = <int>[];
    for (final pIdx in sparseIndices) {
      final cached = _findExistingPageImageBytes(normalizedLayout, pIdx);
      if (cached != null && cached.isNotEmpty) {
        pageBytesMap[pIdx] = cached;
      } else {
        indicesNeedingRender.add(pIdx);
      }
    }

    if (indicesNeedingRender.isNotEmpty) {
      final rendered = await _renderPages(sourceFilePath, indicesNeedingRender);
      pageBytesMap.addAll(rendered);
    }

    final parsedByPage = <int, OcrParsedPage>{};
    final renderedForArtByPage = <int, Uint8List>{};
    final sourceArtBytesByPage = <int, Uint8List>{};
    final croppedByPage = <int, List<_CroppedOcrIllustration>>{};
    final failedPageNumbers = <int>[];
    int extractedBlocks = 0;

    // Adaptive parallel OCR worker pool: safe (2) for free-tier models, fast (3) for paid models.
    final bool isLikelyFreeOcr = config.modelId.toLowerCase().contains(':free') ||
        (config.provider.name.toLowerCase().contains('gemini') &&
            !config.modelId.toLowerCase().contains('pro'));
    final int maxOcrConcurrency = isLikelyFreeOcr ? 2 : 3;
    int completedSteps = 0;

    Future<void> processOcrPage(int step) async {
      if (cancelToken?.isCancelled ?? false) {
        throw DioException.requestCancelled(
          requestOptions: RequestOptions(path: 'pdf_ocr'),
          reason: 'OCR cancelled by user',
        );
      }

      final pIdx = sparseIndices[step];
      final pageNum = normalizedLayout.pages[pIdx].pageNumber;
      onProgress?.call(
        completedSteps,
        sparseIndices.length,
        'در حال استخراج متن صفحه $pageNum (${completedSteps + 1}/${sparseIndices.length}) با OCR...',
      );

      final rawBytes = pageBytesMap[pIdx];
      if (rawBytes == null || rawBytes.isEmpty) {
        failedPageNumbers.add(pageNum);
        completedSteps++;
        return;
      }

      final preparedJpeg = _prepareJpegForOcr(rawBytes);
      renderedForArtByPage[pIdx] = preparedJpeg;
      sourceArtBytesByPage[pIdx] = rawBytes;

      try {
        final responseText = await _callVisionWithBackoff(
          config: config,
          prompt: _buildOcrPrompt(),
          base64Jpeg: base64Encode(preparedJpeg),
          cancelToken: cancelToken,
        );
        final parsed = parseOcrResponse(responseText);
        parsedByPage[pIdx] = parsed;
        extractedBlocks += parsed.blocks.length;

        if (parsed.illustrations.isNotEmpty) {
          final ocrChars = _countParsedReadableChars(parsed.blocks);
          final crops = <_CroppedOcrIllustration>[];
          for (final ill in parsed.illustrations) {
            final cropped = cropIllustrationFromPage(
                  rawBytes,
                  ill.box2d,
                  ocrCharsOnPage: ocrChars,
                ) ??
                cropIllustrationFromPage(
                  preparedJpeg,
                  ill.box2d,
                  ocrCharsOnPage: ocrChars,
                );
            if (cropped != null) {
              crops.add(
                _CroppedOcrIllustration(
                  bytes: cropped.bytes,
                  width: cropped.width,
                  height: cropped.height,
                  box2d: ill.box2d,
                  caption: ill.caption,
                ),
              );
            }
          }
          if (crops.isNotEmpty) {
            croppedByPage[pIdx] = crops;
          }
        }
      } on DioException catch (e) {
        if (CancelToken.isCancel(e)) rethrow;
        debugPrint('[PdfOcrFallback] Page $pageNum OCR failed: $e');
        failedPageNumbers.add(pageNum);
      } catch (e) {
        debugPrint('[PdfOcrFallback] Page $pageNum OCR failed: $e');
        failedPageNumbers.add(pageNum);
      } finally {
        completedSteps++;
      }
    }

    int nextOcrStep = 0;
    final ocrWorkerCount = maxOcrConcurrency.clamp(1, sparseIndices.length);
    await Future.wait(
      List.generate(ocrWorkerCount, (_) async {
        while (true) {
          if (cancelToken?.isCancelled ?? false) return;
          final s = nextOcrStep++;
          if (s >= sparseIndices.length) return;
          await processOcrPage(s);
        }
      }),
    );

    final updatedPages = <PageLayout>[];
    for (int pIdx = 0; pIdx < normalizedLayout.pages.length; pIdx++) {
      final origPage = normalizedLayout.pages[pIdx];
      final parsed = parsedByPage[pIdx];
      if (parsed == null) {
        updatedPages.add(origPage);
        continue;
      }

      final ocrChars = _countParsedReadableChars(parsed.blocks);
      final List<DocumentElement> newElements = <DocumentElement>[];
      final pageCrops = croppedByPage[pIdx] ?? const <_CroppedOcrIllustration>[];
      int readingOrder = origPage.elements.isNotEmpty
          ? origPage.elements.first.readingOrder
          : pIdx * 100;

      final srcLang = prefs.docsSourceLang
          .trim()
          .toLowerCase()
          .split(RegExp(r'[-_]'))
          .first;
      final tgtLang = prefs.docsTargetLang
          .trim()
          .toLowerCase()
          .split(RegExp(r'[-_]'))
          .first;
      final allowPersianOcrNorm =
          srcLang == 'fa' || (srcLang == 'auto' && tgtLang == 'fa');

      String normalizeOcrText(String raw) {
        var clean = cleanPdfKerning(dehyphenateText(raw.trim()));
        if (allowPersianOcrNorm &&
            clean.isNotEmpty &&
            PersianTypographyEngine.isPersianText(clean)) {
          clean = PersianTypographyEngine.normalizeArabicToPersian(clean);
        }
        return clean;
      }

      final textBlocksForPage = <TextBlock>[];
      for (final b in parsed.blocks) {
        final clean = normalizeOcrText(b.text);
        if (clean.isEmpty) continue;
        final isHeading = b.label == DocItemLabel.sectionHeader;
        final isSecondary =
            b.label == DocItemLabel.caption || b.label == DocItemLabel.footnote;
        textBlocksForPage.add(
          DocumentElement.textBlock(
            text: clean,
            orig: clean,
            fontSize: isHeading ? 16.0 : (isSecondary ? 9.5 : 12.0),
            fontWeight: isHeading ? 'bold' : 'normal',
            fontStyle: b.label == DocItemLabel.caption ? 'italic' : 'normal',
            label: b.label,
            contentLayer: b.label == DocItemLabel.footnote
                ? ContentLayer.notes
                : ContentLayer.body,
            readingOrder: readingOrder++,
          ) as TextBlock,
        );
      }

      // Ensure each cropped illustration with a caption has a separate caption TextBlock
      if (pageCrops.isNotEmpty) {
        for (final crop in pageCrops) {
          final capClean = normalizeOcrText(crop.caption);
          if (capClean.isEmpty) continue;
          final alreadyPresent = textBlocksForPage.any(
            (tb) =>
                tb.label == DocItemLabel.caption ||
                tb.text.toLowerCase().contains(capClean.toLowerCase()),
          );
          if (!alreadyPresent) {
            final insertAt = _estimateInsertIndexForBox(
              crop.box2d,
              textBlocksForPage.length,
            ).clamp(0, textBlocksForPage.length);
            textBlocksForPage.insert(
              insertAt,
              DocumentElement.textBlock(
                text: capClean,
                orig: capClean,
                fontSize: 9.5,
                fontStyle: 'italic',
                label: DocItemLabel.caption,
                contentLayer: ContentLayer.body,
                readingOrder: readingOrder++,
              ) as TextBlock,
            );
          }
        }
      }

      if (pageCrops.isNotEmpty) {
        // Place cropped ImageBlocks right before their matching caption block (or proportional Y position)
        final insertedBeforeIdx = <int, List<ImageBlock>>{};
        final trailingImages = <ImageBlock>[];
        for (final crop in pageCrops) {
          final imgBlock = DocumentElement.imageBlock(
            imageBytes: crop.bytes,
            width: crop.width.toDouble(),
            height: crop.height.toDouble(),
            mimeType: 'image/jpeg',
            altText: crop.caption,
            readingOrder: readingOrder++,
          ) as ImageBlock;
          final matchedIdx = _findMatchingCaptionBlockIndex(
            textBlocksForPage,
            crop.caption,
          );
          if (matchedIdx >= 0) {
            insertedBeforeIdx.putIfAbsent(matchedIdx, () => []).add(imgBlock);
          } else {
            final pos = _estimateInsertIndexForBox(
              crop.box2d,
              textBlocksForPage.length,
            );
            if (pos >= textBlocksForPage.length) {
              trailingImages.add(imgBlock);
            } else {
              insertedBeforeIdx.putIfAbsent(pos, () => []).add(imgBlock);
            }
          }
        }

        for (int ti = 0; ti < textBlocksForPage.length; ti++) {
          final beforeImgs = insertedBeforeIdx[ti];
          if (beforeImgs != null) {
            newElements.addAll(beforeImgs);
          }
          newElements.add(textBlocksForPage[ti]);
        }
        newElements.addAll(trailingImages);
      } else {
        newElements.addAll(textBlocksForPage);
        // Legacy fallback ONLY when Vision flagged an illustration without bounding box on a low-text plate
        if (parsed.illustrations.isEmpty &&
            parsed.hasIllustration &&
            ocrChars < 25) {
          final existingImgBlocks = origPage.imageBlocks;
          if (existingImgBlocks.isNotEmpty) {
            for (final ib in existingImgBlocks) {
              newElements.add(
                DocumentElement.imageBlock(
                  imageBytes: ib.imageBytes,
                  mimeType: ib.mimeType,
                  altText: ib.altText.isNotEmpty
                      ? ib.altText
                      : parsed.illustrationCaption,
                  readingOrder: readingOrder++,
                ),
              );
            }
          } else if (renderedForArtByPage.containsKey(pIdx)) {
            newElements.add(
              DocumentElement.imageBlock(
                imageBytes: renderedForArtByPage[pIdx]!,
                mimeType: 'image/jpeg',
                altText: parsed.illustrationCaption,
                readingOrder: readingOrder++,
              ),
            );
          }
        }
      }

      updatedPages.add(
        PageLayout(
          pageNumber: origPage.pageNumber,
          elements:
              newElements.isNotEmpty ? newElements : origPage.elements,
          pageWidth: origPage.pageWidth,
          pageHeight: origPage.pageHeight,
        ),
      );
    }

    final updatedImages = _rebuildExtractedImagesAfterOcr(
      pages: updatedPages,
      originalImages: normalizedLayout.extractedImages,
      parsedByPage: parsedByPage,
      renderedForArtByPage: renderedForArtByPage,
      croppedByPage: croppedByPage,
    );

    final updatedLayout = DocumentLayout(
      pages: updatedPages,
      title: normalizedLayout.title,
      author: normalizedLayout.author,
      defaultDirection: normalizedLayout.defaultDirection,
      totalPages: math.max(normalizedLayout.totalPages, updatedPages.length),
      sourceFormat: normalizedLayout.sourceFormat,
      extractedImages: updatedImages,
    );

    onProgress?.call(
      sparseIndices.length,
      sparseIndices.length,
      'استخراج OCR کامل شد (${parsedByPage.length}/${sparseIndices.length} صفحه).',
    );

    return PdfOcrResult(
      layout: updatedLayout,
      ocrPagesAttempted: sparseIndices.length,
      ocrPagesSucceeded: parsedByPage.length,
      extractedBlockCount: extractedBlocks,
      failedPageNumbers: failedPageNumbers,
      visionModelUsed: config.modelId,
    );
  }

  Future<Map<int, Uint8List>> _renderPages(
    String sourceFilePath,
    List<int> pageIndices0Based,
  ) async {
    if (_pageRenderer != null) {
      return _pageRenderer!(sourceFilePath, pageIndices0Based);
    }
    if (sourceFilePath.trim().isEmpty || kIsWeb || !Platform.isAndroid) {
      return const <int, Uint8List>{};
    }

    try {
      final rawMap = await _pdfRendererChannel
          .invokeMapMethod<dynamic, dynamic>('renderPdfPages', <String, dynamic>{
        'path': sourceFilePath.trim(),
        'pageIndices': pageIndices0Based,
        'maxEdgePx': 1650,
      });
      if (rawMap == null || rawMap.isEmpty) return const <int, Uint8List>{};

      final out = <int, Uint8List>{};
      for (final entry in rawMap.entries) {
        final idx = entry.key is int
            ? entry.key as int
            : int.tryParse(entry.key.toString());
        final filePath = entry.value?.toString().trim() ?? '';
        if (idx == null || filePath.isEmpty) continue;
        final file = File(filePath);
        if (!await file.exists()) continue;
        final bytes = await file.readAsBytes();
        if (bytes.isNotEmpty) {
          out[idx] = bytes;
        }
        try {
          await file.delete();
        } catch (_) {}
      }
      return out;
    } catch (e) {
      debugPrint('[PdfOcrFallback] Android renderPdfPages failed: $e');
      return const <int, Uint8List>{};
    }
  }

  Uint8List? _findExistingPageImageBytes(DocumentLayout layout, int pageIdx) {
    final pageImages = layout.extractedImages
        .where(
          (im) =>
              im.pageIndex == pageIdx &&
              im.bytes.isNotEmpty &&
              !ExtractedImage.isJunkImage(
                im.name,
                im.bytes.length,
                width: im.width,
                height: im.height,
              ),
        )
        .toList();

    for (final im in pageImages) {
      if (im.name.startsWith('pdf_plate_p') || im.name == 'pdf_cover.jpg') {
        return im.bytes;
      }
    }
    if (pageImages.length == 1) {
      return pageImages.first.bytes;
    }
    if (pageIdx >= 0 && pageIdx < layout.pages.length) {
      final blocks = layout.pages[pageIdx].imageBlocks;
      if (blocks.length == 1 && blocks.first.imageBytes.length >= 10240) {
        return blocks.first.imageBytes;
      }
    }
    return null;
  }

  Uint8List _prepareJpegForOcr(Uint8List rawBytes) {
    try {
      final decoded = img.decodeImage(rawBytes);
      if (decoded == null) return rawBytes;
      const maxEdge = 1600;
      final longest = math.max(decoded.width, decoded.height);
      final img.Image target;
      if (longest > maxEdge) {
        target = decoded.width >= decoded.height
            ? img.copyResize(decoded, width: maxEdge)
            : img.copyResize(decoded, height: maxEdge);
      } else {
        target = decoded;
      }
      return Uint8List.fromList(img.encodeJpg(target, quality: 88));
    } catch (_) {
      return rawBytes;
    }
  }

  Future<String> _callVisionWithBackoff({
    required ResolvedVisionConfig config,
    required String prompt,
    required String base64Jpeg,
    CancelToken? cancelToken,
  }) async {
    const retryDelays = <int>[3, 6, 12];
    int attempt = 0;

    while (true) {
      if (cancelToken?.isCancelled ?? false) {
        throw DioException.requestCancelled(
          requestOptions: RequestOptions(path: config.baseUrl),
          reason: 'OCR cancelled',
        );
      }
      try {
        if (_visionCaller != null) {
          return await _visionCaller!(
            config: config,
            prompt: prompt,
            base64Jpeg: base64Jpeg,
            cancelToken: cancelToken,
          );
        }
        return await _aiClient.completeVision(
          provider: config.provider,
          baseUrl: config.baseUrl,
          apiKey: config.apiKey,
          model: config.modelId,
          prompt: prompt,
          base64Jpeg: base64Jpeg,
          temperature: 0.15,
          cancelToken: cancelToken,
        );
      } on DioException catch (e) {
        if (CancelToken.isCancel(e)) rethrow;
        if (attempt >= retryDelays.length || !_isRetryableError(e)) rethrow;
        await _cancellableDelay(
          Duration(seconds: retryDelays[attempt++]),
          cancelToken,
        );
      } catch (e) {
        if (attempt >= retryDelays.length || !_isRetryableError(e)) rethrow;
        await _cancellableDelay(
          Duration(seconds: retryDelays[attempt++]),
          cancelToken,
        );
      }
    }
  }

  bool _isRetryableError(Object e) {
    if (SimpleAiClient.isRateLimitError(e) ||
        SimpleAiClient.isTransientOverloadError(e)) {
      return true;
    }
    final msg = e.toString().toLowerCase();
    return msg.contains('timeout') ||
        msg.contains('socket') ||
        msg.contains('connection');
  }

  Future<void> _cancellableDelay(
    Duration delay,
    CancelToken? cancelToken,
  ) async {
    final steps = math.max(1, (delay.inMilliseconds / 250).ceil());
    final stepDuration =
        Duration(milliseconds: (delay.inMilliseconds / steps).round());
    for (int i = 0; i < steps; i++) {
      if (cancelToken?.isCancelled ?? false) {
        throw DioException.requestCancelled(
          requestOptions: RequestOptions(path: 'delay'),
          reason: 'Cancelled',
        );
      }
      await Future.delayed(stepDuration);
    }
  }

  /// Crops [pageImageBytes] strictly to a normalized `0..1000` `[ymin, xmin, ymax, xmax]`
  /// illustration bounding box so scanned body text is never duplicated as raster pixels.
  @visibleForTesting
  static ({Uint8List bytes, int width, int height})? cropIllustrationFromPage(
    Uint8List pageImageBytes,
    List<int> box2d, {
    int ocrCharsOnPage = 0,
  }) {
    if (pageImageBytes.isEmpty || box2d.length != 4) return null;
    int ymin = box2d[0].clamp(0, 1000);
    int xmin = box2d[1].clamp(0, 1000);
    int ymax = box2d[2].clamp(0, 1000);
    int xmax = box2d[3].clamp(0, 1000);
    if (ymin > ymax) {
      final tmp = ymin;
      ymin = ymax;
      ymax = tmp;
    }
    if (xmin > xmax) {
      final tmp = xmin;
      xmin = xmax;
      xmax = tmp;
    }
    final normH = ymax - ymin;
    final normW = xmax - xmin;
    if (normH < 25 || normW < 25) return null;
    // Guard against uncropped full-page bounding boxes on text-heavy scanned pages
    if (ocrCharsOnPage >= 60 && (normH * normW) >= 940000) return null;

    try {
      final decoded = img.decodeImage(pageImageBytes);
      if (decoded == null || decoded.width < 10 || decoded.height < 10) {
        return null;
      }
      final top = ((ymin / 1000.0) * decoded.height)
          .round()
          .clamp(0, decoded.height - 1);
      final left =
          ((xmin / 1000.0) * decoded.width).round().clamp(0, decoded.width - 1);
      final bottom = ((ymax / 1000.0) * decoded.height)
          .round()
          .clamp(top + 1, decoded.height);
      final right = ((xmax / 1000.0) * decoded.width)
          .round()
          .clamp(left + 1, decoded.width);
      final cropW = right - left;
      final cropH = bottom - top;
      if (cropW < 16 || cropH < 16) return null;

      final cropped = img.copyCrop(
        decoded,
        x: left,
        y: top,
        width: cropW,
        height: cropH,
      );
      final jpgBytes = Uint8List.fromList(img.encodeJpg(cropped, quality: 90));
      if (jpgBytes.isEmpty) return null;
      return (bytes: jpgBytes, width: cropped.width, height: cropped.height);
    } catch (_) {
      return null;
    }
  }

  static String _buildOcrPrompt() {
    return '''Transcribe ALL visible printed or handwritten text from this document page image accurately in its ORIGINAL language and script (do NOT translate it).
Preserve exact wording, paragraph boundaries, poetic/verse line breaks (never merge separate lines of a poem into a single paragraph), section headings, figure captions, and footnotes in natural reading order (top-to-bottom; column-by-column; RTL for Persian/Arabic/Hebrew, LTR for Latin/Cyrillic/Greek, standard order for CJK).
Skip tiny running headers/footers or isolated edge page numbers unless they are a chapter title.
Fix obvious visual OCR letter/dot/homoglyph confusions using surrounding context (e.g., Persian/Arabic visually similar letters such as ایزاناگی vs ایراناگی, کائوس vs خانوس, نرینه vs ترینه, بامبو vs امبو, آغشته vs آباشه) while keeping proper nouns, character names, and mythological/technical terms 100% consistent across all pages of the document — without inventing or paraphrasing sentences.

Also inspect whether this page contains any REAL illustrations, drawings, diagrams, charts, photographs, or artwork plates:
- Return tight bounding-box coordinates (`[ymin, xmin, ymax, xmax]` normalized strictly to `0..1000`) ONLY for the actual visual illustration/photo/diagram area.
- STRICTLY EXCLUDE body text paragraphs/columns, running headers, footers, page numbers, page borders, and horizontal rules from `box_2d`.
- If the page contains ONLY scanned text (no distinct illustration), return `"has_illustration": false` and `"illustrations": []`.
- Extract every image caption cleanly as a separate `"caption"` text block placed right after/under its illustration in `"blocks"`.

Return ONLY strict JSON (no extra commentary) using this schema:
{
  "has_illustration": true or false,
  "illustrations": [
    {"box_2d": [ymin, xmin, ymax, xmax], "caption": "caption text if present, else empty string"}
  ],
  "blocks": [
    {"label": "heading" | "paragraph" | "caption" | "footnote", "text": "..."}
  ]
}''';
  }

  /// Parses structured Vision OCR JSON with fallback to recovered objects or plain paragraphs.
  @visibleForTesting
  static OcrParsedPage parseOcrResponse(String rawResponse) {
    final cleaned = rawResponse
        .replaceAll(RegExp(r'^```(?:json)?\s*', caseSensitive: false), '')
        .replaceAll(RegExp(r'\s*```$'), '')
        .trim();

    if (cleaned.isEmpty) {
      return const OcrParsedPage(
        hasIllustration: false,
        illustrationCaption: '',
        illustrations: <OcrIllustrationBox>[],
        blocks: <OcrParsedBlock>[],
      );
    }

    try {
      dynamic decoded;
      try {
        decoded = jsonDecode(cleaned);
      } catch (_) {
        final objMatch = RegExp(r'\{[\s\S]*\}').firstMatch(cleaned);
        if (objMatch != null) {
          decoded = jsonDecode(objMatch.group(0)!);
        } else {
          final arrMatch = RegExp(r'\[[\s\S]*\]').firstMatch(cleaned);
          if (arrMatch != null) {
            decoded = jsonDecode(arrMatch.group(0)!);
          }
        }
      }

      if (decoded is Map) {
        final topCap = (decoded['illustration_caption'] ?? '').toString().trim();
        final illustrations = _parseIllustrationList(decoded, fallbackCaption: topCap);
        final hasIll = illustrations.isNotEmpty || decoded['has_illustration'] == true;
        final resolvedCap = illustrations.isNotEmpty &&
                illustrations.first.caption.isNotEmpty
            ? illustrations.first.caption
            : topCap;
        final rawBlocks = decoded['blocks'];
        final blocks = _parseBlockList(rawBlocks);
        if (blocks.isNotEmpty || hasIll) {
          return OcrParsedPage(
            hasIllustration: hasIll,
            illustrationCaption: resolvedCap,
            illustrations: illustrations,
            blocks: blocks,
          );
        }
      } else if (decoded is List) {
        final blocks = _parseBlockList(decoded);
        if (blocks.isNotEmpty) {
          return OcrParsedPage(
            hasIllustration: false,
            illustrationCaption: '',
            illustrations: const <OcrIllustrationBox>[],
            blocks: blocks,
          );
        }
      }
    } catch (_) {}

    // Partial JSON recovery when model response was cut off near max tokens
    final partialBlocks = <OcrParsedBlock>[];
    final pairRegex = RegExp(
      r'"label"\s*:\s*"([^"]+)"[\s\S]{0,60}?"text"\s*:\s*"((?:\\.|[^"\\])+)"',
    );
    for (final m in pairRegex.allMatches(cleaned)) {
      final lbl = _mapOcrLabel(m.group(1) ?? 'paragraph');
      final txt = _unescapeJsonString(m.group(2) ?? '').trim();
      if (txt.isNotEmpty) {
        partialBlocks.add(OcrParsedBlock(label: lbl, text: txt));
      }
    }
    if (partialBlocks.isNotEmpty) {
      final illTrue = RegExp(r'"has_illustration"\s*:\s*true').hasMatch(cleaned);
      return OcrParsedPage(
        hasIllustration: illTrue,
        illustrationCaption: '',
        illustrations: const <OcrIllustrationBox>[],
        blocks: partialBlocks,
      );
    }

    // Plain-text fallback when the Vision model ignored JSON schema
    final paragraphs = cleaned
        .split(RegExp(r'\n\s*\n+'))
        .map((p) => p.trim())
        .where((p) => p.isNotEmpty && p != '{' && p != '}')
        .toList();
    return OcrParsedPage(
      hasIllustration: false,
      illustrationCaption: '',
      illustrations: const <OcrIllustrationBox>[],
      blocks: [
        for (final p in paragraphs)
          OcrParsedBlock(
            label: p.startsWith('#')
                ? DocItemLabel.sectionHeader
                : DocItemLabel.paragraph,
            text: p.replaceFirst(RegExp(r'^#+\s*'), ''),
          ),
      ],
    );
  }

  static List<OcrIllustrationBox> _parseIllustrationList(
    Map decoded, {
    String fallbackCaption = '',
  }) {
    final out = <OcrIllustrationBox>[];
    final rawList = decoded['illustrations'] ?? decoded['illustration_boxes'];
    if (rawList is List) {
      for (final item in rawList) {
        if (item is Map) {
          final box = _parseBox2d(
            item['box_2d'] ??
                item['bbox'] ??
                item['bounding_box'] ??
                item['bounds'] ??
                item['box'],
          );
          if (box != null) {
            final cap = (item['caption'] ?? fallbackCaption).toString().trim();
            out.add(OcrIllustrationBox(box2d: box, caption: cap));
          }
        } else if (item is List) {
          final box = _parseBox2d(item);
          if (box != null) {
            out.add(OcrIllustrationBox(box2d: box, caption: fallbackCaption));
          }
        }
      }
    }
    if (out.isEmpty) {
      final topBox = _parseBox2d(
        decoded['box_2d'] ??
            decoded['illustration_box'] ??
            decoded['bbox'] ??
            decoded['bounding_box'],
      );
      if (topBox != null) {
        out.add(OcrIllustrationBox(box2d: topBox, caption: fallbackCaption));
      }
    }
    out.sort((a, b) => a.box2d[0].compareTo(b.box2d[0]));
    return out;
  }

  static List<int>? _parseBox2d(dynamic raw) {
    if (raw is! List || raw.length != 4) return null;
    final nums = <int>[];
    for (final v in raw) {
      if (v is num) {
        nums.add(v.round().clamp(0, 1000));
      } else {
        final parsed = double.tryParse(v.toString().trim());
        if (parsed == null) return null;
        nums.add(parsed.round().clamp(0, 1000));
      }
    }
    int ymin = nums[0], xmin = nums[1], ymax = nums[2], xmax = nums[3];
    if (ymin > ymax) {
      final t = ymin;
      ymin = ymax;
      ymax = t;
    }
    if (xmin > xmax) {
      final t = xmin;
      xmin = xmax;
      xmax = t;
    }
    if ((ymax - ymin) < 25 || (xmax - xmin) < 25) return null;
    return <int>[ymin, xmin, ymax, xmax];
  }

  static List<OcrParsedBlock> _parseBlockList(dynamic rawBlocks) {
    if (rawBlocks is! List) return const <OcrParsedBlock>[];
    final out = <OcrParsedBlock>[];
    for (final item in rawBlocks) {
      if (item is Map) {
        final rawText = (item['text'] ?? '').toString().trim();
        if (rawText.isEmpty) continue;
        final rawLabel = (item['label'] ?? 'paragraph').toString();
        out.add(
          OcrParsedBlock(
            label: _mapOcrLabel(rawLabel),
            text: rawText,
          ),
        );
      } else if (item is String && item.trim().isNotEmpty) {
        out.add(
          OcrParsedBlock(
            label: DocItemLabel.paragraph,
            text: item.trim(),
          ),
        );
      }
    }
    return out;
  }

  static DocItemLabel _mapOcrLabel(String rawLabel) {
    switch (rawLabel.trim().toLowerCase()) {
      case 'heading':
      case 'title':
      case 'section_header':
      case 'sectionheader':
        return DocItemLabel.sectionHeader;
      case 'caption':
        return DocItemLabel.caption;
      case 'footnote':
      case 'note':
        return DocItemLabel.footnote;
      default:
        return DocItemLabel.paragraph;
    }
  }

  static String _unescapeJsonString(String raw) {
    return raw
        .replaceAll(r'\n', '\n')
        .replaceAll(r'\t', '\t')
        .replaceAll(r'\"', '"')
        .replaceAll(r'\\', '\\');
  }

  static int _countParsedReadableChars(List<OcrParsedBlock> blocks) {
    int total = 0;
    for (final b in blocks) {
      total += _readableCharRegex.allMatches(b.text).length;
    }
    return total;
  }

  static int _findMatchingCaptionBlockIndex(
    List<TextBlock> blocks,
    String caption,
  ) {
    if (blocks.isEmpty) return -1;
    final capLower = caption.trim().toLowerCase();
    if (capLower.isNotEmpty) {
      for (int i = 0; i < blocks.length; i++) {
        if (blocks[i].text.toLowerCase().contains(capLower)) {
          return i;
        }
      }
    }
    for (int i = 0; i < blocks.length; i++) {
      if (blocks[i].label == DocItemLabel.caption) {
        return i;
      }
    }
    return -1;
  }

  static int _estimateInsertIndexForBox(List<int> box2d, int blockCount) {
    if (blockCount <= 0 || box2d.length != 4) return 0;
    final midY = (box2d[0] + box2d[2]) / 2.0;
    if (midY < 280) return 0;
    if (midY >= 720) return blockCount;
    return ((midY / 1000.0) * blockCount).round().clamp(0, blockCount);
  }

  List<ExtractedImage> _rebuildExtractedImagesAfterOcr({
    required List<PageLayout> pages,
    required List<ExtractedImage> originalImages,
    required Map<int, OcrParsedPage> parsedByPage,
    required Map<int, Uint8List> renderedForArtByPage,
    required Map<int, List<_CroppedOcrIllustration>> croppedByPage,
  }) {
    final kept = <({ExtractedImage image, bool isCropped, List<int>? box2d})>[];
    final existingByPage = <int, List<ExtractedImage>>{};
    for (final im in originalImages) {
      if (im.pageIndex >= 0) {
        existingByPage.putIfAbsent(im.pageIndex, () => []).add(im);
      }
    }

    // 1. Keep images from pages NOT processed by OCR
    for (final im in originalImages) {
      if (!parsedByPage.containsKey(im.pageIndex)) {
        kept.add((image: im, isCropped: false, box2d: null));
      }
    }

    // 2. For OCR-processed pages, emit ONLY cropped bounding-box illustrations
    // (or legacy low-text plate fallback if Vision didn't support box_2d),
    // and emit ZERO images on text-only scanned pages.
    for (final entry in parsedByPage.entries) {
      final pIdx = entry.key;
      final parsed = entry.value;
      final ocrChars = _countParsedReadableChars(parsed.blocks);
      final pageCrops = croppedByPage[pIdx] ?? const <_CroppedOcrIllustration>[];
      final pageImgs = existingByPage[pIdx] ?? const <ExtractedImage>[];

      if (pageCrops.isNotEmpty) {
        for (int ci = 0; ci < pageCrops.length; ci++) {
          final crop = pageCrops[ci];
          kept.add((
            image: ExtractedImage(
              bytes: crop.bytes,
              isCover: pIdx == 0 && ocrChars < 100 && pageCrops.length == 1,
              afterBlockIndex: -1,
              mimeType: 'image/jpeg',
              name: 'ocr_illustration_p${pIdx + 1}_${ci + 1}.jpg',
              width: crop.width,
              height: crop.height,
              pageIndex: pIdx,
              caption: crop.caption,
            ),
            isCropped: true,
            box2d: crop.box2d,
          ));
        }
      } else if (parsed.illustrations.isEmpty &&
          parsed.hasIllustration &&
          ocrChars < 25) {
        final usable = pageImgs
            .where(
              (im) => !ExtractedImage.isJunkImage(
                im.name,
                im.bytes.length,
                width: im.width,
                height: im.height,
              ),
            )
            .toList();
        if (usable.isNotEmpty) {
          for (final im in usable) {
            kept.add((
              image: ExtractedImage(
                bytes: im.bytes,
                isCover: im.isCover && pIdx == 0 && ocrChars < 100,
                afterBlockIndex: im.afterBlockIndex,
                mimeType: im.mimeType,
                name: im.name,
                width: im.width,
                height: im.height,
                id: im.id,
                pageIndex: pIdx,
                caption: im.caption.isNotEmpty
                    ? im.caption
                    : parsed.illustrationCaption,
                tempFilePath: im.tempFilePath,
              ),
              isCropped: false,
              box2d: null,
            ));
          }
        } else if (renderedForArtByPage.containsKey(pIdx)) {
          final bytes = renderedForArtByPage[pIdx]!;
          kept.add((
            image: ExtractedImage(
              bytes: bytes,
              isCover: pIdx == 0 && ocrChars < 100,
              afterBlockIndex: -1,
              mimeType: 'image/jpeg',
              name: 'ocr_illustration_p${pIdx + 1}.jpg',
              pageIndex: pIdx,
              caption: parsed.illustrationCaption,
            ),
            isCropped: false,
            box2d: null,
          ));
        }
      }
      // Text-only scanned page: emit ZERO images so low-res scan plates are never duplicated.
    }

    // 3. Recompute global afterBlockIndex and assign clean sequential IMG_N IDs
    final pageBlockRange = <int, (int start, int end)>{};
    final flatBlocks = <TextBlock>[];
    for (int pIdx = 0; pIdx < pages.length; pIdx++) {
      final start = flatBlocks.length;
      final tbs = pages[pIdx].textBlocks;
      flatBlocks.addAll(tbs);
      pageBlockRange[pIdx] = (start, flatBlocks.length - 1);
    }

    kept.sort((a, b) {
      if (a.image.isCover != b.image.isCover) {
        return a.image.isCover ? -1 : 1;
      }
      final pa = a.image.pageIndex;
      final pb = b.image.pageIndex;
      if (pa != pb) return pa.compareTo(pb);
      final ay = a.box2d != null ? a.box2d![0] : a.image.afterBlockIndex;
      final by = b.box2d != null ? b.box2d![0] : b.image.afterBlockIndex;
      return ay.compareTo(by);
    });

    final out = <ExtractedImage>[];
    for (int idx = 0; idx < kept.length; idx++) {
      final item = kept[idx];
      final im = item.image;
      int reanchoredAfter = im.afterBlockIndex;
      if (im.isCover) {
        reanchoredAfter = -1;
      } else if (im.pageIndex >= 0 && im.pageIndex < pages.length) {
        final range = pageBlockRange[im.pageIndex];
        if (range != null && range.$2 >= range.$1) {
          final pageBlocks = flatBlocks.sublist(range.$1, range.$2 + 1);
          final localCaptionIdx = _findMatchingCaptionBlockIndex(
            pageBlocks,
            im.caption,
          );
          if (item.isCropped) {
            if (localCaptionIdx >= 0) {
              // Anchor immediately BEFORE the separate caption TextBlock so the caption
              // renders right underneath the cropped illustration.
              reanchoredAfter = range.$1 + localCaptionIdx - 1;
            } else if (item.box2d != null) {
              final relOffset = _estimateInsertIndexForBox(
                item.box2d!,
                pageBlocks.length,
              );
              reanchoredAfter = range.$1 + relOffset - 1;
            } else {
              reanchoredAfter = range.$2;
            }
          } else {
            if (localCaptionIdx >= 0) {
              reanchoredAfter = range.$1 + localCaptionIdx;
            } else if (parsedByPage.containsKey(im.pageIndex) ||
                reanchoredAfter < range.$1 ||
                reanchoredAfter > range.$2) {
              reanchoredAfter = range.$2;
            }
          }
        } else {
          // Pure illustration page with 0 text blocks: anchor after last block on any prior page
          int priorEnd = -1;
          for (int pi = im.pageIndex - 1; pi >= 0; pi--) {
            final r = pageBlockRange[pi];
            if (r != null && r.$2 >= r.$1) {
              priorEnd = r.$2;
              break;
            }
          }
          reanchoredAfter = priorEnd;
        }
      }

      out.add(
        ExtractedImage(
          bytes: im.bytes,
          isCover: im.isCover,
          afterBlockIndex: reanchoredAfter,
          mimeType: im.mimeType,
          name: im.name,
          width: im.width,
          height: im.height,
          id: 'IMG_$idx',
          pageIndex: im.pageIndex,
          caption: im.caption,
          tempFilePath: im.tempFilePath,
        ),
      );
    }
    return out;
  }
}
