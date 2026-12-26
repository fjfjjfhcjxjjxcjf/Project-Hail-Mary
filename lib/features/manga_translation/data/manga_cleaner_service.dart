import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;

import '../../../core/services/simple_translation_engine.dart';
import '../domain/models/manga_models.dart';

/// Stage 3: Dual Smart Bubble Cleaner (Path A) + Optional Cloud AI Artwork Inpainting (Path B).
/// If AI Inpainting is off or no dedicated inpainting key is configured, performs
/// clean local bubble fill + subtle soft blend + strong text outline stroke without failing.
class MangaCleanerService {
  /// Ordered list of active Gemini native image-editing models (`v1beta`).
  /// Tries newer Nano Banana 2 IDs first and falls back to `gemini-2.5-flash-image`.
  static const List<String> geminiImageModels = [
    'gemini-3.1-flash-image',
    'gemini-3.1-flash-image-preview',
    'gemini-2.5-flash-image',
  ];

  static String buildGeminiInpaintUrl(String model, String apiKey) {
    final modelPath =
        model.startsWith('models/') ? model.substring('models/'.length) : model;
    return 'https://generativelanguage.googleapis.com/v1beta/models/$modelPath:generateContent?key=$apiKey';
  }

  /// Resolves the effective API key for Stage 3 inpainting:
  /// uses dedicated [inpaintApiKey] when provided, or reuses [visionApiKey]
  /// automatically when [inpaintEngine] is `geminiAuto` and Vision provider is Gemini.
  static String resolveEffectiveInpaintKey({
    required InpaintEngineType inpaintEngine,
    required String inpaintApiKey,
    SimpleProviderType? visionProvider,
    String visionApiKey = '',
  }) {
    final dedicated = SimpleAiClient.sanitizeApiKey(inpaintApiKey);
    if (dedicated.isNotEmpty) return dedicated;
    if (inpaintEngine == InpaintEngineType.geminiAuto &&
        visionProvider == SimpleProviderType.gemini) {
      return SimpleAiClient.sanitizeApiKey(visionApiKey);
    }
    return '';
  }

  final Dio Function()? _dioFactory;

  MangaCleanerService({Dio Function()? dioFactory}) : _dioFactory = dioFactory;

  static const String _inpaintPrompt =
      'Remove ONLY the text/letters in the center of this comic/manga panel crop '
      'and seamlessly regenerate the exact underlying character hair, face, clothing, '
      'screentones, and line art to match the surrounding artwork. '
      'Preserve the exact dimensions, art style, and colors. Do not add any new text.';

  Future<Uint8List> cleanPage({
    required Uint8List originalBytes,
    required List<MangaTextRegion> regions,
    required bool enableAiInpainting,
    required InpaintEngineType inpaintEngine,
    String inpaintApiKey = '',
    String inpaintEndpoint = '',
    String inpaintModelId = '',
    SimpleProviderType? visionProvider,
    String visionApiKey = '',
    void Function(String status)? onStatus,
    void Function(MangaInpaintStats stats)? onInpaintStats,
    CancelToken? cancelToken,
  }) async {
    final result = await cleanPageWithStats(
      originalBytes: originalBytes,
      regions: regions,
      enableAiInpainting: enableAiInpainting,
      inpaintEngine: inpaintEngine,
      inpaintApiKey: inpaintApiKey,
      inpaintEndpoint: inpaintEndpoint,
      inpaintModelId: inpaintModelId,
      visionProvider: visionProvider,
      visionApiKey: visionApiKey,
      onStatus: onStatus,
      cancelToken: cancelToken,
    );
    onInpaintStats?.call(result.stats);
    return result.bytes;
  }

  /// Sends a lightweight validation request to the configured or custom inpainting model
  /// using the effective key (`resolveEffectiveInpaintKey`) and throws a clear localized error on failure.
  Future<String> testInpaintingConnection({
    required InpaintEngineType inpaintEngine,
    required String inpaintApiKey,
    String inpaintEndpoint = '',
    String inpaintModelId = '',
    SimpleProviderType? visionProvider,
    String visionApiKey = '',
    CancelToken? cancelToken,
  }) async {
    final effectiveKey = resolveEffectiveInpaintKey(
      inpaintEngine: inpaintEngine,
      inpaintApiKey: inpaintApiKey,
      visionProvider: visionProvider,
      visionApiKey: visionApiKey,
    );
    if (effectiveKey.isEmpty) {
      throw Exception(
        inpaintEngine == InpaintEngineType.geminiAuto
            ? 'کلید Inpainting خالی است (در صورت Gemini بودن بینایی می‌توانید خالی بگذارید تا کلید Vision استفاده شود).'
            : 'لطفاً کلید اختصاصی API بازسازی تصویر را وارد کنید.',
      );
    }
    if (inpaintEngine == InpaintEngineType.geminiAuto) {
      final mismatch = SimpleAiClient.validateProviderKeyMismatch(
        SimpleProviderType.gemini,
        effectiveKey,
      );
      if (mismatch != null) throw Exception(mismatch);
    }
    if (inpaintEngine == InpaintEngineType.custom &&
        inpaintEndpoint.trim().isEmpty) {
      throw Exception('برای موتور Custom وارد کردن آدرس Endpoint الزامی است.');
    }

    final tinyCanvas = img.Image(width: 16, height: 16);
    img.fill(tinyCanvas, color: img.ColorRgb8(245, 245, 245));
    final patchPng = Uint8List.fromList(img.encodePng(tinyCanvas));
    final maskImg = img.Image(width: 16, height: 16);
    img.fill(maskImg, color: img.ColorRgb8(0, 0, 0));
    final maskPng = Uint8List.fromList(img.encodePng(maskImg));
    final customModel = inpaintModelId.trim();

    try {
      if (inpaintEngine == InpaintEngineType.clipdrop) {
        await _inpaintWithClipDrop(
          apiKey: effectiveKey,
          patchPng: patchPng,
          maskPng: maskPng,
          endpoint: inpaintEndpoint.trim(),
          cancelToken: cancelToken,
        );
        return '✅ مدل آماده است (ClipDrop Cleanup)';
      } else if (inpaintEngine == InpaintEngineType.stability) {
        await _inpaintWithStability(
          apiKey: effectiveKey,
          patchPng: patchPng,
          maskPng: maskPng,
          endpoint: inpaintEndpoint.trim(),
          cancelToken: cancelToken,
        );
        return '✅ مدل آماده است (Stability Inpaint)';
      } else if (inpaintEngine == InpaintEngineType.custom) {
        await _inpaintWithCustomMultipart(
          apiKey: effectiveKey,
          endpoint: inpaintEndpoint.trim(),
          patchPng: patchPng,
          maskPng: maskPng,
          modelId: customModel,
          cancelToken: cancelToken,
        );
        final suffix = customModel.isNotEmpty ? ' ($customModel)' : '';
        return '✅ مدل آماده است$suffix';
      } else {
        final res = await _inpaintWithGemini(
          apiKey: effectiveKey,
          patchPng: patchPng,
          preferredModel: customModel.isNotEmpty ? customModel : null,
          allowChainFallback: customModel.isEmpty,
          cancelToken: cancelToken,
        );
        final activeModel =
            res?.model ?? (customModel.isNotEmpty ? customModel : geminiImageModels.first);
        return '✅ مدل آماده است ($activeModel)';
      }
    } on AiHttpException catch (e) {
      final code = e.statusCode;
      final raw = e.message;
      if (code == 429 &&
          (raw.contains('limit: 0') ||
              raw.toLowerCase().contains('limit:0') ||
              raw.toLowerCase().contains('free_tier'))) {
        throw Exception(
          '429 limit: 0 — این کلید سهمیه رایگان برای تولید/ویرایش تصویر ندارد و نیاز به فعال‌سازی Billing دارد.\n($raw)',
        );
      }
      if (code == 429) {
        throw Exception('429 — محدودیت موقت نرخ درخواست (Rate Limit): $raw');
      }
      if (code == 403) {
        throw Exception('403 — کلید فاقد مجوز یا دسترسی تصویر است: $raw');
      }
      if (code == 404) {
        throw Exception(
          '404 — مدل مورد نظر یافت نشد یا در این نسخه در دسترس نیست: $raw',
        );
      }
      throw Exception('${code ?? 'HTTP'} — $raw');
    }
  }

