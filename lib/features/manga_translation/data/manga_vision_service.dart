import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;

import '../../../core/network/ai_http_helper.dart';
import '../../../core/network/response_parser.dart';
import '../../translation/data/sources/translation_data_source.dart'
    show polishPersianTypography;
import '../../translation/domain/entities/ai_provider.dart';
import '../domain/models/manga_models.dart';

/// Stage 2: Cloud Vision detection, Persian comic translation & typography extraction.
/// Reuses the user's configured BYOK API key & model (Gemini Native Vision or
/// OpenRouter / OpenAI / Custom OpenAI-compatible Vision).
class MangaVisionService {
  static const int _maxVisionEdgePx = 1600;
  static const Duration _connectTimeout = Duration(seconds: 12);
  static const Duration _sendTimeout = Duration(seconds: 20);
  static const Duration _receiveTimeout = Duration(seconds: 35);
  static const Duration _hardTimeout = Duration(seconds: 38);

  /// Analyzes a single manga/comic page and returns sorted, translated regions.
  Future<List<MangaTextRegion>> detectAndTranslatePage({
    required Uint8List imageBytes,
    required AiProvider provider,
    required ReadingDirection readingDirection,
    String? modelOverride,
    void Function(String status)? onStatus,
    CancelToken? cancelToken,
  }) async {
    if (provider.type == ProviderType.googleFree) {
      throw Exception(
        'موتور Google Translate Free از Vision OCR پشتیبانی نمی‌کند. لطفاً یک ارائه‌دهنده Vision مانند Gemini یا OpenRouter را در تنظیمات مانگا انتخاب کنید.',
      );
    }

    final apiKey = provider.apiKey.trim();
    if (apiKey.isEmpty) {
      throw Exception(
        'کلید API برای ${provider.name} تنظیم نشده است. لطفاً از تب Providers کلید را وارد کنید.',
      );
    }

    final effectiveModel = _resolveVisionModel(provider, modelOverride);
    final effectiveProvider = provider.copyWith(selectedModel: effectiveModel);
    final cleanBase = AiHttpHelper.normalizeBaseUrl(effectiveProvider);
    final isGeminiDirect = effectiveProvider.type == ProviderType.gemini ||
        effectiveProvider.type == ProviderType.googleAI ||
        cleanBase.contains('generativelanguage.googleapis.com');

    onStatus?.call('آماده‌سازی و فشرده‌سازی هوشمند تصویر برای Vision...');
    final resizedJpeg = await compute(_resizeForVision, imageBytes);
    final base64Image = base64Encode(resizedJpeg);

    final prompt = _buildVisionPrompt(readingDirection);
    final sw = Stopwatch()..start();

    String rawResponseText;
    if (isGeminiDirect) {
      rawResponseText = await _callGeminiNativeVision(
        apiKey: apiKey,
        model: effectiveModel,
        base64Jpeg: base64Image,
        prompt: prompt,
        onStatus: onStatus,
        cancelToken: cancelToken,
      );
    } else {
      rawResponseText = await _callOpenAiCompatVision(
        provider: effectiveProvider,
        model: effectiveModel,
        base64Jpeg: base64Image,
        prompt: prompt,
        onStatus: onStatus,
        cancelToken: cancelToken,
      );
    }

    sw.stop();
    final secs = (sw.elapsedMilliseconds / 1000.0).toStringAsFixed(1);
    final regions = parseVisionJsonResponse(rawResponseText);
    onStatus?.call(
      'تشخیص و ترجمه کامل شد (${secs}s) — ${regions.length} بالن/متن یافت شد.',
    );
    return regions;
  }

  String _resolveVisionModel(AiProvider provider, String? override) {
    if (override != null && override.trim().isNotEmpty) {
      return override.trim();
    }
    final current = provider.selectedModel.trim();
    final lower = current.toLowerCase();
    if (provider.type == ProviderType.gemini ||
        provider.type == ProviderType.googleAI) {
      if (current.isEmpty || lower.contains('gemini-3.8')) {
        return 'gemini-2.5-flash';
      }
      return current.startsWith('models/')
          ? current.substring('models/'.length)
          : current;
    }
    if (current.isNotEmpty && current != 'openrouter/free') {
      return current;
    }
    if (provider.type == ProviderType.openrouter) {
      return 'google/gemma-3-27b-it:free';
    }
    return current.isNotEmpty ? current : 'gpt-4o-mini';
  }

