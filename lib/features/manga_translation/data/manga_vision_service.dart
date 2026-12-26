import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;

import '../../../core/services/persian_typography_engine.dart';
import '../../../core/services/simple_translation_engine.dart';
import '../domain/models/manga_models.dart';

/// Stage 2: Universal BYOK Cloud Vision detection, Persian comic translation &
/// typography extraction.
/// Works with ANY provider (`SimpleProviderType`), dedicated Vision API Key,
/// and dedicated Vision Model ID — zero hardcoded Google-only locks, zero silent
/// model swaps, and zero `thinkingConfig` injection.
class MangaVisionService {
  static const int _maxVisionEdgePx = 1600;
  final _aiClient = SimpleAiClient();

  /// Analyzes a single manga/comic page and returns sorted, translated regions.
  Future<List<MangaTextRegion>> detectAndTranslatePage({
    required Uint8List imageBytes,
    required SimpleProviderType provider,
    required String baseUrl,
    required String apiKey,
    required String modelId,
    required ReadingDirection readingDirection,
    String sourceLanguage = 'Auto Detect',
    String targetLanguage = 'Persian',
    String customPrompt = '',
    void Function(String status)? onStatus,
    CancelToken? cancelToken,
  }) async {
    final cleanKey = SimpleAiClient.sanitizeApiKey(apiKey);
    final cleanModel = modelId.trim();
    final cleanUrl = SimpleAiClient.normalizeBaseUrl(provider, baseUrl);

    if (cleanModel.isEmpty) {
      throw Exception(
        'مدل Vision تنظیم نشده است. لطفاً در تنظیمات مانگا یک Vision Model ID وارد کنید یا از تب «مدل‌های رایگان» انتخاب نمایید.',
      );
    }
    if (provider != SimpleProviderType.custom && cleanKey.isEmpty) {
      throw Exception(
        'کلید Vision API برای ${provider.displayName} وارد نشده است. لطفاً در تنظیمات مانگا کلید خود را وارد کنید.',
      );
    }
    final mismatch = SimpleAiClient.validateProviderKeyMismatch(provider, cleanKey);
    if (mismatch != null) {
      throw Exception(mismatch);
    }
    if (provider == SimpleProviderType.custom && cleanUrl.isEmpty) {
      throw Exception(
        'آدرس Base URL برای ارائه‌دهنده Custom در تنظیمات مانگا وارد نشده است.',
      );
    }

    onStatus?.call('آماده‌سازی تصویر برای ارسال به ${provider.displayName}...');
    final resizedJpeg = await compute(_resizeForVision, imageBytes);
    final base64Image = base64Encode(resizedJpeg);

    final prompt = buildVisionPrompt(
      readingDirection,
      sourceLanguage: sourceLanguage,
      targetLanguage: targetLanguage,
      customPrompt: customPrompt,
    );
    final sw = Stopwatch()..start();

    onStatus?.call('ارسال تصویر به ${provider.displayName} ($cleanModel)...');
    final rawResponseText = await _aiClient.completeVision(
      provider: provider,
      baseUrl: cleanUrl,
      apiKey: cleanKey,
      model: cleanModel,
      prompt: prompt,
      base64Jpeg: base64Image,
      temperature: 0.2,
      cancelToken: cancelToken,
    );

    sw.stop();
    final secs = (sw.elapsedMilliseconds / 1000.0).toStringAsFixed(1);
    final regions = parseVisionJsonResponse(
      rawResponseText,
      targetLanguage: targetLanguage,
    );
    onStatus?.call(
      'تشخیص و ترجمه کامل شد (${secs}s) — ${regions.length} بالن/متن یافت شد.',
    );
    return regions;
  }