  Future<({Uint8List bytes, MangaInpaintStats stats})> cleanPageWithStats({
    required Uint8List originalBytes,
    required List<MangaTextRegion> regions,
    required bool enableAiInpainting,
    required InpaintEngineType inpaintEngine,
    String inpaintApiKey = '',
    String inpaintEndpoint = '',
    String inpaintModelId = '',
    SimpleProviderType? visionProvider,
    String visionApiKey = '',
    void Function(String status)? onStatus,
    CancelToken? cancelToken,
  }) async {
    if (regions.isEmpty) {
      return (
        bytes: originalBytes,
        stats: MangaInpaintStats(aiEnabled: enableAiInpainting),
      );
    }

    final artRegions = regions.where((r) => r.type.needsArtworkInpaint).toList();
    final effectiveKey = resolveEffectiveInpaintKey(
      inpaintEngine: inpaintEngine,
      inpaintApiKey: inpaintApiKey,
      visionProvider: visionProvider,
      visionApiKey: visionApiKey,
    );
    final String? geminiKeyMismatch = inpaintEngine == InpaintEngineType.geminiAuto
        ? SimpleAiClient.validateProviderKeyMismatch(
            SimpleProviderType.gemini,
            effectiveKey,
          )
        : null;
    final hasValidKey = effectiveKey.isNotEmpty && geminiKeyMismatch == null;
    final canRunRemote = enableAiInpainting &&
        hasValidKey &&
        (inpaintEngine != InpaintEngineType.custom ||
            inpaintEndpoint.trim().isNotEmpty);
    final applyLocalArtBackdrops = artRegions.isNotEmpty && !canRunRemote;

    // Path A: Instant local median-sampled bubble & narration box cleaning
    // plus tight local feathered backdrop masks for sfx/floating/title when remote inpaint is off.
    onStatus?.call('کلین هوشمند بالن‌های گفتگو و کادرهای راوی...');
    final cleanResult = await compute(
      cleanEnclosedBubblesIsolate,
      _CleanTask(
        bytes: originalBytes,
        regions: regions,
        applyLocalArtBackdrops: applyLocalArtBackdrops,
      ),
    );
    final workingBytes = cleanResult.bytes;
    for (final region in regions) {
      if (cleanResult.darkRegionIds.contains(region.id)) {
        region.isInvertedDarkBubble = true;
      }
    }

    if (artRegions.isEmpty) {
      return (
        bytes: workingBytes,
        stats: MangaInpaintStats(aiEnabled: enableAiInpainting),
      );
    }

    // If AI Inpainting is OFF, local feathered backdrop masks are already applied
    if (!enableAiInpainting) {
      for (final r in artRegions) {
        r.needsStrongOutline = true;
      }
      onStatus?.call(
        'پاک‌سازی محلی افکت‌ها و عناوین با ماسک پس‌زمینه نرم انجام شد.',
      );
      return (
        bytes: workingBytes,
        stats: MangaInpaintStats(
          totalArtRegions: artRegions.length,
          aiSucceeded: 0,
          localFallback: artRegions.length,
          aiEnabled: false,
        ),
      );
    }

    // If no usable API key / endpoint / key format mismatch, report why without failing
    if (!canRunRemote) {
      for (final r in artRegions) {
        r.needsStrongOutline = true;
      }
      final reason = geminiKeyMismatch ??
          (inpaintEngine == InpaintEngineType.custom &&
                  inpaintEndpoint.trim().isEmpty
              ? 'آدرس Endpoint بازسازی Custom وارد نشده است.'
              : 'کلید Gemini/بازسازی تصویر تنظیم نشده است.');
      onStatus?.call(
        '$reason پاک‌سازی نرم محلی اعمال شد (0 AI / ${artRegions.length} محلی).',
      );
      return (
        bytes: workingBytes,
        stats: MangaInpaintStats(
          totalArtRegions: artRegions.length,
          aiSucceeded: 0,
          localFallback: artRegions.length,
          skippedNoKey: effectiveKey.isEmpty,
          aiEnabled: true,
          lastErrorMessage: reason,
        ),
      );
    }

    final decoded = img.decodeImage(workingBytes);
    if (decoded == null) {
      return (
        bytes: workingBytes,
        stats: MangaInpaintStats(
          totalArtRegions: artRegions.length,
          aiEnabled: true,
        ),
      );
    }

    int inpaintedCount = 0;
    int fallbackCount = 0;
    int? lastErrorCode;
    String? lastInpaintError;
    String? preferredGeminiModel =
        inpaintModelId.trim().isNotEmpty ? inpaintModelId.trim() : null;
    String? modelUsed;
    bool abortRemainingRemote = false;

    for (int i = 0; i < artRegions.length; i++) {
      if (cancelToken?.isCancelled == true) {
        throw Exception('عملیات لغو شد.');
      }
      final region = artRegions[i];
      if (abortRemainingRemote) {
        if (_paintFeatheredBackdropForRegion(decoded, region)) {
          region.isInvertedDarkBubble = true;
        }
        region.needsStrongOutline = true;
        fallbackCount++;
        continue;
      }

      onStatus?.call(
        'بازسازی تصویر روی شخصیت (${i + 1}/${artRegions.length})...',
      );

      final cropSpec = _computePaddedCrop(
        region: region,
        imgW: decoded.width,
        imgH: decoded.height,
        padRatio: 0.35,
      );

      final patch = img.copyCrop(
        decoded,
        x: cropSpec.x,
        y: cropSpec.y,
        width: cropSpec.w,
        height: cropSpec.h,
      );
      final patchPng = Uint8List.fromList(img.encodePng(patch));

      Uint8List? regeneratedBytes;
      try {
        if (inpaintEngine == InpaintEngineType.clipdrop) {
          final maskPng = _buildBinaryMaskPng(cropSpec);
          regeneratedBytes = await _inpaintWithClipDrop(
            apiKey: effectiveKey,
            patchPng: patchPng,
            maskPng: maskPng,
            endpoint: inpaintEndpoint.trim(),
            cancelToken: cancelToken,
          );
          modelUsed ??= 'clipdrop-cleanup';
        } else if (inpaintEngine == InpaintEngineType.stability) {
          final maskPng = _buildBinaryMaskPng(cropSpec);
          regeneratedBytes = await _inpaintWithStability(
            apiKey: effectiveKey,
            patchPng: patchPng,
            maskPng: maskPng,
            endpoint: inpaintEndpoint.trim(),
            cancelToken: cancelToken,
          );
          modelUsed ??= 'stability-inpaint';
        } else if (inpaintEngine == InpaintEngineType.custom) {
          final maskPng = _buildBinaryMaskPng(cropSpec);
          regeneratedBytes = await _inpaintWithCustomMultipart(
            apiKey: effectiveKey,
            endpoint: inpaintEndpoint.trim(),
            patchPng: patchPng,
            maskPng: maskPng,
            modelId: inpaintModelId.trim(),
            cancelToken: cancelToken,
          );
          modelUsed ??= inpaintModelId.trim().isNotEmpty
              ? inpaintModelId.trim()
              : 'custom-inpaint';
        } else {
          final geminiRes = await _inpaintWithGemini(
            apiKey: effectiveKey,
            patchPng: patchPng,
            preferredModel: preferredGeminiModel,
            cancelToken: cancelToken,
            onStatus: onStatus,
          );
          if (geminiRes != null) {
            regeneratedBytes = geminiRes.bytes;
            preferredGeminiModel = geminiRes.model;
            modelUsed = geminiRes.model;
          }
        }
      } on AiHttpException catch (e) {
        lastErrorCode = e.statusCode ?? lastErrorCode;
        lastInpaintError = e.message;
        debugPrint(
          '[MangaCleaner] Inpaint HTTP ${e.statusCode} for ${region.id}: ${e.message}',
        );
        if (e.statusCode == 401 ||
            e.statusCode == 403 ||
            (e.statusCode == 429 && e.message.contains('limit: 0'))) {
          abortRemainingRemote = true;
        }
      } on DioException catch (e) {
        if (e.type == DioExceptionType.cancel) rethrow;
        lastErrorCode = e.response?.statusCode ?? lastErrorCode;
        lastInpaintError = SimpleAiClient.extractHttpError(
          e.response?.statusCode,
          e.response?.data,
          e.message,
        );
        debugPrint('[MangaCleaner] Inpaint Dio error: $lastInpaintError');
      } catch (e) {
        lastInpaintError = e.toString().replaceFirst('Exception: ', '');
        debugPrint('[MangaCleaner] Inpaint error for ${region.id}: $lastInpaintError');
      }

      if (regeneratedBytes != null && regeneratedBytes.isNotEmpty) {
        final regenImg = img.decodeImage(regeneratedBytes);
        if (regenImg != null) {
          final matched = (regenImg.width == cropSpec.w &&
                  regenImg.height == cropSpec.h)
              ? regenImg
              : img.copyResize(
                  regenImg,
                  width: cropSpec.w,
                  height: cropSpec.h,
                  interpolation: img.Interpolation.linear,
                );
          _compositeWithFeatheredMask(decoded, matched, cropSpec);
          inpaintedCount++;
          continue;
        }
        lastInpaintError ??= 'تصویر بازسازی‌شده از سرور قابل رمزگشایی نبود.';
      }

      if (_paintFeatheredBackdropForRegion(decoded, region)) {
        region.isInvertedDarkBubble = true;
      }
      region.needsStrongOutline = true;
      fallbackCount++;
    }

    if (inpaintedCount > 0 && fallbackCount == 0) {
      onStatus?.call(
        'بازسازی AI تکمیل شد ($inpaintedCount از ${artRegions.length} ناحیه).',
      );
    } else if (inpaintedCount > 0 || lastInpaintError != null) {
      final codeSuffix = lastErrorCode != null ? ' • HTTP $lastErrorCode' : '';
      onStatus?.call(
        'بازسازی: $inpaintedCount AI / $fallbackCount محلی$codeSuffix',
      );
    }

    return (
      bytes: Uint8List.fromList(img.encodePng(decoded)),
      stats: MangaInpaintStats(
        totalArtRegions: artRegions.length,
        aiSucceeded: inpaintedCount,
        localFallback: fallbackCount,
        lastErrorCode: lastErrorCode,
        lastErrorMessage: lastInpaintError,
        skippedNoKey: false,
        aiEnabled: true,
        modelUsed: modelUsed,
      ),
    );
  }