  Future<String> _callGeminiNativeVision({
    required String apiKey,
    required String model,
    required String base64Jpeg,
    required String prompt,
    void Function(String status)? onStatus,
    CancelToken? cancelToken,
  }) async {
    final cleanModel = model.startsWith('models/')
        ? model.substring('models/'.length)
        : model;
    final url =
        'https://generativelanguage.googleapis.com/v1beta/models/$cleanModel:generateContent?key=$apiKey';

    final isFlash = cleanModel.toLowerCase().contains('flash') ||
        cleanModel.toLowerCase().contains('2.5');
    final body = <String, dynamic>{
      'contents': [
        {
          'parts': [
            {'text': prompt},
            {
              'inlineData': {
                'mimeType': 'image/jpeg',
                'data': base64Jpeg,
              },
            },
          ],
        },
      ],
      'generationConfig': {
        'temperature': 0.2,
        'responseMimeType': 'application/json',
        if (isFlash && cleanModel.toLowerCase().contains('2.5'))
          'thinkingConfig': {'thinkingBudget': 0},
      },
    };

    onStatus?.call('POST generativelanguage.googleapis.com ($cleanModel)...');
    final dio = Dio(
      BaseOptions(
        connectTimeout: _connectTimeout,
        sendTimeout: _sendTimeout,
        receiveTimeout: _receiveTimeout,
        headers: const {'Content-Type': 'application/json'},
      ),
    );
    try {
      final response = await dio
          .post<dynamic>(url, data: body, cancelToken: cancelToken)
          .timeout(_hardTimeout);
      final map = ResponseParser.asMap(response.data);
      if (map == null) {
        throw Exception('پاسخ خالی از Gemini Vision API دریافت شد.');
      }
      return ResponseParser.extractContent(map);
    } on TimeoutException {
      throw Exception('مهلت پاسخ Gemini Vision تمام شد (38s).');
    } on DioException catch (e) {
      if (e.type == DioExceptionType.cancel) rethrow;
      throw Exception('خطای Gemini Vision: ${AiHttpHelper.formatErrorSummary(e)}');
    } finally {
      dio.close();
    }
  }

  Future<String> _callOpenAiCompatVision({
    required AiProvider provider,
    required String model,
    required String base64Jpeg,
    required String prompt,
    void Function(String status)? onStatus,
    CancelToken? cancelToken,
  }) async {
    final postUrl = AiHttpHelper.resolvePostUrl(provider);
    final headers = AiHttpHelper.buildHeaders(provider);
    final body = <String, dynamic>{
      'model': model,
      'messages': [
        {
          'role': 'user',
          'content': [
            {'type': 'text', 'text': prompt},
            {
              'type': 'image_url',
              'image_url': {
                'url': 'data:image/jpeg;base64,$base64Jpeg',
              },
            },
          ],
        },
      ],
      'temperature': 0.2,
      'stream': false,
    };

    onStatus?.call('POST ${AiHttpHelper.describePostTarget(postUrl)} ($model)...');
    final dio = AiHttpHelper.createDio(
      provider,
      connectTimeout: _connectTimeout,
      sendTimeout: _sendTimeout,
      receiveTimeout: _receiveTimeout,
    );
    try {
      final response = await dio
          .post<dynamic>(
            postUrl,
            data: body,
            cancelToken: cancelToken,
            options: Options(headers: headers),
          )
          .timeout(_hardTimeout);
      final map = ResponseParser.asMap(response.data);
      if (map == null) {
        throw Exception('پاسخ خالی از Vision API دریافت شد.');
      }
      return ResponseParser.extractContent(map);
    } on TimeoutException {
      throw Exception('مهلت پاسخ Vision API تمام شد (38s).');
    } on DioException catch (e) {
      if (e.type == DioExceptionType.cancel) rethrow;
      throw Exception('خطای Vision API: ${AiHttpHelper.formatErrorSummary(e)}');
    } finally {
      dio.close();
    }
  }

  String _buildVisionPrompt(ReadingDirection direction) {
    return '''You are a master manga/comic OCR detector, visual context analyst, and literary Persian (Farsi) translator.

Analyze the ENTIRE comic/manga page visually for character expressions, emotion, tone, and typography.
Detect ALL readable speech bubbles, narration boxes, floating dialogue over artwork, and stylized sound effects (SFX).

Reading order: ${direction.promptRule}.

Return ONLY a valid JSON object matching this exact schema (no markdown commentary):
{
  "regions": [
    {
      "order": 1,
      "box_2d": [ymin, xmin, ymax, xmax],
      "type": "bubble|narration_box|floating|sfx",
      "original_text": "...",
      "persian_translation": "...",
      "is_bold": false,
      "is_shout": false,
      "is_whisper": false,
      "angle_deg": 0,
      "text_color": "#000000",
      "stroke_color": "#FFFFFF",
      "bg_color": "#FFFFFF"
    }
  ]
}

CRITICAL RULES:
1. "box_2d" MUST be tight [ymin, xmin, ymax, xmax] normalized strictly to 0..1000 covering the text region inside each bubble/box/SFX accurately.
2. Classify text inside speech bubbles as "bubble", rectangular narrator/caption boxes as "narration_box", text drawn directly over character hair/face/body/complex art as "floating", and stylized sound effects as "sfx".
3. Translate into natural, punchy, expressive Persian comic dialogue: colloquial/emotional where characters speak casually, concise so it fits comfortably inside the bubble, proper Persian half-spaces (ZWNJ), NO literal robotic prose, and NO censorship.
4. Set "is_shout": true for screaming/jagged bubbles, "is_whisper": true for whispered/tiny faint text, "is_bold": true for emphasized dialogue, and "angle_deg" for tilted floating/SFX text (-90 to 90).
5. If there is no text on the page, return {"regions": []}.''';
  }

