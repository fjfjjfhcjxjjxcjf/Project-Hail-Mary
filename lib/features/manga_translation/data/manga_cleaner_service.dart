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
  static const List<String> _geminiImageModels = [
    'gemini-2.5-flash-image',
  ];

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
    SimpleProviderType? visionProvider,
    String visionApiKey = '',
    void Function(String status)? onStatus,
    CancelToken? cancelToken,
  }) async {
    if (regions.isEmpty) return originalBytes;

    // Path A: Instant local median-sampled bubble & narration box cleaning
    // with +14%/+16% outline-clamped padding, SDF feathering, and dark bubble detection
    onStatus?.call('کلین هوشمند بالن‌های گفتگو و کادرهای راوی...');
    final cleanResult = await compute(
      cleanEnclosedBubblesIsolate,
      _CleanTask(bytes: originalBytes, regions: regions),
    );
    final workingBytes = cleanResult.bytes;
    for (final region in regions) {
      if (cleanResult.darkRegionIds.contains(region.id)) {
        region.isInvertedDarkBubble = true;
      }
    }

    final artRegions = regions.where((r) => r.type.needsArtworkInpaint).toList();
    if (artRegions.isEmpty) {
      return workingBytes;
    }

    // If AI Inpainting is OFF, apply clean local soft blend + strong outline stroke
    if (!enableAiInpainting) {
      for (final r in artRegions) {
        r.needsStrongOutline = true;
      }
      return workingBytes;
    }

    // Require a dedicated inpainting API key; if missing, apply clean local
    // soft blend + strong text outline stroke without throwing HTTP 403.
    final hasDedicatedKey = inpaintApiKey.trim().isNotEmpty;
    final geminiKey = hasDedicatedKey ? inpaintApiKey.trim() : '';
    final canRunRemote = switch (inpaintEngine) {
      InpaintEngineType.geminiAuto => hasDedicatedKey,
      InpaintEngineType.clipdrop => hasDedicatedKey,
      InpaintEngineType.stability => hasDedicatedKey,
      InpaintEngineType.custom =>
        hasDedicatedKey && inpaintEndpoint.trim().isNotEmpty,
    };

    if (!canRunRemote) {
      for (final r in artRegions) {
        r.needsStrongOutline = true;
      }
      onStatus?.call(
        'کلید بازسازی تصویر تنظیم نشده؛ حاشیه پرکنتراست محلی اعمال شد.',
      );
      return workingBytes;
    }

    final decoded = img.decodeImage(workingBytes);
    if (decoded == null) return workingBytes;

    int inpaintedCount = 0;
    String? lastInpaintError;

    for (int i = 0; i < artRegions.length; i++) {
      if (cancelToken?.isCancelled == true) {
        throw Exception('عملیات لغو شد.');
      }
      final region = artRegions[i];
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
            apiKey: inpaintApiKey.trim(),
            patchPng: patchPng,
            maskPng: maskPng,
            endpoint: inpaintEndpoint.trim(),
            cancelToken: cancelToken,
          );
        } else if (inpaintEngine == InpaintEngineType.stability) {
          final maskPng = _buildBinaryMaskPng(cropSpec);
          regeneratedBytes = await _inpaintWithStability(
            apiKey: inpaintApiKey.trim(),
            patchPng: patchPng,
            maskPng: maskPng,
            endpoint: inpaintEndpoint.trim(),
            cancelToken: cancelToken,
          );
        } else if (inpaintEngine == InpaintEngineType.custom) {
          final maskPng = _buildBinaryMaskPng(cropSpec);
          regeneratedBytes = await _inpaintWithCustomMultipart(
            apiKey: inpaintApiKey.trim(),
            endpoint: inpaintEndpoint.trim(),
            patchPng: patchPng,
            maskPng: maskPng,
            cancelToken: cancelToken,
          );
        } else {
          regeneratedBytes = await _inpaintWithGemini(
            apiKey: geminiKey,
            patchPng: patchPng,
            cancelToken: cancelToken,
            onStatus: onStatus,
          );
        }
      } on DioException catch (e) {
        if (e.type == DioExceptionType.cancel) rethrow;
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
      }

      _applySubtleSoftBlend(decoded, cropSpec);
      region.needsStrongOutline = true;
    }

    if (inpaintedCount > 0) {
      onStatus?.call(
        'بازسازی AI تکمیل شد ($inpaintedCount از ${artRegions.length} ناحیه).',
      );
    } else if (lastInpaintError != null) {
      onStatus?.call(
        'بازسازی ابری انجام نشد ($lastInpaintError)؛ حالت حاشیه پرکنتراست اعمال شد.',
      );
    }

    return Uint8List.fromList(img.encodePng(decoded));
  }

  Future<Uint8List?> _inpaintWithGemini({
    required String apiKey,
    required Uint8List patchPng,
    CancelToken? cancelToken,
    void Function(String status)? onStatus,
  }) async {
    final b64 = base64Encode(patchPng);
    final dio = Dio(
      BaseOptions(
        connectTimeout: const Duration(seconds: 12),
        sendTimeout: const Duration(seconds: 20),
        receiveTimeout: const Duration(seconds: 35),
        validateStatus: (status) => status != null && status < 600,
        headers: const {'Content-Type': 'application/json'},
      ),
    );
    try {
      String? lastErr;
      for (final model in _geminiImageModels) {
        if (cancelToken?.isCancelled == true) return null;
        onStatus?.call('Gemini Image Inpaint ($model)...');
        final url =
            'https://generativelanguage.googleapis.com/v1beta/models/$model:generateContent?key=$apiKey';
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
          lastErr = SimpleAiClient.extractHttpError(code, response.data);
          continue;
        }

        final data = response.data;
        if (data is Map) {
          final candidates = data['candidates'];
          if (candidates is List && candidates.isNotEmpty) {
            final parts = candidates[0]?['content']?['parts'];
            if (parts is List) {
              for (final part in parts) {
                if (part is Map) {
                  final inline = part['inlineData'] ?? part['inline_data'];
                  if (inline is Map && inline['data'] != null) {
                    return base64Decode(inline['data'].toString());
                  }
                }
              }
            }
          }
        }
      }
      if (lastErr != null) {
        throw Exception(lastErr);
      }
    } finally {
      dio.close();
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
    final dio = Dio(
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
        throw Exception(SimpleAiClient.extractHttpError(code, res.data));
      }
      if (res.data != null && res.data!.isNotEmpty) {
        return Uint8List.fromList(res.data!);
      }
    } finally {
      dio.close();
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
    final dio = Dio(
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
        throw Exception(SimpleAiClient.extractHttpError(code, res.data));
      }
      if (res.data != null && res.data!.isNotEmpty) {
        return Uint8List.fromList(res.data!);
      }
    } finally {
      dio.close();
    }
    return null;
  }

  Future<Uint8List?> _inpaintWithCustomMultipart({
    required String apiKey,
    required String endpoint,
    required Uint8List patchPng,
    required Uint8List maskPng,
    CancelToken? cancelToken,
  }) async {
    final dio = Dio(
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
      });
      final res = await dio
          .post<List<int>>(endpoint, data: form, cancelToken: cancelToken)
          .timeout(const Duration(seconds: 38));
      final code = res.statusCode ?? 0;
      if (code < 200 || code >= 300) {
        throw Exception(SimpleAiClient.extractHttpError(code, res.data));
      }
      if (res.data != null && res.data!.isNotEmpty) {
        return Uint8List.fromList(res.data!);
      }
    } finally {
      dio.close();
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

  void _applySubtleSoftBlend(img.Image base, _CropSpec crop) {
    final cx = (crop.maskLeft + crop.maskRight) / 2.0;
    final cy = (crop.maskTop + crop.maskBottom) / 2.0;
    final rx = math.max(1.0, (crop.maskRight - crop.maskLeft) / 2.0);
    final ry = math.max(1.0, (crop.maskBottom - crop.maskTop) / 2.0);

    // Sample average local luminance so dark artwork gets a dark haze and light art gets a white haze
    double lumaSum = 0.0;
    int lumaCount = 0;
    for (int py = crop.maskTop; py < crop.maskBottom; py += 4) {
      for (int px = crop.maskLeft; px < crop.maskRight; px += 4) {
        final p = base.getPixel(crop.x + px, crop.y + py);
        lumaSum += 0.299 * p.r + 0.587 * p.g + 0.114 * p.b;
        lumaCount++;
      }
    }
    final isDarkArt = lumaCount > 0 && (lumaSum / lumaCount) < 110.0;
    final hazeVal = isDarkArt ? 14 : 255;

    for (int py = crop.maskTop; py < crop.maskBottom; py++) {
      for (int px = crop.maskLeft; px < crop.maskRight; px++) {
        final nx = (px - cx) / rx;
        final ny = (py - cy) / ry;
        final dist = math.sqrt(nx * nx + ny * ny);
        if (dist >= 1.0) continue;
        final alpha = (1.0 - dist) * 0.26;
        final p = base.getPixel(crop.x + px, crop.y + py);
        final r = (p.r * (1.0 - alpha) + hazeVal * alpha).round().clamp(0, 255);
        final g = (p.g * (1.0 - alpha) + hazeVal * alpha).round().clamp(0, 255);
        final b = (p.b * (1.0 - alpha) + hazeVal * alpha).round().clamp(0, 255);
        base.setPixelRgba(crop.x + px, crop.y + py, r, g, b, 255);
      }
    }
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

  static double _pixelLuma(img.Image image, int x, int y) {
    final px = image.getPixel(
      x.clamp(0, image.width - 1),
      y.clamp(0, image.height - 1),
    );
    return 0.299 * px.r + 0.587 * px.g + 0.114 * px.b;
  }

  static int _clampPaddingToOutline({
    required img.Image image,
    required int bx0,
    required int by0,
    required int bx1,
    required int by1,
    required int desiredPad,
    required int dirX,
    required int dirY,
    required double bgLuma,
    required bool isInvertedDark,
  }) {
    final w = image.width;
    final h = image.height;
    final isHorizontal = dirX != 0;
    final spanStart = isHorizontal ? by0 : bx0;
    final spanEnd = isHorizontal ? by1 : bx1;
    final spanLen = math.max(1, spanEnd - spanStart);
    final probeCoords = <int>[
      for (final frac in const [0.15, 0.27, 0.38, 0.50, 0.62, 0.73, 0.85])
        (spanStart + spanLen * frac).round().clamp(
              0,
              (isHorizontal ? h : w) - 1,
            ),
    ];

    bool isBarrier(double luma) {
      if (isInvertedDark) {
        return luma > 165.0;
      }
      return luma < 90.0 && (bgLuma - luma) >= 65.0;
    }

    // Check ONLY the exact core box boundary (`d = 0`) so text strokes/diacritics
    // straddling the edge start as `false`, whereas clean interior padding starts `true`
    // and reliably detects the outer speech-bubble ink wall ahead.
    final raySawInterior = List<bool>.filled(probeCoords.length, false);
    final edgeFixed = isHorizontal
        ? (dirX < 0 ? bx0 : bx1 - 1)
        : (dirY < 0 ? by0 : by1 - 1);
    for (int k = 0; k < probeCoords.length; k++) {
      final px = isHorizontal ? edgeFixed : probeCoords[k];
      final py = isHorizontal ? probeCoords[k] : edgeFixed;
      if (!isBarrier(_pixelLuma(image, px, py))) {
        raySawInterior[k] = true;
      }
    }

    for (int d = 1; d <= desiredPad; d++) {
      final probeCoordFixed = isHorizontal
          ? (dirX < 0 ? bx0 - d : bx1 - 1 + d)
          : (dirY < 0 ? by0 - d : by1 - 1 + d);
      if (probeCoordFixed < 0 ||
          (isHorizontal ? probeCoordFixed >= w : probeCoordFixed >= h)) {
        return math.max(0, d - 1);
      }

      int wallTransitions = 0;
      for (int k = 0; k < probeCoords.length; k++) {
        final px = isHorizontal ? probeCoordFixed : probeCoords[k];
        final py = isHorizontal ? probeCoords[k] : probeCoordFixed;
        final hit = isBarrier(_pixelLuma(image, px, py));
        if (!raySawInterior[k]) {
          if (!hit) {
            raySawInterior[k] = true;
          }
        } else if (hit) {
          wallTransitions++;
        }
      }
      if (wallTransitions >= 3) {
        return math.max(0, d - 2);
      }
    }
    return desiredPad;
  }

  /// Applies shape-exact flood-fill interior cleaning inside closed `bubble`
  /// and `narrationBox` contours (+28% search window, 2px interior safety erosion,
  /// orphan character absorption, inverted dark bubble detection, and safe rounded fallback
  /// if a balloon contour is open/unbounded).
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
      if (!region.type.isEnclosed) continue;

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
      if (bw < 4 || bh < 4) continue;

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

      // 2. Try Shape-Exact Seeded Flood-Fill inside a +28% expanded search window
      // (catches orphan Persian characters/punctuation just outside tight box_2d).
      final didFloodClean = _tryFloodFillCleanBubble(
        image: decoded,
        bx0: bx0,
        by0: by0,
        bx1: bx1,
        by1: by1,
        bgR: bgR,
        bgG: bgG,
        bgB: bgB,
        bgLuma: bgLuma,
      );

      // 3. Safe fallback ONLY if contour is open/unbounded so we never leak onto artwork
      if (!didFloodClean) {
        _cleanWithPaddedRoundedFallback(
          image: decoded,
          region: region,
          bx0: bx0,
          by0: by0,
          bx1: bx1,
          by1: by1,
          bgR: bgR,
          bgG: bgG,
          bgB: bgB,
          bgLuma: bgLuma,
          isInvertedDark: isInvertedDark,
        );
      }
    }

    return (
      bytes: Uint8List.fromList(img.encodePng(decoded)),
      darkRegionIds: darkRegionIds,
    );
  }

  /// Runs a 2-pass BFS flood-fill inside `[bx0,by0,bx1,by1]` expanded by +28%:
  /// - Pass 1 (Inward BFS from bgColor seeds): finds exact balloon interior stopping at
  ///   hard ink walls (`|luma - bgLuma| > 110`). Checks perimeter leakage to detect open contours.
  /// - Pass 2 (Exterior BFS + Enclosed Hole Absorption + 2px Interior Erosion):
  ///   absorbs all interior text pixels & orphan letters trapped inside the closed balloon
  ///   while preserving a clean 2px buffer next to the black ink outline.
  static bool _tryFloodFillCleanBubble({
    required img.Image image,
    required int bx0,
    required int by0,
    required int bx1,
    required int by1,
    required int bgR,
    required int bgG,
    required int bgB,
    required double bgLuma,
  }) {
    final w = image.width;
    final h = image.height;
    final bw = bx1 - bx0;
    final bh = by1 - by0;
    final maxDimPad = (math.max(bw, bh) * 0.28).round();
    final padX = math.max(16, maxDimPad);
    final padY = math.max(16, maxDimPad);

    final sx0 = (bx0 - padX).clamp(0, w - 1);
    final sy0 = (by0 - padY).clamp(0, h - 1);
    final sx1 = (bx1 + padX).clamp(sx0 + 1, w);
    final sy1 = (by1 + padY).clamp(sy0 + 1, h);
    final sw = sx1 - sx0;
    final sh = sy1 - sy0;
    final total = sw * sh;
    if (total <= 0) return false;

    bool matchesBackground(int ix, int iy) {
      final px = image.getPixel(ix, iy);
      final r = px.r.round();
      final g = px.g.round();
      final b = px.b.round();
      final luma = 0.299 * r + 0.587 * g + 0.114 * b;
      if ((luma - bgLuma).abs() > 110.0) return false;
      final maxChDelta = math.max(
        (r - bgR).abs(),
        math.max((g - bgG).abs(), (b - bgB).abs()),
      );
      return maxChDelta <= 95;
    }

    final bgVisited = Uint8List(total);
    final queue = List<int>.filled(total, 0, growable: false);
    int qHead = 0;
    int qTail = 0;

    void trySeed(int ix, int iy) {
      if (ix < sx0 || ix >= sx1 || iy < sy0 || iy >= sy1) return;
      final idx = (iy - sy0) * sw + (ix - sx0);
      if (bgVisited[idx] != 0) return;
      if (!matchesBackground(ix, iy)) return;
      bgVisited[idx] = 1;
      queue[qTail++] = idx;
    }

    // Seed on a 7x7 grid + perimeter ring inside box_2d so split halves are connected
    for (int gy = 0; gy <= 6; gy++) {
      final sy = (by0 + ((bh - 1) * gy / 6.0)).round().clamp(by0, by1 - 1);
      for (int gx = 0; gx <= 6; gx++) {
        final sx = (bx0 + ((bw - 1) * gx / 6.0)).round().clamp(bx0, bx1 - 1);
        trySeed(sx, sy);
      }
    }
    if (qTail == 0) return false;

    while (qHead < qTail) {
      final idx = queue[qHead++];
      final lx = idx % sw;
      final ly = idx ~/ sw;
      final ix = sx0 + lx;
      final iy = sy0 + ly;

      if (lx > 0) {
        final n = idx - 1;
        if (bgVisited[n] == 0 && matchesBackground(ix - 1, iy)) {
          bgVisited[n] = 1;
          queue[qTail++] = n;
        }
      }
      if (lx + 1 < sw) {
        final n = idx + 1;
        if (bgVisited[n] == 0 && matchesBackground(ix + 1, iy)) {
          bgVisited[n] = 1;
          queue[qTail++] = n;
        }
      }
      if (ly > 0) {
        final n = idx - sw;
        if (bgVisited[n] == 0 && matchesBackground(ix, iy - 1)) {
          bgVisited[n] = 1;
          queue[qTail++] = n;
        }
      }
      if (ly + 1 < sh) {
        final n = idx + sw;
        if (bgVisited[n] == 0 && matchesBackground(ix, iy + 1)) {
          bgVisited[n] = 1;
          queue[qTail++] = n;
        }
      }
    }

    // Check per-side & overall perimeter leakage so only genuinely open/unbounded
    // contours (escaping on >= 3 sides cleanly) fall back to rounded mask, while
    // closed balloons whose +28% window clips 1-2 interior edges still flood cleanly.
    int topTouched = 0;
    int bottomTouched = 0;
    for (int lx = 0; lx < sw; lx++) {
      if (bgVisited[lx] != 0) topTouched++;
      if (bgVisited[(sh - 1) * sw + lx] != 0) bottomTouched++;
    }
    int leftTouched = 0;
    int rightTouched = 0;
    for (int ly = 0; ly < sh; ly++) {
      if (bgVisited[ly * sw] != 0) leftTouched++;
      if (bgVisited[ly * sw + (sw - 1)] != 0) rightTouched++;
    }
    int openSides = 0;
    if (sw > 0 && topTouched / sw > 0.60) openSides++;
    if (sw > 0 && bottomTouched / sw > 0.60) openSides++;
    if (sh > 0 && leftTouched / sh > 0.60) openSides++;
    if (sh > 0 && rightTouched / sh > 0.60) openSides++;
    final perimeterCells = 2 * sw + 2 * sh;
    final perimeterTouched =
        topTouched + bottomTouched + leftTouched + rightTouched;
    final touchRatio =
        perimeterCells > 0 ? (perimeterTouched / perimeterCells) : 1.0;
    if (openSides >= 3 || touchRatio >= 0.72) {
      // Unbounded / open region: abort flood-fill and fall back safely to rounded mask
      return false;
    }

    // Pass 2: Mark exterior non-bubble space from the search window perimeter so any
    // non-bg pixels trapped inside the bgVisited moat (letters, dots, orphan text)
    // are absorbed cleanly while outer balloon outlines remain untouched.
    final extVisited = Uint8List(total);
    qHead = 0;
    qTail = 0;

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

      if (lx > 0) {
        final n = idx - 1;
        if (bgVisited[n] == 0 && extVisited[n] == 0) {
          extVisited[n] = 1;
          queue[qTail++] = n;
        }
      }
      if (lx + 1 < sw) {
        final n = idx + 1;
        if (bgVisited[n] == 0 && extVisited[n] == 0) {
          extVisited[n] = 1;
          queue[qTail++] = n;
        }
      }
      if (ly > 0) {
        final n = idx - sw;
        if (bgVisited[n] == 0 && extVisited[n] == 0) {
          extVisited[n] = 1;
          queue[qTail++] = n;
        }
      }
      if (ly + 1 < sh) {
        final n = idx + sw;
        if (bgVisited[n] == 0 && extVisited[n] == 0) {
          extVisited[n] = 1;
          queue[qTail++] = n;
        }
      }
    }

    // Combine interior background + enclosed holes (letters/orphan strokes inside bubble)
    var mask = Uint8List(total);
    int maskCount = 0;
    for (int i = 0; i < total; i++) {
      if (bgVisited[i] != 0 || extVisited[i] == 0) {
        mask[i] = 1;
        maskCount++;
      }
    }
    if (maskCount < 16) return false;

    // Also include core box_2d text strokes that might touch edge if enclosed cleanly
    // BEFORE applying exact 2-pixel interior safety erosion to preserve the ink wall.
    var prevMask = mask;
    for (int pass = 0; pass < 2; pass++) {
      final eroded = Uint8List(total);
      for (int ly = 1; ly < sh - 1; ly++) {
        final row = ly * sw;
        for (int lx = 1; lx < sw - 1; lx++) {
          final idx = row + lx;
          if (prevMask[idx] == 1 &&
              prevMask[idx - 1] == 1 &&
              prevMask[idx + 1] == 1 &&
              prevMask[idx - sw] == 1 &&
              prevMask[idx + sw] == 1) {
            eroded[idx] = 1;
          }
        }
      }
      prevMask = eroded;
    }

    // Keep core detected box_2d interior wiped when pixels are inside eroded region
    int painted = 0;
    for (int ly = 0; ly < sh; ly++) {
      final iy = sy0 + ly;
      final row = ly * sw;
      for (int lx = 0; lx < sw; lx++) {
        final idx = row + lx;
        if (prevMask[idx] == 1) {
          image.setPixelRgba(sx0 + lx, iy, bgR, bgG, bgB, 255);
          painted++;
        } else if (mask[idx] == 1) {
          // 1px soft blend on eroded interior rim for anti-aliased smoothness
          final ix = sx0 + lx;
          final orig = image.getPixel(ix, iy);
          final origLuma = 0.299 * orig.r + 0.587 * orig.g + 0.114 * orig.b;
          if ((origLuma - bgLuma).abs() <= 65.0) {
            final r = ((orig.r + bgR) * 0.5).round().clamp(0, 255);
            final g = ((orig.g + bgG) * 0.5).round().clamp(0, 255);
            final b = ((orig.b + bgB) * 0.5).round().clamp(0, 255);
            image.setPixelRgba(ix, iy, r, g, b, 255);
          }
        }
      }
    }
    return painted >= 8;
  }

  static void _cleanWithPaddedRoundedFallback({
    required img.Image image,
    required MangaTextRegion region,
    required int bx0,
    required int by0,
    required int bx1,
    required int by1,
    required int bgR,
    required int bgG,
    required int bgB,
    required double bgLuma,
    required bool isInvertedDark,
  }) {
    final w = image.width;
    final h = image.height;
    final bw = bx1 - bx0;
    final bh = by1 - by0;
    final desiredPadX = math.max(3, (bw * 0.14).round());
    final desiredPadY = math.max(3, (bh * 0.16).round());

    final padLeft = _clampPaddingToOutline(
      image: image,
      bx0: bx0,
      by0: by0,
      bx1: bx1,
      by1: by1,
      desiredPad: desiredPadX,
      dirX: -1,
      dirY: 0,
      bgLuma: bgLuma,
      isInvertedDark: isInvertedDark,
    );
    final padRight = _clampPaddingToOutline(
      image: image,
      bx0: bx0,
      by0: by0,
      bx1: bx1,
      by1: by1,
      desiredPad: desiredPadX,
      dirX: 1,
      dirY: 0,
      bgLuma: bgLuma,
      isInvertedDark: isInvertedDark,
    );
    final padTop = _clampPaddingToOutline(
      image: image,
      bx0: bx0,
      by0: by0,
      bx1: bx1,
      by1: by1,
      desiredPad: desiredPadY,
      dirX: 0,
      dirY: -1,
      bgLuma: bgLuma,
      isInvertedDark: isInvertedDark,
    );
    final padBottom = _clampPaddingToOutline(
      image: image,
      bx0: bx0,
      by0: by0,
      bx1: bx1,
      by1: by1,
      desiredPad: desiredPadY,
      dirX: 0,
      dirY: 1,
      bgLuma: bgLuma,
      isInvertedDark: isInvertedDark,
    );

    final ex0 = (bx0 - padLeft).clamp(0, w - 1);
    final ey0 = (by0 - padTop).clamp(0, h - 1);
    final ex1 = (bx1 + padRight).clamp(ex0 + 1, w);
    final ey1 = (by1 + padBottom).clamp(ey0 + 1, h);

    final pw = (ex1 - ex0).toDouble();
    final ph = (ey1 - ey0).toDouble();
    final halfW = pw / 2.0;
    final halfH = ph / 2.0;
    final cx = ex0 + halfW;
    final cy = ey0 + halfH;
    final isOval = region.type == TextRegionType.bubble;
    final cornerRad = (math.min(pw, ph) * (isOval ? 0.26 : 0.10))
        .clamp(1.0, math.min(halfW, halfH));
    final featherPx = math.max(2.5, math.min(pw, ph) * (isOval ? 0.08 : 0.05));

    for (int py = ey0; py < ey1; py++) {
      for (int px = ex0; px < ex1; px++) {
        final qx = (px + 0.5 - cx).abs() - (halfW - cornerRad);
        final qy = (py + 0.5 - cy).abs() - (halfH - cornerRad);
        final distOutside =
            math.sqrt(math.pow(math.max(qx, 0.0), 2) +
                    math.pow(math.max(qy, 0.0), 2)) +
                math.min(math.max(qx, qy), 0.0) -
                cornerRad;

        final inCoreTextBox = px >= bx0 && px < bx1 && py >= by0 && py < by1;
        if (!inCoreTextBox && distOutside > 0.0) continue;

        final double alpha = (inCoreTextBox || distOutside <= -featherPx)
            ? 1.0
            : ((-distOutside) / featherPx).clamp(0.0, 1.0);

        if (alpha >= 0.99) {
          image.setPixelRgba(px, py, bgR, bgG, bgB, 255);
        } else if (alpha > 0.01) {
          final orig = image.getPixel(px, py);
          final r =
              (orig.r * (1.0 - alpha) + bgR * alpha).round().clamp(0, 255);
          final g =
              (orig.g * (1.0 - alpha) + bgG * alpha).round().clamp(0, 255);
          final b =
              (orig.b * (1.0 - alpha) + bgB * alpha).round().clamp(0, 255);
          image.setPixelRgba(px, py, r, g, b, 255);
        }
      }
    }
  }
}

class _CleanTask {
  final Uint8List bytes;
  final List<MangaTextRegion> regions;

  const _CleanTask({required this.bytes, required this.regions});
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