  Dio _buildDio(BaseOptions options) {
    final dio = _dioFactory?.call() ?? Dio(options);
    if (_dioFactory != null) {
      dio.options.connectTimeout = options.connectTimeout;
      dio.options.sendTimeout = options.sendTimeout;
      dio.options.receiveTimeout = options.receiveTimeout;
      dio.options.validateStatus = options.validateStatus;
      dio.options.responseType = options.responseType;
      dio.options.headers.addAll(options.headers);
    }
    return dio;
  }

  Future<({Uint8List bytes, String model})?> _inpaintWithGemini({
    required String apiKey,
    required Uint8List patchPng,
    String? preferredModel,
    bool allowChainFallback = true,
    CancelToken? cancelToken,
    void Function(String status)? onStatus,
  }) async {
    final b64 = base64Encode(patchPng);
    final dio = _buildDio(
      BaseOptions(
        connectTimeout: const Duration(seconds: 12),
        sendTimeout: const Duration(seconds: 20),
        receiveTimeout: const Duration(seconds: 35),
        validateStatus: (status) => status != null && status < 600,
        headers: const {'Content-Type': 'application/json'},
      ),
    );
    try {
      final modelsToTry = <String>[
        if (preferredModel != null && preferredModel.isNotEmpty) preferredModel,
        if (allowChainFallback || preferredModel == null || preferredModel.isEmpty)
          for (final m in geminiImageModels)
            if (m != preferredModel) m,
      ];

      int? bestErrCode;
      String? bestErrMsg;

      void recordError(int? code, String msg) {
        if (bestErrCode == null || bestErrCode == 404) {
          bestErrCode = code;
          bestErrMsg = msg;
        }
      }

      for (final model in modelsToTry) {
        if (cancelToken?.isCancelled == true) return null;
        onStatus?.call('Gemini Image Inpaint ($model)...');
        final url = buildGeminiInpaintUrl(model, apiKey);
        final response = await dio
            .post<dynamic>(
              url,
              cancelToken: cancelToken,
              data: {
                'contents': [
                  {
                    'parts': [
                      {'text': _inpaintPrompt},
                      {
                        'inlineData': {
                          'mimeType': 'image/png',
                          'data': b64,
                        },
                      },
                    ],
                  },
                ],
                'generationConfig': {
                  'responseModalities': ['IMAGE', 'TEXT'],
                  'temperature': 0.2,
                },
              },
            )
            .timeout(const Duration(seconds: 38));

        final code = response.statusCode ?? 0;
        if (code < 200 || code >= 300) {
          final errMsg = SimpleAiClient.extractHttpError(code, response.data);
          recordError(code, errMsg);
          if (code == 400 || code == 401) break;
          continue;
        }

        final data = response.data;
        if (data is Map) {
          final candidates = data['candidates'];
          if (candidates is List && candidates.isNotEmpty) {
            final first = candidates[0];
            final parts = first?['content']?['parts'];
            if (parts is List) {
              for (final part in parts) {
                if (part is Map) {
                  final inline = part['inlineData'] ?? part['inline_data'];
                  if (inline is Map && inline['data'] != null) {
                    return (
                      bytes: base64Decode(inline['data'].toString()),
                      model: model,
                    );
                  }
                }
              }
            }
            final finishReason = first?['finishReason']?.toString();
            recordError(
              code,
              'پاسخ Gemini ($model) فاقد تصویر بود'
              '${finishReason != null ? ' ($finishReason)' : ''}.',
            );
          } else {
            final blockReason = data['promptFeedback']?['blockReason']?.toString();
            recordError(
              code,
              'پاسخ Gemini ($model) بدون candidate بود'
              '${blockReason != null ? ' ($blockReason)' : ''}.',
            );
          }
        }
      }

      if (bestErrMsg != null) {
        throw AiHttpException(bestErrCode, bestErrMsg!);
      }
    } finally {
      if (_dioFactory == null) dio.close();
    }
    return null;
  }

  Future<Uint8List?> _inpaintWithClipDrop({
    required String apiKey,
    required Uint8List patchPng,
    required Uint8List maskPng,
    required String endpoint,
    CancelToken? cancelToken,
  }) async {
    final url =
        endpoint.isNotEmpty ? endpoint : 'https://clipdrop-api.co/cleanup/v1';
    final dio = _buildDio(
      BaseOptions(
        connectTimeout: const Duration(seconds: 12),
        sendTimeout: const Duration(seconds: 20),
        receiveTimeout: const Duration(seconds: 30),
        responseType: ResponseType.bytes,
        validateStatus: (status) => status != null && status < 600,
        headers: {'x-api-key': apiKey},
      ),
    );
    try {
      final form = FormData.fromMap({
        'image_file': MultipartFile.fromBytes(patchPng, filename: 'patch.png'),
        'mask_file': MultipartFile.fromBytes(maskPng, filename: 'mask.png'),
        'mode': 'quality',
      });
      final res = await dio
          .post<List<int>>(url, data: form, cancelToken: cancelToken)
          .timeout(const Duration(seconds: 32));
      final code = res.statusCode ?? 0;
      if (code < 200 || code >= 300) {
        throw AiHttpException(
          code,
          SimpleAiClient.extractHttpError(code, res.data),
        );
      }
      if (res.data != null && res.data!.isNotEmpty) {
        return Uint8List.fromList(res.data!);
      }
    } finally {
      if (_dioFactory == null) dio.close();
    }
    return null;
  }

