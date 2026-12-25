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
    'gemini-2.0-flash-exp-image-generation',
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
    onStatus?.call('کلین هوشمند بالن‌های گفتگو و کادرهای راوی...');
    final workingBytes = await compute(
      _cleanEnclosedBubblesIsolate,
      _CleanTask(bytes: originalBytes, regions: regions),
    );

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

    // Resolve dedicated key — if unavailable, skip remote call cleanly with strong outline
    final geminiKey = _resolveGeminiKey(
      inpaintApiKey,
      visionProvider,
      visionApiKey,
    );
    final hasDedicatedKey = inpaintApiKey.trim().isNotEmpty;
    final canRunRemote = switch (inpaintEngine) {
      InpaintEngineType.geminiAuto => geminiKey.isNotEmpty,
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

  String _resolveGeminiKey(
    String explicitKey,
    SimpleProviderType? visionProvider,
    String visionKey,
  ) {
    if (explicitKey.trim().isNotEmpty) return explicitKey.trim();
    if (visionProvider == SimpleProviderType.gemini &&
        visionKey.trim().isNotEmpty) {
      return visionKey.trim();
    }
    return '';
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
    final feather = math.max(6, (math.min(crop.w, crop.h) * 0.12).round());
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

    for (int py = crop.maskTop; py < crop.maskBottom; py++) {
      for (int px = crop.maskLeft; px < crop.maskRight; px++) {
        final nx = (px - cx) / rx;
        final ny = (py - cy) / ry;
        final dist = math.sqrt(nx * nx + ny * ny);
        if (dist >= 1.0) continue;
        final alpha = (1.0 - dist) * 0.22;
        final p = base.getPixel(crop.x + px, crop.y + py);
        final r = (p.r * (1.0 - alpha) + 255 * alpha).round().clamp(0, 255);
        final g = (p.g * (1.0 - alpha) + 255 * alpha).round().clamp(0, 255);
        final b = (p.b * (1.0 - alpha) + 255 * alpha).round().clamp(0, 255);
        base.setPixelRgba(crop.x + px, crop.y + py, r, g, b, 255);
      }
    }
  }

  static Uint8List _cleanEnclosedBubblesIsolate(_CleanTask task) {
    final decoded = img.decodeImage(task.bytes);
    if (decoded == null) return task.bytes;

    final w = decoded.width;
    final h = decoded.height;

    for (final region in task.regions) {
      if (!region.type.isEnclosed) continue;

      final x0 = (region.xmin.clamp(0.0, 1000.0) / 1000.0 * w).floor();
      final y0 = (region.ymin.clamp(0.0, 1000.0) / 1000.0 * h).floor();
      final x1 = (region.xmax.clamp(0.0, 1000.0) / 1000.0 * w).ceil();
      final y1 = (region.ymax.clamp(0.0, 1000.0) / 1000.0 * h).ceil();
      final bw = x1 - x0;
      final bh = y1 - y0;
      if (bw < 6 || bh < 6) continue;

      final insetX = math.max(1, (bw * 0.04).round());
      final insetY = math.max(1, (bh * 0.04).round());
      final ix0 = (x0 + insetX).clamp(0, w - 1);
      final iy0 = (y0 + insetY).clamp(0, h - 1);
      final ix1 = (x1 - insetX).clamp(ix0 + 1, w);
      final iy1 = (y1 - insetY).clamp(iy0 + 1, h);

      final rs = <int>[];
      final gs = <int>[];
      final bs = <int>[];
      final stepX = math.max(1, (ix1 - ix0) ~/ 18);
      final stepY = math.max(1, (iy1 - iy0) ~/ 18);

      void addSample(int sx, int sy) {
        final px = decoded.getPixel(sx.clamp(0, w - 1), sy.clamp(0, h - 1));
        rs.add(px.r.round());
        gs.add(px.g.round());
        bs.add(px.b.round());
      }

      for (int sx = ix0; sx < ix1; sx += stepX) {
        addSample(sx, iy0);
        addSample(sx, iy1 - 1);
      }
      for (int sy = iy0; sy < iy1; sy += stepY) {
        addSample(ix0, sy);
        addSample(ix1 - 1, sy);
      }

      int bgR = 255;
      int bgG = 255;
      int bgB = 255;
      if (rs.isNotEmpty) {
        rs.sort();
        gs.sort();
        bs.sort();
        final mid = rs.length ~/ 2;
        bgR = rs[mid];
        bgG = gs[mid];
        bgB = bs[mid];
      }

      final isOval = region.type == TextRegionType.bubble;
      final cx = (ix0 + ix1) / 2.0;
      final cy = (iy0 + iy1) / 2.0;
      final rx = math.max(1.0, (ix1 - ix0) / 2.0);
      final ry = math.max(1.0, (iy1 - iy0) / 2.0);
      final featherEdge = isOval ? 0.14 : 0.08;

      for (int py = iy0; py < iy1; py++) {
        for (int px = ix0; px < ix1; px++) {
          double alpha = 1.0;
          if (isOval) {
            final nx = (px - cx) / rx;
            final ny = (py - cy) / ry;
            final dist = math.sqrt(nx * nx + ny * ny);
            if (dist > 1.0) continue;
            if (dist > 1.0 - featherEdge) {
              alpha = ((1.0 - dist) / featherEdge).clamp(0.0, 1.0);
            }
          } else {
            final dx = math.min(px - ix0, ix1 - 1 - px);
            final dy = math.min(py - iy0, iy1 - 1 - py);
            final minEdge = math.min(dx, dy).toDouble();
            final featherPx = math.max(2.0, math.min(rx, ry) * featherEdge);
            if (minEdge < featherPx) {
              alpha = (minEdge / featherPx).clamp(0.0, 1.0);
            }
          }

          if (alpha >= 0.99) {
            decoded.setPixelRgba(px, py, bgR, bgG, bgB, 255);
          } else if (alpha > 0.01) {
            final orig = decoded.getPixel(px, py);
            final r = (orig.r * (1.0 - alpha) + bgR * alpha).round().clamp(0, 255);
            final g = (orig.g * (1.0 - alpha) + bgG * alpha).round().clamp(0, 255);
            final b = (orig.b * (1.0 - alpha) + bgB * alpha).round().clamp(0, 255);
            decoded.setPixelRgba(px, py, r, g, b, 255);
          }
        }
      }
    }

    return Uint8List.fromList(img.encodePng(decoded));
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