  /// Bulletproof JSON extractor handling ```json fences, raw JSON arrays,
  /// or {"regions": [...]} objects, validating 0..1000 coordinates.
  static List<MangaTextRegion> parseVisionJsonResponse(String raw) {
    var cleaned = raw.trim();
    if (cleaned.isEmpty) return [];

    // Strip reasoning tags if a reasoning model was chosen
    cleaned = cleaned
        .replaceAll(RegExp(r'<think>.*?</think>', dotAll: true), '')
        .replaceAll(RegExp(r'<thought>.*?</thought>', dotAll: true), '')
        .trim();

    // Strip markdown ```json ... ``` fences
    final fenceMatch =
        RegExp(r'```(?:json)?\s*([\s\S]*?)\s*```', caseSensitive: false)
            .firstMatch(cleaned);
    if (fenceMatch != null) {
      cleaned = fenceMatch.group(1)!.trim();
    }

    dynamic decoded;
    try {
      decoded = jsonDecode(cleaned);
    } catch (_) {
      // Try slicing the outermost JSON object or array
      final firstBrace = cleaned.indexOf('{');
      final lastBrace = cleaned.lastIndexOf('}');
      final firstBracket = cleaned.indexOf('[');
      final lastBracket = cleaned.lastIndexOf(']');

      if (firstBrace != -1 && lastBrace > firstBrace) {
        try {
          decoded = jsonDecode(cleaned.substring(firstBrace, lastBrace + 1));
        } catch (e) {
          debugPrint('[MangaVision] Object slice JSON parse failed: $e');
        }
      }
      if (decoded == null && firstBracket != -1 && lastBracket > firstBracket) {
        try {
          decoded =
              jsonDecode(cleaned.substring(firstBracket, lastBracket + 1));
        } catch (e) {
          debugPrint('[MangaVision] Array slice JSON parse failed: $e');
        }
      }
    }

    List<dynamic> rawList = const [];
    if (decoded is Map) {
      final candidate =
          decoded['regions'] ?? decoded['bubbles'] ?? decoded['items'] ?? decoded['data'];
      if (candidate is List) {
        rawList = candidate;
      }
    } else if (decoded is List) {
      rawList = decoded;
    }

    if (rawList.isEmpty) return [];

    final parsed = <MangaTextRegion>[];
    for (int i = 0; i < rawList.length; i++) {
      final item = rawList[i];
      if (item is! Map) continue;
      final map = Map<String, dynamic>.from(
        item.map((k, v) => MapEntry(k.toString(), v)),
      );
      final region = MangaTextRegion.fromJson(map, i + 1);
      if (region.translatedText.trim().isEmpty) continue;
      if (region.xmax - region.xmin < 3 || region.ymax - region.ymin < 3) {
        continue;
      }
      region.translatedText = polishPersianTypography(region.translatedText);
      parsed.add(region);
    }

    parsed.sort((a, b) => a.order.compareTo(b.order));
    return parsed;
  }

  /// Downscales oversized comic pages strictly for the Vision API upload while preserving aspect ratio.
  static Uint8List _resizeForVision(Uint8List originalBytes) {
    try {
      final decoded = img.decodeImage(originalBytes);
      if (decoded == null) return originalBytes;
      final maxEdge = math.max(decoded.width, decoded.height);
      if (maxEdge <= _maxVisionEdgePx) {
        return Uint8List.fromList(img.encodeJpg(decoded, quality: 88));
      }
      final scale = _maxVisionEdgePx / maxEdge;
      final newW = math.max(1, (decoded.width * scale).round());
      final newH = math.max(1, (decoded.height * scale).round());
      final resized = img.copyResize(
        decoded,
        width: newW,
        height: newH,
        interpolation: img.Interpolation.linear,
      );
      return Uint8List.fromList(img.encodeJpg(resized, quality: 86));
    } catch (e) {
      debugPrint('[MangaVision] Resize fallback to original bytes: $e');
      return originalBytes;
    }
  }
}