  Future<Uint8List?> _inpaintWithStability({
    required String apiKey,
    required Uint8List patchPng,
    required Uint8List maskPng,
    required String endpoint,
    CancelToken? cancelToken,
  }) async {
    final url = endpoint.isNotEmpty
        ? endpoint
        : 'https://api.stability.ai/v2beta/stable-image/edit/inpaint';
    final dio = _buildDio(
      BaseOptions(
        connectTimeout: const Duration(seconds: 12),
        sendTimeout: const Duration(seconds: 20),
        receiveTimeout: const Duration(seconds: 35),
        responseType: ResponseType.bytes,
        validateStatus: (status) => status != null && status < 600,
        headers: {
          'Authorization': 'Bearer $apiKey',
          'Accept': 'image/*',
        },
      ),
    );
    try {
      final form = FormData.fromMap({
        'image': MultipartFile.fromBytes(patchPng, filename: 'patch.png'),
        'mask': MultipartFile.fromBytes(maskPng, filename: 'mask.png'),
        'prompt': _inpaintPrompt,
        'output_format': 'png',
      });
      final res = await dio
          .post<List<int>>(url, data: form, cancelToken: cancelToken)
          .timeout(const Duration(seconds: 38));
      final code = res.statusCode ?? 0;
      if (code < 200 || code >= 300) {
        throw AiHttpException(
          code,
          SimpleAiClient.extractHttpError(code, res.data),
        );
      }
      if (res.data != null && res.data!.isNotEmpty) {
        return Uint8List.fromList(res.data!);
      }
    } finally {
      if (_dioFactory == null) dio.close();
    }
    return null;
  }

  Future<Uint8List?> _inpaintWithCustomMultipart({
    required String apiKey,
    required String endpoint,
    required Uint8List patchPng,
    required Uint8List maskPng,
    String modelId = '',
    CancelToken? cancelToken,
  }) async {
    final dio = _buildDio(
      BaseOptions(
        connectTimeout: const Duration(seconds: 12),
        sendTimeout: const Duration(seconds: 20),
        receiveTimeout: const Duration(seconds: 35),
        responseType: ResponseType.bytes,
        validateStatus: (status) => status != null && status < 600,
        headers: {
          'Authorization': 'Bearer $apiKey',
          'x-api-key': apiKey,
        },
      ),
    );
    try {
      final form = FormData.fromMap({
        'image_file': MultipartFile.fromBytes(patchPng, filename: 'patch.png'),
        'mask_file': MultipartFile.fromBytes(maskPng, filename: 'mask.png'),
        'prompt': _inpaintPrompt,
        if (modelId.isNotEmpty) 'model': modelId,
      });
      final res = await dio
          .post<List<int>>(endpoint, data: form, cancelToken: cancelToken)
          .timeout(const Duration(seconds: 38));
      final code = res.statusCode ?? 0;
      if (code < 200 || code >= 300) {
        throw AiHttpException(
          code,
          SimpleAiClient.extractHttpError(code, res.data),
        );
      }
      if (res.data != null && res.data!.isNotEmpty) {
        return Uint8List.fromList(res.data!);
      }
    } finally {
      if (_dioFactory == null) dio.close();
    }
    return null;
  }

  _CropSpec _computePaddedCrop({
    required MangaTextRegion region,
    required int imgW,
    required int imgH,
    required double padRatio,
  }) {
    final rx0 = (region.xmin / 1000.0 * imgW).clamp(0.0, imgW - 1.0);
    final ry0 = (region.ymin / 1000.0 * imgH).clamp(0.0, imgH - 1.0);
    final rx1 = (region.xmax / 1000.0 * imgW).clamp(rx0 + 1.0, imgW.toDouble());
    final ry1 = (region.ymax / 1000.0 * imgH).clamp(ry0 + 1.0, imgH.toDouble());

    final rw = rx1 - rx0;
    final rh = ry1 - ry0;
    final padX = math.max(18.0, rw * padRatio);
    final padY = math.max(18.0, rh * padRatio);

    final cx0 = (rx0 - padX).floor().clamp(0, imgW - 1);
    final cy0 = (ry0 - padY).floor().clamp(0, imgH - 1);
    final cx1 = (rx1 + padX).ceil().clamp(cx0 + 1, imgW);
    final cy1 = (ry1 + padY).ceil().clamp(cy0 + 1, imgH);

    return _CropSpec(
      x: cx0,
      y: cy0,
      w: cx1 - cx0,
      h: cy1 - cy0,
      maskLeft: (rx0 - cx0).floor().clamp(0, cx1 - cx0 - 1),
      maskTop: (ry0 - cy0).floor().clamp(0, cy1 - cy0 - 1),
      maskRight: (rx1 - cx0).ceil().clamp(1, cx1 - cx0),
      maskBottom: (ry1 - cy0).ceil().clamp(1, cy1 - cy0),
    );
  }

  Uint8List _buildBinaryMaskPng(_CropSpec crop) {
    final mask = img.Image(width: crop.w, height: crop.h);
    img.fill(mask, color: img.ColorRgb8(0, 0, 0));
    img.fillRect(
      mask,
      x1: crop.maskLeft,
      y1: crop.maskTop,
      x2: crop.maskRight,
      y2: crop.maskBottom,
      color: img.ColorRgb8(255, 255, 255),
    );
    return Uint8List.fromList(img.encodePng(mask));
  }

  void _compositeWithFeatheredMask(
    img.Image base,
    img.Image patch,
    _CropSpec crop,
  ) {
    final maxAllowed = math.max(1, math.min(crop.w, crop.h) ~/ 2);
    final feather = math.min(
      maxAllowed,
      (math.min(crop.w, crop.h) * 0.14).round().clamp(10, 14),
    );
    for (int py = 0; py < crop.h; py++) {
      final dy = math.min(py, crop.h - 1 - py);
      final ay = dy < feather ? dy / feather : 1.0;
      for (int px = 0; px < crop.w; px++) {
        final dx = math.min(px, crop.w - 1 - px);
        final ax = dx < feather ? dx / feather : 1.0;
        final alpha = (ax * ay).clamp(0.0, 1.0);
        if (alpha <= 0.01) continue;

        final bp = base.getPixel(crop.x + px, crop.y + py);
        final pp = patch.getPixel(px, py);
        final r = (bp.r * (1.0 - alpha) + pp.r * alpha).round().clamp(0, 255);
        final g = (bp.g * (1.0 - alpha) + pp.g * alpha).round().clamp(0, 255);
        final b = (bp.b * (1.0 - alpha) + pp.b * alpha).round().clamp(0, 255);
        base.setPixelRgba(crop.x + px, crop.y + py, r, g, b, 255);
      }
    }
  }

  static double _hexLuminance(String hex) {
    final cleaned = hex.replaceAll('#', '').trim();
    if (cleaned.length == 6 || cleaned.length == 8) {
      final offset = cleaned.length == 8 ? 2 : 0;
      final r = int.tryParse(cleaned.substring(offset, offset + 2), radix: 16);
      final g = int.tryParse(cleaned.substring(offset + 2, offset + 4), radix: 16);
      final b = int.tryParse(cleaned.substring(offset + 4, offset + 6), radix: 16);
      if (r != null && g != null && b != null) {
        return 0.299 * r + 0.587 * g + 0.114 * b;
      }
    }
    return 0.0;
  }