  static String buildVisionPrompt(
    ReadingDirection direction, {
    String sourceLanguage = 'Auto Detect',
    String targetLanguage = 'Persian',
    String customPrompt = '',
  }) {
    final cleanTarget =
        targetLanguage.trim().isEmpty ? 'Persian' : targetLanguage.trim();
    final cleanSource =
        sourceLanguage.trim().isEmpty ? 'Auto Detect' : sourceLanguage.trim();
    final isPersianTarget =
        cleanTarget.toLowerCase() == 'persian' || cleanTarget.toLowerCase() == 'fa';
    final sourceRule = cleanSource.toLowerCase() == 'auto detect'
        ? 'Detect the source language automatically from the page.'
        : 'Source text language: $cleanSource.';
    final styleRule = isPersianTarget
        ? 'Translate into natural, punchy, expressive Persian comic dialogue: colloquial/emotional where characters speak casually, concise so it fits comfortably inside the bubble, proper Persian half-spaces (ZWNJ), NO literal robotic prose, NO censorship. Always use standard Persian letters ک (U+06A9) and ی (U+06CC) — NEVER Arabic ك or ي — and keep identical character names and proper noun spellings 100% consistent across the page (e.g., always «مادوکا»).'
        : 'Translate into natural, punchy, expressive $cleanTarget comic dialogue: colloquial/emotional where characters speak casually, concise so it fits comfortably inside the bubble, NO literal robotic prose, and NO censorship.';
    final customSection = customPrompt.trim().isNotEmpty
        ? '\n\nADDITIONAL USER INSTRUCTIONS:\n${customPrompt.trim()}'
        : '';

    return '''You are a master manga/comic OCR detector, visual context analyst, and literary $cleanTarget translator.

Analyze the ENTIRE comic/manga page visually for character expressions, emotion, tone, and typography.
Detect ALL readable speech bubbles, narration boxes, floating dialogue over artwork, chapter/credits titles, and stylized sound effects (SFX), while strictly ignoring diegetic text printed on objects.

$sourceRule
Target translation language: $cleanTarget (Output all translated dialogue strictly in $cleanTarget).
Reading order: ${direction.promptRule}.

Return ONLY a valid JSON object matching this exact schema (no markdown commentary):
{
  "regions": [
    {
      "order": 1,
      "box_2d": [ymin, xmin, ymax, xmax],
      "type": "bubble|narration_box|floating|sfx|title",
      "original_text": "...",
      "translated_text": "...",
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
2. Strictly distinguish region types:
   - "bubble": ONLY dialogue/thought enclosed inside drawn speech, thought, or spiky/jagged shout balloons (never bare artwork objects).
   - "narration_box": ONLY text inside rectangular narrator/caption boxes.
   - "floating": free-floating dialogue or thoughts drawn over character hair/face/clothing/backgrounds outside balloons.
   - "sfx": stylized sound effects & onomatopoeia (e.g. SLAP, PINNGG, BAM, WHOOSH).
   - "title": chapter titles, episode headings, and author/credits blocks (e.g. FOOL NIGHT, BY KASUMI YASUDA).
3. IGNORE diegetic text printed on physical objects or backgrounds (coins, currency like "500 yen", shirts/clothing like "VANDERBILT", glasses, shop signs, tags, license plates, badges), and SKIP tiny scanlator watermarks or edge page numbers unless clearly part of the chapter title page.
4. $styleRule
5. Set "is_shout": true for screaming/jagged bubbles, "is_whisper": true for whispered/tiny faint text, "is_bold": true for emphasized dialogue, and "angle_deg" for tilted floating/SFX text (-90 to 90).
6. If there is no text to translate on the page, return {"regions": []}.$customSection''';
  }

  /// Bulletproof JSON extractor handling ```json fences, raw JSON arrays,
  /// or {"regions": [...]} objects, validating 0..1000 coordinates.
  static List<MangaTextRegion> parseVisionJsonResponse(
    String raw, {
    String targetLanguage = 'Persian',
  }) {
    var cleaned = raw.trim();
    if (cleaned.isEmpty) return <MangaTextRegion>[];

    cleaned = cleaned
        .replaceAll(RegExp(r'<think>[\s\S]*?</think>', caseSensitive: false), '')
        .replaceAll(RegExp(r'<thought>[\s\S]*?</thought>', caseSensitive: false), '')
        .trim();

    final fenceMatch =
        RegExp(r'```(?:json)?\s*([\s\S]*?)\s*```', caseSensitive: false)
            .firstMatch(cleaned);
    if (fenceMatch != null) {
      cleaned = fenceMatch.group(1)!.trim();
    }

    dynamic decoded;
    var hadJsonStructure = false;
    try {
      decoded = jsonDecode(cleaned);
      hadJsonStructure = true;
    } catch (_) {
      final firstBrace = cleaned.indexOf('{');
      final lastBrace = cleaned.lastIndexOf('}');
      final firstBracket = cleaned.indexOf('[');
      final lastBracket = cleaned.lastIndexOf(']');

      if (firstBrace != -1 && lastBrace > firstBrace) {
        try {
          decoded = jsonDecode(cleaned.substring(firstBrace, lastBrace + 1));
          hadJsonStructure = true;
        } catch (e) {
          debugPrint('[MangaVision] Object slice JSON parse failed: $e');
        }
      }
      if (decoded == null && firstBracket != -1 && lastBracket > firstBracket) {
        try {
          decoded =
              jsonDecode(cleaned.substring(firstBracket, lastBracket + 1));
          hadJsonStructure = true;
        } catch (e) {
          debugPrint('[MangaVision] Array slice JSON parse failed: $e');
        }
      }
    }

    if (!hadJsonStructure) {
      final preview =
          cleaned.length > 220 ? '${cleaned.substring(0, 220)}...' : cleaned;
      throw Exception(
        'پاسخ مدل Vision در قالب JSON معتبر نبود: $preview',
      );
    }

    List<dynamic> rawList = <dynamic>[];
    if (decoded is Map) {
      final candidate = decoded['regions'] ??
          decoded['bubbles'] ??
          decoded['items'] ??
          decoded['data'];
      if (candidate is List) {
        rawList = candidate;
      }
    } else if (decoded is List) {
      rawList = decoded;
    }

    if (rawList.isEmpty) return <MangaTextRegion>[];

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
      final isPersianTarget = targetLanguage.trim().toLowerCase() == 'persian' ||
          targetLanguage.trim().toLowerCase() == 'fa';
      if (isPersianTarget) {
        region.translatedText = polishPersianTypography(region.translatedText);
      } else {
        region.translatedText = region.translatedText.trim();
      }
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
