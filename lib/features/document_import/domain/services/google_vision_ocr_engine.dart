import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';

import '../../../../core/debug/debug_log.dart';

/// Result of a single text region detected by Google Cloud Vision.
class VisionTextRegion {
  final String text;
  final int left;
  final int top;
  final int right;
  final int bottom;
  final double confidence;

  const VisionTextRegion({
    required this.text,
    required this.left,
    required this.top,
    required this.right,
    required this.bottom,
    this.confidence = 0.0,
  });

  int get width => right - left;
  int get height => bottom - top;
}

/// Google Cloud Vision OCR engine — the same technology that powers
/// Google Lens. Detects text in 40+ languages, including handwriting.
///
/// Uses the [document_text_detection] feature which returns block/paragraph
/// bounding boxes suitable for manga balloon regions.
///
/// Requires `GOOGLE_CLOUD_VISION_API_KEY` (set in settings or via
/// --dart-define). When no API key is provided the engine returns an empty
/// list so callers can fall back to the on-device ML Kit engine.
class GoogleVisionOcrEngine {
  static const String endpoint =
      'https://vision.googleapis.com/v1/images:annotate';

  final Dio _dio;
  final String? Function() _apiKeyProvider;

  GoogleVisionOcrEngine({
    Dio? dio,
    String? apiKey,
    String? Function()? apiKeyProvider,
  }) : _dio =
           dio ??
           Dio(
             BaseOptions(
               connectTimeout: const Duration(seconds: 30),
               receiveTimeout: const Duration(seconds: 60),
             ),
           ),
       _apiKeyProvider = apiKeyProvider ?? (() => apiKey ?? '');

  /// Raw access to the Vision API — returns parsed text.
  Future<String> extractText(
    String imagePath, {
    // Broad living-language hints: Vision auto-detects the rest anyway.
    List<String> languageHints = const [
      'ja',
      'en',
      'zh',
      'ko',
      'hi',
      'ar',
      'fa',
      'th',
      'vi',
      'ru',
      'de',
      'fr',
      'es',
      'it',
      'pt',
      'tr',
      'id',
      'ms',
      'uk',
      'pl',
      'el',
      'he',
      'bn',
      'ta',
      'te',
      'kn',
      'ml',
      'mr',
      'ur',
      'ne',
      'si',
      'my',
      'km',
      'lo',
      'ka',
      'hy',
      'am',
      'ti',
      'gu',
      'pa',
      'or',
      'as',
      'sd',
    ],
  }) async {
    final regions = await detectRegions(
      imagePath,
      languageHints: languageHints,
    );
    return regions.map((r) => r.text).join('\n');
  }

  /// Detect all text regions with bounding boxes.
  /// Returns [] when no API key is configured (caller falls back to ML Kit).
  Future<List<VisionTextRegion>> detectRegions(
    String imagePath, {
    // Living-language hints; Vision auto-detects anything else (40+ langs).
    List<String> languageHints = const [
      'ja',
      'ko',
      'zh',
      'hi',
      'vi',
      'th',
      'ar',
      'fa',
      'ru',
      'uk',
      'el',
      'he',
      'bn',
      'ta',
      'te',
      'kn',
      'ml',
      'mr',
      'gu',
      'pa',
      'si',
      'my',
      'km',
      'lo',
      'ka',
      'hy',
      'am',
      'ne',
      'ur',
    ],
  }) async {
    final key = _apiKeyProvider();
    if (key == null || key.isEmpty) {
      dlog(
        'VISION-OCR',
        'No Google Cloud Vision API key — falling back to ML Kit',
      );
      return [];
    }

    final file = File(imagePath);
    if (!await file.exists()) return [];

    final bytes = await file.readAsBytes();
    final base64 = base64Encode(bytes);

    final payload = {
      'requests': [
        {
          'image': {'content': base64},
          'features': [
            {'type': 'DOCUMENT_TEXT_DETECTION'},
          ],
          'imageContext': {
            if (languageHints.isNotEmpty) 'languageHints': languageHints,
          },
        },
      ],
    };

    try {
      final response = await _dio.post<Map<String, dynamic>>(
        endpoint,
        queryParameters: {'key': key},
        data: payload,
      );

      final data = response.data;
      if (data == null) return [];

      final responses = data['responses'] as List? ?? [];
      if (responses.isEmpty) return [];

      final textAnnotations =
          (responses[0]['textAnnotations'] as List?) ?? const [];
      if (textAnnotations.isEmpty) return [];

      // textAnnotations[0] is the full page text; the rest are per-token.
      final regions = <VisionTextRegion>[];
      for (final annotation in textAnnotations.skip(1)) {
        final description = (annotation['description'] as String?)?.trim();
        if (description == null || description.isEmpty) continue;

        final boundingPoly = annotation['boundingPoly']?['vertices'] as List?;
        if (boundingPoly == null || boundingPoly.isEmpty) continue;

        var minX = 1 << 30, minY = 1 << 30, maxX = 0, maxY = 0;
        for (final vertex in boundingPoly) {
          final vx = (vertex['x'] as num?)?.toInt() ?? 0;
          final vy = (vertex['y'] as num?)?.toInt() ?? 0;
          if (vx < minX) minX = vx;
          if (vy < minY) minY = vy;
          if (vx > maxX) maxX = vx;
          if (vy > maxY) maxY = vy;
        }

        if (maxX - minX < 10 || maxY - minY < 10) continue;

        regions.add(
          VisionTextRegion(
            text: description,
            left: minX,
            top: minY,
            right: maxX,
            bottom: maxY,
            confidence: (annotation['confidence'] as num?)?.toDouble() ?? 0.0,
          ),
        );
      }
      dlog('VISION-OCR', 'found ${regions.length} regions');
      return regions;
    } on DioException catch (e) {
      dlog('VISION-OCR', 'Error: ${e.response?.statusCode} ${e.message}');
      return [];
    } catch (e) {
      dlog('VISION-OCR', 'Unexpected: $e');
      return [];
    }
  }

  void dispose() {
    _dio.close();
  }
}