  /// Paints a tight, localized soft-feathered rounded backdrop patch over an
  /// `sfx`, `floating`, or `title` region when Cloud AI Inpainting is off or
  /// unavailable, sampling the local median background color from the outer 3px
  /// perimeter of `box_2d` and feathering alpha over 5px (`4–6px`) at edges.
  /// Returns `true` when the sampled backdrop is dark and text fill needs light inversion.
  static bool _paintFeatheredBackdropForRegion(
    img.Image image,
    MangaTextRegion region,
  ) {
    final w = image.width;
    final h = image.height;
    final bx0 = (region.xmin.clamp(0.0, 1000.0) / 1000.0 * w)
        .floor()
        .clamp(0, w - 1);
    final by0 = (region.ymin.clamp(0.0, 1000.0) / 1000.0 * h)
        .floor()
        .clamp(0, h - 1);
    final bx1 = (region.xmax.clamp(0.0, 1000.0) / 1000.0 * w)
        .ceil()
        .clamp(bx0 + 1, w);
    final by1 = (region.ymax.clamp(0.0, 1000.0) / 1000.0 * h)
        .ceil()
        .clamp(by0 + 1, h);
    final bw = bx1 - bx0;
    final bh = by1 - by0;
    if (bw < 4 || bh < 4) return false;

    // 1. Sample local median background color across the outer 3px perimeter of box_2d
    final ringR = <int>[];
    final ringG = <int>[];
    final ringB = <int>[];
    final ox0 = math.max(0, bx0 - 3);
    final oy0 = math.max(0, by0 - 3);
    final ox1 = math.min(w, bx1 + 3);
    final oy1 = math.min(h, by1 + 3);

    for (int sy = oy0; sy < oy1; sy++) {
      final bool insideY = sy >= by0 && sy < by1;
      for (int sx = ox0; sx < ox1; sx++) {
        if (insideY && sx >= bx0 && sx < bx1) continue;
        final px = image.getPixel(sx, sy);
        ringR.add(px.r.round());
        ringG.add(px.g.round());
        ringB.add(px.b.round());
      }
    }

    if (ringR.isEmpty) {
      for (int sx = bx0; sx < bx1; sx++) {
        final topPx = image.getPixel(sx, by0);
        ringR.add(topPx.r.round());
        ringG.add(topPx.g.round());
        ringB.add(topPx.b.round());
      }
    }

    ringR.sort();
    ringG.sort();
    ringB.sort();
    final mid = ringR.length ~/ 2;
    final bgR = ringR[mid];
    final bgG = ringG[mid];
    final bgB = ringB[mid];
    final double bgLuma = 0.299 * bgR + 0.587 * bgG + 0.114 * bgB;

    // 2. Paint smoothly feathered rounded pill/patch centered on box_2d (`alpha` fading over 5px)
    const double featherPx = 5.0;
    const double corePad = 3.0;
    final double cx = (bx0 + bx1) / 2.0;
    final double cy = (by0 + by1) / 2.0;
    final double hx = bw / 2.0 + corePad;
    final double hy = bh / 2.0 + corePad;
    final double cornerR = math.min(9.0, math.min(hx, hy) * 0.45);
    final double innerHx = math.max(0.0, hx - cornerR);
    final double innerHy = math.max(0.0, hy - cornerR);

    final int px0 = math.max(0, (cx - hx - featherPx).floor());
    final int py0 = math.max(0, (cy - hy - featherPx).floor());
    final int px1 = math.min(w, (cx + hx + featherPx).ceil());
    final int py1 = math.min(h, (cy + hy + featherPx).ceil());

    for (int py = py0; py < py1; py++) {
      final double qy = (py + 0.5 - cy).abs() - innerHy;
      for (int px = px0; px < px1; px++) {
        final double qx = (px + 0.5 - cx).abs() - innerHx;
        final double ox = math.max(qx, 0.0);
        final double oy = math.max(qy, 0.0);
        final double dist = math.sqrt(ox * ox + oy * oy) +
            math.min(math.max(qx, qy), 0.0) -
            cornerR;
        if (dist >= featherPx) continue;

        final double alpha;
        if (dist <= 0.0) {
          alpha = 1.0;
        } else {
          final t = (dist / featherPx).clamp(0.0, 1.0);
          alpha = 1.0 - t * t * (3.0 - 2.0 * t);
        }
        if (alpha >= 0.999) {
          image.setPixelRgba(px, py, bgR, bgG, bgB, 255);
        } else if (alpha > 0.005) {
          final bp = image.getPixel(px, py);
          final r =
              (bp.r * (1.0 - alpha) + bgR * alpha).round().clamp(0, 255);
          final g =
              (bp.g * (1.0 - alpha) + bgG * alpha).round().clamp(0, 255);
          final b =
              (bp.b * (1.0 - alpha) + bgB * alpha).round().clamp(0, 255);
          image.setPixelRgba(px, py, r, g, b, 255);
        }
      }
    }

    return bgLuma < 85.0 && _hexLuminance(region.textColorHex) < 110.0;
  }

  /// Directly callable in unit tests & background isolates for cleaning
  /// enclosed `bubble` and `narrationBox` regions.
  static ({Uint8List bytes, Set<String> darkRegionIds})
      cleanEnclosedBubblesForTest(
    Uint8List bytes,
    List<MangaTextRegion> regions,
  ) {
    return cleanEnclosedBubblesIsolate(
      _CleanTask(bytes: bytes, regions: regions),
    );
  }

  /// Directly callable in unit tests for local feathered backdrop cleaning of
  /// `sfx`, `floating`, and `title` regions alongside enclosed bubbles.
  static ({Uint8List bytes, Set<String> darkRegionIds})
      cleanLocalArtBackdropsForTest(
    Uint8List bytes,
    List<MangaTextRegion> regions,
  ) {
    return cleanEnclosedBubblesIsolate(
      _CleanTask(bytes: bytes, regions: regions, applyLocalArtBackdrops: true),
    );
  }

  static double _pixelLuma(img.Image image, int x, int y) {
    final px = image.getPixel(
      x.clamp(0, image.width - 1),
      y.clamp(0, image.height - 1),
    );
    return 0.299 * px.r + 0.587 * px.g + 0.114 * px.b;
  }

  /// Applies shape-exact two-pass flood-fill interior cleaning + Double-Check
  /// verification sweep inside `bubble` and `narrationBox` contours.
  /// NEVER falls back to a rectangle for `bubble` or `narrationBox`.
  static ({Uint8List bytes, Set<String> darkRegionIds})
      cleanEnclosedBubblesIsolate(_CleanTask task) {
    final decoded = img.decodeImage(task.bytes);
    if (decoded == null) {
      return (bytes: task.bytes, darkRegionIds: <String>{});
    }

    final w = decoded.width;
    final h = decoded.height;
    final darkRegionIds = <String>{};

    for (final region in task.regions) {
      if (!region.type.isEnclosed) {
        if (task.applyLocalArtBackdrops && region.type.needsArtworkInpaint) {
          if (_paintFeatheredBackdropForRegion(decoded, region)) {
            darkRegionIds.add(region.id);
          }
        }
        continue;
      }

      final bx0 = (region.xmin.clamp(0.0, 1000.0) / 1000.0 * w)
          .floor()
          .clamp(0, w - 1);
      final by0 = (region.ymin.clamp(0.0, 1000.0) / 1000.0 * h)
          .floor()
          .clamp(0, h - 1);
      final bx1 = (region.xmax.clamp(0.0, 1000.0) / 1000.0 * w)
          .ceil()
          .clamp(bx0 + 1, w);
      final by1 = (region.ymax.clamp(0.0, 1000.0) / 1000.0 * h)
          .ceil()
          .clamp(by0 + 1, h);
      final bw = bx1 - bx0;
      final bh = by1 - by0;
      // Object-safety guard: skip ultra-tiny regions (e.g., coins, glasses details, watermarks)
      if (bw < 14 ||
          bh < 14 ||
          (region.normWidth < 10.0 && region.normHeight < 10.0)) {
        continue;
      }

      // 1. Sample flat interior & perimeter background pixels inside box_2d
      // (excluding dark/contrasting ink strokes) to find true bgColor & luma.
      final flatR = <int>[];
      final flatG = <int>[];
      final flatB = <int>[];
      final allR = <int>[];
      final allG = <int>[];
      final allB = <int>[];

      final stepX = math.max(1, bw ~/ 14);
      final stepY = math.max(1, bh ~/ 14);
      for (int sy = by0; sy < by1; sy += stepY) {
        for (int sx = bx0; sx < bx1; sx += stepX) {
          final isPerimeter = sy == by0 ||
              sy + stepY >= by1 ||
              sx == bx0 ||
              sx + stepX >= bx1;
          final px = decoded.getPixel(sx, sy);
          final luma = 0.299 * px.r + 0.587 * px.g + 0.114 * px.b;
          final rightLuma = _pixelLuma(decoded, sx + 1, sy);
          final downLuma = _pixelLuma(decoded, sx, sy + 1);
          final isFlat = (luma - rightLuma).abs() <= 14.0 &&
              (luma - downLuma).abs() <= 14.0;

          if (isFlat) {
            flatR.add(px.r.round());
            flatG.add(px.g.round());
            flatB.add(px.b.round());
          }
          if (isPerimeter) {
            allR.add(px.r.round());
            allG.add(px.g.round());
            allB.add(px.b.round());
          }
        }
      }

      final int useThresholdR = flatR.length;
      // Avoid wiping tiny textured non-dialogue circular objects (glasses/coins) with no flat interior
      if (bw < 36 && bh < 36 && useThresholdR < 3) {
        continue;
      }

      int bgR = 255;
      int bgG = 255;
      int bgB = 255;
      final useR = flatR.length >= 6 ? flatR : allR;
      final useG = flatG.length >= 6 ? flatG : allG;
      final useB = flatB.length >= 6 ? flatB : allB;
      if (useR.isNotEmpty) {
        useR.sort();
        useG.sort();
        useB.sort();
        final mid = useR.length ~/ 2;
        bgR = useR[mid];
        bgG = useG[mid];
        bgB = useB[mid];
      }

      final double bgLuma = 0.299 * bgR + 0.587 * bgG + 0.114 * bgB;
      final bool isInvertedDark = bgLuma < 80.0;
      if (isInvertedDark) {
        darkRegionIds.add(region.id);
      }

      // Shape-Exact Flood-Fill + Expanded Distance Cap (+65%) + Jagged/Burst
      // Crevice Closing + Multi-Seed + Hole Fill + Full Bubble Mask Paint.
      // NEVER falls back to a rectangle.
      _floodFillAndVerifyCleanBubble(
        image: decoded,
        bx0: bx0,
        by0: by0,
        bx1: bx1,
        by1: by1,
        bgR: bgR,
        bgG: bgG,
        bgB: bgB,
        bgLuma: bgLuma,
        isShout: region.isShout,
      );
    }

    return (
      bytes: Uint8List.fromList(img.encodePng(decoded)),
      darkRegionIds: darkRegionIds,
    );
  }

  /// Binary morphological closing (`dilate(1)` then `erode(1)`) to seal tiny 1–2px
  /// anti-aliasing pinholes in ink borders without altering line thickness.
  static Uint8List _morphologicalClose1(Uint8List mask, int sw, int sh) {
    final total = sw * sh;
    final dilated = Uint8List(total);
    for (int ly = 0; ly < sh; ly++) {
      final y0 = math.max(0, ly - 1);
      final y1 = math.min(sh - 1, ly + 1);
      final row = ly * sw;
      for (int lx = 0; lx < sw; lx++) {
        final x0 = math.max(0, lx - 1);
        final x1 = math.min(sw - 1, lx + 1);
        int hit = 0;
        for (int ny = y0; ny <= y1 && hit == 0; ny++) {
          final nRow = ny * sw;
          for (int nx = x0; nx <= x1; nx++) {
            if (mask[nRow + nx] != 0) {
              hit = 1;
              break;
            }
          }
        }
        dilated[row + lx] = hit;
      }
    }

    final closed = Uint8List(total);
    for (int ly = 0; ly < sh; ly++) {
      final y0 = math.max(0, ly - 1);
      final y1 = math.min(sh - 1, ly + 1);
      final row = ly * sw;
      for (int lx = 0; lx < sw; lx++) {
        final x0 = math.max(0, lx - 1);
        final x1 = math.min(sw - 1, lx + 1);
        int allSet = 1;
        for (int ny = y0; ny <= y1 && allSet == 1; ny++) {
          final nRow = ny * sw;
          for (int nx = x0; nx <= x1; nx++) {
            if (dilated[nRow + nx] == 0) {
              allSet = 0;
              break;
            }
          }
        }
        closed[row + lx] = allSet;
      }
    }
    return closed;
  }

  /// Counts direction reversals along a 1D perimeter envelope (ignoring jumps
  /// across disconnected neighboring panels/shapes) to detect jagged/spiky edges.
  static int _countEnvelopeReversals(List<int> coords) {
    int reversals = 0;
    int prevVal = -1;
    int prevDir = 0;
    for (final v in coords) {
      if (v < 0) {
        prevVal = -1;
        prevDir = 0;
        continue;
      }
      if (prevVal >= 0) {
        final diff = v - prevVal;
        if (diff.abs() > 28) {
          prevVal = v;
          prevDir = 0;
          continue;
        }
        if (diff.abs() >= 2) {
          final dir = diff > 0 ? 1 : -1;
          if (prevDir != 0 && dir != prevDir) {
            reversals++;
          }
          prevDir = dir;
          prevVal = v;
        }
      } else {
        prevVal = v;
      }
    }
    return reversals;
  }

  /// Detects jagged, burst, spiky, or cloud bubble borders by inspecting the
  /// perimeter complexity outside/around `box_2d`.
  static bool _detectJaggedPerimeter({
    required Uint8List rawWallMask,
    required int sw,
    required int sh,
    required int localBx0,
    required int localBy0,
    required int localBx1,
    required int localBy1,
  }) {
    if (sw < 8 || sh < 8) return false;

    final leftX = List<int>.filled(sh, -1, growable: false);
    final rightX = List<int>.filled(sh, -1, growable: false);
    final topY = List<int>.filled(sw, -1, growable: false);
    final bottomY = List<int>.filled(sw, -1, growable: false);

    for (int ly = 0; ly < sh; ly++) {
      final row = ly * sw;
      for (int lx = 0; lx < sw; lx++) {
        if (rawWallMask[row + lx] != 0) {
          if (leftX[ly] < 0) leftX[ly] = lx;
          rightX[ly] = lx;
          if (topY[lx] < 0) topY[lx] = ly;
          bottomY[lx] = ly;
        }
      }
    }

    final leftRev = _countEnvelopeReversals(leftX);
    final rightRev = _countEnvelopeReversals(rightX);
    final topRev = _countEnvelopeReversals(topY);
    final bottomRev = _countEnvelopeReversals(bottomY);
    final totalRev = leftRev + rightRev + topRev + bottomRev;
    final maxSideRev = math.max(
      math.max(leftRev, rightRev),
      math.max(topRev, bottomRev),
    );
    if (maxSideRev >= 3 || totalRev >= 6) {
      return true;
    }

    // Count outer-band scanlines (strictly outside box_2d) slicing across 4+ spikes
    int multiSpikeOuterLines = 0;
    for (int ly = 0; ly < sh; ly += 2) {
      if (ly >= localBy0 && ly < localBy1) continue;
      final row = ly * sw;
      int transitions = 0;
      int prev = 0;
      for (int lx = 0; lx < sw; lx++) {
        final cur = rawWallMask[row + lx];
        if (cur != 0 && prev == 0) transitions++;
        prev = cur;
      }
      if (transitions >= 4) multiSpikeOuterLines++;
    }
    for (int lx = 0; lx < sw; lx += 2) {
      if (lx >= localBx0 && lx < localBx1) continue;
      int transitions = 0;
      int prev = 0;
      for (int ly = 0; ly < sh; ly++) {
        final cur = rawWallMask[ly * sw + lx];
        if (cur != 0 && prev == 0) transitions++;
        prev = cur;
      }
      if (transitions >= 4) multiSpikeOuterLines++;
    }
    return multiSpikeOuterLines >= 4;
  }

  /// Pass 1: Multi-seed Flood-Fill (`|luma - bgLuma| <= 85`, capped at
  /// `box_2d + 65%` clamped to image bounds) with jagged/spiky border detection,
  /// 3x3 morphological closing on the binary interior mask for jagged crevices,
  /// enclosed hole filling, and direct painting of 100% of `balloonMask` (`bgColor`)
  /// onto the image buffer.
  /// Pass 2: Double-Check Interior Verification Sweep across the exact same
  /// `balloonMask` guaranteeing zero pixels with `|luma - bgLuma| > 10` or
  /// color distance `> 25` remain inside the cleaned bubble interior.
  static void _floodFillAndVerifyCleanBubble({
    required img.Image image,
    required int bx0,
    required int by0,
    required int bx1,
    required int by1,
    required int bgR,
    required int bgG,
    required int bgB,
    required double bgLuma,
    bool isShout = false,
  }) {
    final w = image.width;
    final h = image.height;
    final bw = bx1 - bx0;
    final bh = by1 - by0;
    final padX = math.max(24, (bw * 0.65).round());
    final padY = math.max(24, (bh * 0.65).round());

    final int sx0 = (bx0 - padX).clamp(0, w - 1).toInt();
    final int sy0 = (by0 - padY).clamp(0, h - 1).toInt();
    final int sx1 = (bx1 + padX).clamp(sx0 + 1, w).toInt();
    final int sy1 = (by1 + padY).clamp(sy0 + 1, h).toInt();
    final sw = sx1 - sx0;
    final sh = sy1 - sy0;
    final total = sw * sh;
    if (total <= 0) return;

    // 1. Contrast wall mask (`|luma - bgLuma| > 85` or distinct colored art)
    final rawWallMask = Uint8List(total);
    for (int ly = 0; ly < sh; ly++) {
      final iy = sy0 + ly;
      final row = ly * sw;
      for (int lx = 0; lx < sw; lx++) {
        final px = image.getPixel(sx0 + lx, iy);
        final r = px.r.round();
        final g = px.g.round();
        final b = px.b.round();
        final luma = 0.299 * r + 0.587 * g + 0.114 * b;
        final maxChDelta = math.max(
          (r - bgR).abs(),
          math.max((g - bgG).abs(), (b - bgB).abs()),
        );
        if ((luma - bgLuma).abs() > 85.0 || maxChDelta > 90) {
          rawWallMask[row + lx] = 1;
        }
      }
    }

    final bool isJagged = isShout ||
        _detectJaggedPerimeter(
          rawWallMask: rawWallMask,
          sw: sw,
          sh: sh,
          localBx0: bx0 - sx0,
          localBy0: by0 - sy0,
          localBx1: bx1 - sx0,
          localBy1: by1 - sy0,
        );

    // For smooth bubbles, seal tiny 1-2px border pinholes before traversal.
    // For jagged/spiky/burst bubbles, keep raw 1-2px inner crevices open and apply
    // 3x3 morphological closing directly on the binary interior mask during traversal.
    // If jagged traversal leaks past 3.2 * (bw * bh) or touches the outer boundary
    // of the search window (sx0, sy0, sx1-1, sy1-1), immediately abort raw-wall
    // traversal and re-run with _morphologicalClose1(rawWallMask, sw, sh).
    final bgVisited = Uint8List(total);
    final queue = List<int>.filled(total, 0, growable: false);
    int visitedArea = 0;

    bool touchesWindowEdge(int lx, int ly) =>
        lx == 0 || lx == sw - 1 || ly == 0 || ly == sh - 1;

    bool runInteriorFloodFill(
      Uint8List wallMask, {
      required bool useJaggedClosing,
      int? abortAreaLimit,
      bool abortOnWindowEdge = false,
    }) {
      bgVisited.fillRange(0, total, 0);
      visitedArea = 0;
      bool touchedWindowEdge = false;
      int qHead = 0;
      int qTail = 0;

      bool trySeed(int ix, int iy) {
        if (ix < sx0 || ix >= sx1 || iy < sy0 || iy >= sy1) return false;
        final lx = ix - sx0;
        final ly = iy - sy0;
        final idx = ly * sw + lx;
        if (bgVisited[idx] != 0 ||
            wallMask[idx] != 0 ||
            rawWallMask[idx] != 0) {
          return false;
        }
        bgVisited[idx] = 1;
        queue[qTail++] = idx;
        visitedArea++;
        if (touchesWindowEdge(lx, ly)) touchedWindowEdge = true;
        return true;
      }

      void trySeedNear(int targetX, int targetY, int radius) {
        if (trySeed(targetX, targetY)) return;
        for (int r = 1; r <= radius; r++) {
          final int yMin = math.max(by0, targetY - r);
          final int yMax = math.min(by1 - 1, targetY + r);
          final int xMin = math.max(bx0, targetX - r);
          final int xMax = math.min(bx1 - 1, targetX + r);
          for (int py = yMin; py <= yMax; py++) {
            for (int px = xMin; px <= xMax; px++) {
              if ((px - targetX).abs() != r && (py - targetY).abs() != r) {
                continue;
              }
              if (trySeed(px, py)) return;
            }
          }
        }
      }

      // Multi-seed generation: exact center, top-center, bottom-center, left-center,
      // and right-center of box_2d inside the bubble so choke points cannot isolate text.
      final int midX = bx0 + bw ~/ 2;
      final int midY = by0 + bh ~/ 2;
      final int insetY = math.max(1, (bh * 0.12).round());
      final int insetX = math.max(1, (bw * 0.12).round());
      trySeedNear(midX, midY, 6);
      trySeedNear(midX, (by0 + insetY).clamp(by0, by1 - 1).toInt(), 6);
      trySeedNear(midX, (by1 - 1 - insetY).clamp(by0, by1 - 1).toInt(), 6);
      trySeedNear((bx0 + insetX).clamp(bx0, bx1 - 1).toInt(), midY, 6);
      trySeedNear((bx1 - 1 - insetX).clamp(bx0, bx1 - 1).toInt(), midY, 6);

      // Full 9x9 grid across box_2d for dense multi-line coverage
      for (int gy = 0; gy <= 8; gy++) {
        final int sy = (by0 + ((bh - 1) * gy / 8.0))
            .round()
            .clamp(by0, by1 - 1)
            .toInt();
        for (int gx = 0; gx <= 8; gx++) {
          final int sx = (bx0 + ((bw - 1) * gx / 8.0))
              .round()
              .clamp(bx0, bx1 - 1)
              .toInt();
          trySeed(sx, sy);
        }
      }
      if (qTail == 0) {
        // Dense text edge case: scan every pixel inside box_2d for matching background seeds
        for (int sy = by0; sy < by1 && qTail < 64; sy++) {
          for (int sx = bx0; sx < bx1 && qTail < 64; sx++) {
            trySeed(sx, sy);
          }
        }
      }
      if (visitedArea == 0) return true;
      if (abortOnWindowEdge && touchedWindowEdge) return false;

      bool drainInteriorBfs() {
        while (qHead < qTail) {
          if (abortAreaLimit != null && visitedArea > abortAreaLimit) {
            return false;
          }
          final idx = queue[qHead++];
          final lx = idx % sw;
          final ly = idx ~/ sw;
          if (abortOnWindowEdge && touchesWindowEdge(lx, ly)) {
            return false;
          }

          if (lx > 0) {
            final n = idx - 1;
            if (bgVisited[n] == 0 && wallMask[n] == 0) {
              bgVisited[n] = 1;
              queue[qTail++] = n;
              visitedArea++;
            }
          }
          if (lx + 1 < sw) {
            final n = idx + 1;
            if (bgVisited[n] == 0 && wallMask[n] == 0) {
              bgVisited[n] = 1;
              queue[qTail++] = n;
              visitedArea++;
            }
          }
          if (ly > 0) {
            final n = idx - sw;
            if (bgVisited[n] == 0 && wallMask[n] == 0) {
              bgVisited[n] = 1;
              queue[qTail++] = n;
              visitedArea++;
            }
          }
          if (ly + 1 < sh) {
            final n = idx + sw;
            if (bgVisited[n] == 0 && wallMask[n] == 0) {
              bgVisited[n] = 1;
              queue[qTail++] = n;
              visitedArea++;
            }
          }
        }
        return abortAreaLimit == null || visitedArea <= abortAreaLimit;
      }

      // Direct 4-connected BFS flood-fill stopping at dark ink borders or +65% cap
      if (!drainInteriorBfs()) return false;

      // For jagged/spiky/burst bubbles, apply 3x3 morphological closing solely on
      // the binary interior mask during connectivity traversal so narrow inner
      // crevices and tiny jagged choke points do not trap Flood-Fill.
      if (useJaggedClosing) {
        final closedInterior = _morphologicalClose1(bgVisited, sw, sh);
        qHead = 0;
        qTail = 0;
        for (int i = 0; i < total; i++) {
          if (closedInterior[i] != 0 && bgVisited[i] == 0) {
            if (abortOnWindowEdge && touchesWindowEdge(i % sw, i ~/ sw)) {
              return false;
            }
            bgVisited[i] = 1;
            queue[qTail++] = i;
            visitedArea++;
            if (abortAreaLimit != null && visitedArea > abortAreaLimit) {
              return false;
            }
          }
        }
        if (qTail > 0 && !drainInteriorBfs()) {
          return false;
        }
      }
      return true;
    }

    bool effectiveJagged = isJagged;
    if (isJagged) {
      final int maxJaggedLeakArea = (3.2 * bw * bh).round();
      final ok = runInteriorFloodFill(
        rawWallMask,
        useJaggedClosing: true,
        abortAreaLimit: maxJaggedLeakArea,
        abortOnWindowEdge: true,
      );
      if (!ok) {
        effectiveJagged = false;
        runInteriorFloodFill(
          _morphologicalClose1(rawWallMask, sw, sh),
          useJaggedClosing: false,
        );
      }
    } else {
      runInteriorFloodFill(
        _morphologicalClose1(rawWallMask, sw, sh),
        useJaggedClosing: false,
      );
    }
    if (visitedArea == 0) return;

    // Fill all enclosed holes inside the connected mask (orphan letters/dots/punctuation)
    final extVisited = Uint8List(total);
    int qHead = 0;
    int qTail = 0;

    void tryExtSeed(int lx, int ly) {
      final idx = ly * sw + lx;
      if (bgVisited[idx] != 0 || extVisited[idx] != 0) return;
      extVisited[idx] = 1;
      queue[qTail++] = idx;
    }

    for (int lx = 0; lx < sw; lx++) {
      tryExtSeed(lx, 0);
      if (sh > 1) tryExtSeed(lx, sh - 1);
    }
    for (int ly = 1; ly < sh - 1; ly++) {
      tryExtSeed(0, ly);
      if (sw > 1) tryExtSeed(sw - 1, ly);
    }

    while (qHead < qTail) {
      final idx = queue[qHead++];
      final lx = idx % sw;
      final ly = idx ~/ sw;
      // Do not cross from a dark ink wall back onto interior background gaps
      // bridged by _morphologicalClose1 (keeps edge words near borders cleanable).
      final curWall = rawWallMask[idx];

      if (lx > 0) {
        final n = idx - 1;
        if (bgVisited[n] == 0 &&
            extVisited[n] == 0 &&
            !(curWall == 1 && rawWallMask[n] == 0)) {
          extVisited[n] = 1;
          queue[qTail++] = n;
        }
      }
      if (lx + 1 < sw) {
        final n = idx + 1;
        if (bgVisited[n] == 0 &&
            extVisited[n] == 0 &&
            !(curWall == 1 && rawWallMask[n] == 0)) {
          extVisited[n] = 1;
          queue[qTail++] = n;
        }
      }
      if (ly > 0) {
        final n = idx - sw;
        if (bgVisited[n] == 0 &&
            extVisited[n] == 0 &&
            !(curWall == 1 && rawWallMask[n] == 0)) {
          extVisited[n] = 1;
          queue[qTail++] = n;
        }
      }
      if (ly + 1 < sh) {
        final n = idx + sw;
        if (bgVisited[n] == 0 &&
            extVisited[n] == 0 &&
            !(curWall == 1 && rawWallMask[n] == 0)) {
          extVisited[n] = 1;
          queue[qTail++] = n;
        }
      }
    }

    Uint8List balloonMask = Uint8List(total);
    int maskCount = 0;
    for (int i = 0; i < total; i++) {
      if (bgVisited[i] != 0 || extVisited[i] == 0) {
        balloonMask[i] = 1;
        maskCount++;
      }
    }
    if (maskCount < 24) return;

    if (effectiveJagged) {
      balloonMask = _morphologicalClose1(balloonMask, sw, sh);
      maskCount = 0;
      for (int i = 0; i < total; i++) {
        if (balloonMask[i] != 0) maskCount++;
      }
      if (maskCount < 24) return;
    }

    // Pass 1 Paint: paint the ENTIRE filled + hole-closed bubble mask (`bgColor`)
    // directly onto the image buffer before returning. Dark outer ink outlines
    // already have `balloonMask == 0` (via `extVisited == 1`), so preserving
    // crisp bubble borders never requires eroding away the 1px interior ring
    // where edge words sit.
    for (int ly = 0; ly < sh; ly++) {
      final iy = sy0 + ly;
      final row = ly * sw;
      for (int lx = 0; lx < sw; lx++) {
        if (balloonMask[row + lx] == 1) {
          image.setPixelRgba(sx0 + lx, iy, bgR, bgG, bgB, 255);
        }
      }
    }

    // Pass 2 — Double-Check Interior Verification Sweep across the entire
    // filled + hole-closed `balloonMask`: ensure zero pixels with
    // `|luma - bgLuma| > 10` or RGB distance > 25 remain anywhere inside.
    for (int ly = 0; ly < sh; ly++) {
      final iy = sy0 + ly;
      final row = ly * sw;
      for (int lx = 0; lx < sw; lx++) {
        if (balloonMask[row + lx] != 1) continue;
        final ix = sx0 + lx;
        final px = image.getPixel(ix, iy);
        final r = px.r.round();
        final g = px.g.round();
        final b = px.b.round();
        final pixelLuma = 0.299 * r + 0.587 * g + 0.114 * b;
        final dr = r - bgR;
        final dg = g - bgG;
        final db = b - bgB;
        final colorDist = math.sqrt(dr * dr + dg * dg + db * db);
        if ((pixelLuma - bgLuma).abs() > 10.0 || colorDist > 25.0) {
          image.setPixelRgba(ix, iy, bgR, bgG, bgB, 255);
        }
      }
    }
  }
}

class _CleanTask {
  final Uint8List bytes;
  final List<MangaTextRegion> regions;
  final bool applyLocalArtBackdrops;

  const _CleanTask({
    required this.bytes,
    required this.regions,
    this.applyLocalArtBackdrops = false,
  });
}

class _CropSpec {
  final int x;
  final int y;
  final int w;
  final int h;
  final int maskLeft;
  final int maskTop;
  final int maskRight;
  final int maskBottom;

  const _CropSpec({
    required this.x,
    required this.y,
    required this.w,
    required this.h,
    required this.maskLeft,
    required this.maskTop,
    required this.maskRight,
    required this.maskBottom,
  });
}
