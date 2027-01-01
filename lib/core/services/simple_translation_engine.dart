import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:dio/dio.dart';

import '../network/response_parser.dart';
import '../data/languages.dart';
import 'persian_typography_engine.dart';

/// Supported AI API provider presets for BYOK translation, Vision, and live model discovery.
enum SimpleProviderType {
  openrouter,
  gemini,
  groq,
  cerebras,
  huggingface,
  github,
  nvidia,
  together,
  mistral,
  cohere,
  deepseek,
  custom;

  String get displayName {
    switch (this) {
      case SimpleProviderType.openrouter:
        return 'OpenRouter';
      case SimpleProviderType.gemini:
        return 'Google AI Studio (Gemini)';
      case SimpleProviderType.groq:
        return 'Groq';
      case SimpleProviderType.cerebras:
        return 'Cerebras';
      case SimpleProviderType.huggingface:
        return 'HuggingFace';
      case SimpleProviderType.github:
        return 'GitHub Models';
      case SimpleProviderType.nvidia:
        return 'NVIDIA NIM';
      case SimpleProviderType.together:
        return 'Together AI';
      case SimpleProviderType.mistral:
        return 'Mistral AI';
      case SimpleProviderType.cohere:
        return 'Cohere';
      case SimpleProviderType.deepseek:
        return 'DeepSeek';
      case SimpleProviderType.custom:
        return 'Custom (OpenAI-Compatible)';
    }
  }

  String get defaultBaseUrl {
    switch (this) {
      case SimpleProviderType.openrouter:
        return 'https://openrouter.ai/api/v1';
      case SimpleProviderType.gemini:
        return 'https://generativelanguage.googleapis.com/v1beta';
      case SimpleProviderType.groq:
        return 'https://api.groq.com/openai/v1';
      case SimpleProviderType.cerebras:
        return 'https://api.cerebras.ai/v1';
      case SimpleProviderType.huggingface:
        return 'https://router.huggingface.co/v1';
      case SimpleProviderType.github:
        return 'https://models.github.ai/inference';
      case SimpleProviderType.nvidia:
        return 'https://integrate.api.nvidia.com/v1';
      case SimpleProviderType.together:
        return 'https://api.together.xyz/v1';
      case SimpleProviderType.mistral:
        return 'https://api.mistral.ai/v1';
      case SimpleProviderType.cohere:
        return 'https://api.cohere.com/compatibility/v1';
      case SimpleProviderType.deepseek:
        return 'https://api.deepseek.com/v1';
      case SimpleProviderType.custom:
        return '';
    }
  }

  String get keyHint {
    switch (this) {
      case SimpleProviderType.openrouter:
        return 'sk-or-v1-...';
      case SimpleProviderType.gemini:
        return 'AIza...';
      case SimpleProviderType.groq:
        return 'gsk_...';
      case SimpleProviderType.cerebras:
        return 'csk-...';
      case SimpleProviderType.huggingface:
        return 'hf_...';
      case SimpleProviderType.github:
        return 'ghp_... / github_pat_...';
      case SimpleProviderType.nvidia:
        return 'nvapi-...';
      case SimpleProviderType.deepseek:
        return 'sk-...';
      default:
        return 'API Key';
    }
  }

  String get finderDescription {
    switch (this) {
      case SimpleProviderType.openrouter:
        return 'Live list of 100% free (:free) models — no API key required to browse';
      case SimpleProviderType.gemini:
        return 'Live from Google AI Studio (v1beta/models) — requires AIza key';
      case SimpleProviderType.groq:
        return 'Live active Groq models — requires gsk_ key';
      case SimpleProviderType.cerebras:
        return 'Live Cerebras models — requires API key';
      case SimpleProviderType.huggingface:
        return 'Live from router.huggingface.co/v1/models — requires hf_ token';
      case SimpleProviderType.github:
        return 'Live GitHub Models catalog — requires GitHub token';
      case SimpleProviderType.nvidia:
        return 'Live NVIDIA NIM models — requires nvapi- key';
      case SimpleProviderType.together:
        return 'Live Together AI models — requires API key';
      case SimpleProviderType.mistral:
        return 'Live Mistral & Pixtral models — requires API key';
      case SimpleProviderType.cohere:
        return 'Live Cohere models — requires API key';
      case SimpleProviderType.deepseek:
        return 'Live DeepSeek models — requires API key';
      case SimpleProviderType.custom:
        return 'Live from any OpenAI-compatible endpoint (/models)';
    }
  }

  String get defaultVisionModelId {
    switch (this) {
      case SimpleProviderType.gemini:
        return 'gemini-3.5-flash-lite';
      case SimpleProviderType.openrouter:
        return 'google/gemma-3-27b-it:free';
      case SimpleProviderType.groq:
        return 'meta-llama/llama-4-scout-17b-16e-instruct';
      case SimpleProviderType.mistral:
        return 'pixtral-12b-2409';
      case SimpleProviderType.together:
        return 'meta-llama/Llama-3.2-11B-Vision-Instruct-Turbo';
      case SimpleProviderType.nvidia:
        return 'meta/llama-3.2-11b-vision-instruct';
      case SimpleProviderType.huggingface:
        return 'Qwen/Qwen2.5-VL-7B-Instruct';
      case SimpleProviderType.github:
        return 'gpt-4o-mini';
      case SimpleProviderType.cohere:
        return 'command-a-vision-07-2025';
      default:
        return '';
    }
  }

  bool get isGeminiNative => this == SimpleProviderType.gemini;

  static SimpleProviderType fromName(String? raw) {
    final clean = (raw ?? '').trim().toLowerCase();
    for (final v in SimpleProviderType.values) {
      if (v.name.toLowerCase() == clean) return v;
    }
    return SimpleProviderType.openrouter;
  }
}

/// A live model discovered directly from a provider's API endpoint.
class LiveDiscoveredModel {
  final String id;
  final String name;
  final SimpleProviderType provider;
  final String baseUrl;
  final String apiKey;
  final bool isVision;
  final int contextLength;

  const LiveDiscoveredModel({
    required this.id,
    required this.name,
    required this.provider,
    required this.baseUrl,
    required this.apiKey,
    required this.isVision,
    this.contextLength = 0,
  });

  String get modalityLabel => isVision ? '👁 Vision / Manga' : '📝 Text';

  String get contextLabel {
    if (contextLength <= 0) return '';
    if (contextLength >= 1000000) {
      return '${(contextLength / 1000000).toStringAsFixed(1).replaceAll('.0', '')}M';
    }
    if (contextLength >= 1000) {
      return '${(contextLength / 1000).round()}K';
    }
    return '$contextLength';
  }
}

/// Typed HTTP exception carrying the HTTP status code so transient rate limits
/// (HTTP 429) can back off cleanly without silent model swapping.
class AiHttpException implements Exception {
  final int? statusCode;
  final String message;

  const AiHttpException(this.statusCode, this.message);

  bool get isRateLimit => statusCode == 429;

  @override
  String toString() => message;
}

/// Engine A — Direct Google Translate Free client (`translate.googleapis.com`).
/// - Direct GET requests strictly <= 450 chars (no [[0]] tags, no huge URLs)
/// - Paragraph-level split verification with automatic 1-by-1 paragraph fallback
/// - Surfaces exact errors cleanly; never silently dumps untranslated English
class GoogleTranslateDirectClient {
  static const int maxCharsPerRequest = 450;
  static const Duration _connectTimeout = Duration(seconds: 12);
  static const Duration _receiveTimeout = Duration(seconds: 18);

  static Dio _createDio() {
    return Dio(
      BaseOptions(
        connectTimeout: _connectTimeout,
        receiveTimeout: _receiveTimeout,
        sendTimeout: const Duration(seconds: 10),
        validateStatus: (status) => status != null && status < 600,
        headers: const {
          'User-Agent':
              'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36',
          'Accept': 'application/json,text/plain,*/*',
        },
      ),
    );
  }

  /// Translates arbitrary text in <= 500-char GET requests.
  Future<String> translateText(
    String text, {
    String sourceLang = 'auto',
    String targetLang = 'fa',
    CancelToken? cancelToken,
  }) async {
    final trimmed = dehyphenateText(text.trim());
    if (trimmed.isEmpty) return text;

    final sl = _mapLanguageCode(sourceLang, isSource: true);
    final tl = _mapLanguageCode(targetLang, isSource: false);

    final paragraphs = trimmed
        .split(RegExp(r'\n\s*\n+'))
        .map((p) => p.trim())
        .where((p) => p.isNotEmpty)
        .toList();

    final isRtl = Languages.isRtlCode(tl);
    if (paragraphs.length <= 1) {
      final raw = await _translateSingleOrSplitParagraph(
        trimmed,
        sl: sl,
        tl: tl,
        cancelToken: cancelToken,
      );
      return cleanExportText(raw, isRtl: isRtl, targetLang: tl);
    }

    final outParagraphs = await translateParagraphs(
      paragraphs,
      sourceLang: sourceLang,
      targetLang: targetLang,
      concurrency: 3,
      cancelToken: cancelToken,
    );
    return outParagraphs.join('\n\n');
  }

  /// Translates a list of paragraphs using <= 450-char groups (no [[0]] tags)
  /// with lightweight `concurrency = 3`.
  /// Automatically detects and translates embedded foreign quotes (German/French/Italian/etc.)
  /// even when source language is locked (e.g. `en`).
  Future<List<String>> translateParagraphs(
    List<String> paragraphs, {
    String sourceLang = 'auto',
    String targetLang = 'fa',
    int concurrency = 3,
    void Function(int completedCount, int totalCount)? onProgress,
    CancelToken? cancelToken,
  }) async {
    if (paragraphs.isEmpty) return <String>[];

    final sl = _mapLanguageCode(sourceLang, isSource: true);
    final tl = _mapLanguageCode(targetLang, isSource: false);
    final cleanParagraphs =
        paragraphs.map((p) => dehyphenateText(p)).toList(growable: false);
    final results = List<String>.filled(paragraphs.length, '', growable: true);

    // Build small groups whose joined length is strictly <= maxCharsPerRequest
    final groups = <List<int>>[];
    var curGroup = <int>[];
    int curLen = 0;

    for (int i = 0; i < cleanParagraphs.length; i++) {
      final p = cleanParagraphs[i].trim();
      if (p.isEmpty) continue;

      if (p.contains('\n\n') || p.length > maxCharsPerRequest) {
        if (curGroup.isNotEmpty) {
          groups.add(curGroup);
          curGroup = <int>[];
          curLen = 0;
        }
        groups.add([i]);
        continue;
      }

      final addLen = curGroup.isEmpty ? p.length : p.length + 2;
      if (curGroup.isNotEmpty && curLen + addLen > maxCharsPerRequest) {
        groups.add(curGroup);
        curGroup = <int>[i];
        curLen = p.length;
      } else {
        curGroup.add(i);
        curLen += addLen;
      }
    }
    if (curGroup.isNotEmpty) {
      groups.add(curGroup);
    }

    int nextGroup = 0;
    int completedCount = 0;
    final workerCount = math.max(1, math.min(concurrency.clamp(1, 3), groups.length));

    Future<void> runWorker() async {
      while (true) {
        if (cancelToken?.isCancelled == true) {
          throw DioException.requestCancelled(
            requestOptions: RequestOptions(path: '/translate_a/single'),
            reason: 'Cancelled by user',
          );
        }
        final gIdx = nextGroup++;
        if (gIdx >= groups.length) break;
        final group = groups[gIdx];

        if (group.length == 1) {
          final idx = group.first;
          final raw = await _translateSingleOrSplitParagraph(
            cleanParagraphs[idx],
            sl: sl,
            tl: tl,
            cancelToken: cancelToken,
          );
          final isRtlTarget = Languages.isRtlCode(tl);
          results[idx] = cleanExportText(raw, isRtl: isRtlTarget, targetLang: tl);
          completedCount++;
          onProgress?.call(completedCount, paragraphs.length);
          continue;
        }

        final joined = group.map((i) => cleanParagraphs[i].trim()).join('\n\n');
        final joinedOut = await _fetchSingleGet(
          joined,
          sl: sl,
          tl: tl,
          cancelToken: cancelToken,
        );
        final splitParts = joinedOut
            .split(RegExp(r'\n\s*\n+'))
            .map((s) => s.trim())
            .where((s) => s.isNotEmpty)
            .toList();

        final isRtlTarget = ['fa', 'ar', 'he', 'ur', 'ps', 'ku'].contains(tl.toLowerCase());
        if (splitParts.length == group.length) {
          for (int k = 0; k < group.length; k++) {
            final idx = group[k];
            final part = await _rescueUntranslatedOrForeignQuotes(
              cleanParagraphs[idx],
              splitParts[k],
              sl: sl,
              tl: tl,
              cancelToken: cancelToken,
            );
            _verifyNotSilentUntranslated(cleanParagraphs[idx], part, tl);
            results[idx] = cleanExportText(part, isRtl: isRtlTarget, targetLang: tl);
            completedCount++;
            onProgress?.call(completedCount, paragraphs.length);
          }
        } else {
          // Split count mismatched — translate each paragraph 1-by-1 directly
          for (final idx in group) {
            final singleOut = await _translateSingleOrSplitParagraph(
              cleanParagraphs[idx],
              sl: sl,
              tl: tl,
              cancelToken: cancelToken,
            );
            results[idx] = cleanExportText(singleOut, isRtl: isRtlTarget, targetLang: tl);
            completedCount++;
            onProgress?.call(completedCount, paragraphs.length);
          }
        }
      }
    }

    if (groups.isNotEmpty) {
      await Future.wait(List.generate(workerCount, (_) => runWorker()));
    }
    return results;
  }

  Future<String> _translateSingleOrSplitParagraph(
    String paragraph, {
    required String sl,
    required String tl,
    CancelToken? cancelToken,
  }) async {
    final trimmed = dehyphenateText(paragraph.trim());
    if (trimmed.isEmpty) return paragraph;

    final subChunks = splitIntoBoundedChunks(trimmed, maxCharsPerRequest);
    final outParts = <String>[];
    for (final sub in subChunks) {
      var translated = await _fetchSingleGet(
        sub,
        sl: sl,
        tl: tl,
        cancelToken: cancelToken,
      );
      translated = await _rescueUntranslatedOrForeignQuotes(
        sub,
        translated,
        sl: sl,
        tl: tl,
        cancelToken: cancelToken,
      );
      if (hasExcessiveUntranslatedLatin(
        translated,
        source: sub,
        targetLang: tl,
      )) {
        try {
          final retried = await _fetchSingleGet(
            sub,
            sl: 'auto',
            tl: tl,
            cancelToken: cancelToken,
          );
          if (retried.trim().isNotEmpty &&
              !hasExcessiveUntranslatedLatin(
                retried,
                source: sub,
                targetLang: tl,
              )) {
            translated = retried;
          } else {
            // Sentence-by-sentence recovery when a multi-sentence chunk echoed English
            final sents = sub.split(RegExp(r'(?<=[.!?])\s+'));
            if (sents.length > 1) {
              final sentOuts = <String>[];
              for (final s in sents) {
                if (s.trim().isEmpty) continue;
                sentOuts.add(
                  await _fetchSingleGet(
                    s.trim(),
                    sl: 'auto',
                    tl: tl,
                    cancelToken: cancelToken,
                  ),
                );
              }
              final joinedRetry = sentOuts.join(' ').trim();
              if (joinedRetry.isNotEmpty) {
                translated = joinedRetry;
              }
            }
          }
        } catch (_) {}
      }
      final leakedLines = findUntranslatedLatinLineIndices(
        translated,
        targetLang: tl,
      );
      if (leakedLines.isNotEmpty) {
        final lines = translated.split('\n');
        for (final li in leakedLines) {
          if (li < 0 || li >= lines.length) continue;
          final origLine = lines[li].trim();
          if (origLine.isEmpty) continue;
          try {
            final lineRetry = await _fetchSingleGet(
              origLine,
              sl: 'auto',
              tl: tl,
              cancelToken: cancelToken,
            );
            final cleanRetry = lineRetry.trim();
            if (cleanRetry.isNotEmpty &&
                findUntranslatedLatinLineIndices(
                  cleanRetry,
                  targetLang: tl,
                ).isEmpty) {
              lines[li] = cleanRetry;
            }
          } catch (_) {}
        }
        translated = lines.join('\n');
      }
      _verifyNotSilentUntranslated(sub, translated, tl);
      outParts.add(translated);
    }
    return outParts.join(' ');
  }

  /// Translates embedded German/French/Italian/foreign quotes left unchanged
  /// when `sl` was locked (e.g. `sl=en`) by retrying them with `sl=auto`.
  Future<String> _rescueUntranslatedOrForeignQuotes(
    String source,
    String translated, {
    required String sl,
    required String tl,
    CancelToken? cancelToken,
  }) async {
    final cleanSrc = source.trim();
    var out = translated.trim();
    if (cleanSrc.isEmpty || out.isEmpty) return translated;

    const nonLatinTargets = {
      'fa',
      'ar',
      'he',
      'ur',
      'ru',
      'ja',
      'ko',
      'zh-cn',
      'zh',
      'hi',
      'bn',
      'ta',
      'th',
    };
    // Whole-block unchanged: retry even on auto-detect or Latin targets
    if (out.toLowerCase() == cleanSrc.toLowerCase() &&
        RegExp(r'[A-Za-zÀ-ÿ]{3,}').hasMatch(cleanSrc)) {
      try {
        out = await _fetchSingleGet(
          cleanSrc,
          sl: 'auto',
          tl: tl,
          cancelToken: cancelToken,
        );
      } catch (_) {}
      return out;
    }

    // Check for multi-word foreign Latin spans (>= 3 words, >= 14 chars) echoed verbatim from source
    final latinClauseRegex = RegExp(
      r"[A-Za-zÀ-ÿ][A-Za-zÀ-ÿ'’\-]*(?:\s+[A-Za-zÀ-ÿ0-9'’\-,;:]+){2,}[.!?]?",
    );
    final srcLower = cleanSrc.toLowerCase();
    final matches = latinClauseRegex.allMatches(out).toList();
    int replacements = 0;
    for (final m in matches.reversed) {
      if (replacements >= 4) break;
      final span = m.group(0)!.trim();
      if (span.length < 14) continue;
      if (!srcLower.contains(span.toLowerCase())) continue;
      try {
        final rescued = await _fetchSingleGet(
          span,
          sl: 'auto',
          tl: tl,
          cancelToken: cancelToken,
        );
        if (rescued.trim().isNotEmpty &&
            rescued.trim().toLowerCase() != span.toLowerCase()) {
          out = out.replaceRange(m.start, m.end, rescued.trim());
          replacements++;
        }
      } catch (_) {}
    }
    return out;
  }

  Future<String> _fetchSingleGet(
    String text, {
    required String sl,
    required String tl,
    CancelToken? cancelToken,
  }) async {
    final cleanText = text.trim();
    if (cleanText.isEmpty) return text;

    final uri = Uri.https(
      'translate.googleapis.com',
      '/translate_a/single',
      <String, String>{
        'client': 'gtx',
        'sl': sl,
        'tl': tl,
        'dt': 't',
        'q': cleanText,
      },
    );

    final dio = _createDio();
    try {
      final response = await dio
          .getUri<dynamic>(uri, cancelToken: cancelToken)
          .timeout(const Duration(seconds: 18));
      final code = response.statusCode ?? 0;
      if (code != 200) {
        final rawErr = decodeRawBodyText(response.data).trim();
        final preview = rawErr.length > 180 ? '${rawErr.substring(0, 180)}...' : rawErr;
        throw Exception(
          'Google Translate error (HTTP $code)${preview.isNotEmpty ? ': $preview' : ''}',
        );
      }

      dynamic payload = response.data;
      if (payload is List<int>) {
        payload = jsonDecode(utf8.decode(payload, allowMalformed: true));
      } else if (payload is String) {
        payload = jsonDecode(payload);
      }

      if (payload is List && payload.isNotEmpty && payload[0] is List) {
        final segments = payload[0] as List;
        final buffer = StringBuffer();
        for (final seg in segments) {
          if (seg is List && seg.isNotEmpty && seg[0] != null) {
            buffer.write(seg[0].toString());
          }
        }
        final out = buffer.toString().trim();
        if (out.isNotEmpty) return out;
      }

      throw Exception('Google Translate returned an invalid response (malformed JSON).');
    } on TimeoutException {
      throw Exception('Google Translate timed out. Please check your internet/VPN connection.');
    } on DioException catch (e) {
      if (e.type == DioExceptionType.cancel) rethrow;
      throw Exception('Google Translate connection error: ${e.message ?? e.type.name}');
    } finally {
      dio.close();
    }
  }

  static void _verifyNotSilentUntranslated(
    String source,
    String translated,
    String targetCode,
  ) {
    final cleanSrc = source.trim();
    final cleanOut = translated.trim();
    if (cleanOut.isEmpty) {
      throw Exception('Google Translate returned empty text.');
    }
    if (targetCode != 'en' &&
        cleanSrc.length >= 12 &&
        RegExp(r'[a-zA-Z]{3,}\s+[a-zA-Z]{3,}').hasMatch(cleanSrc) &&
        cleanOut.toLowerCase() == cleanSrc.toLowerCase()) {
      throw Exception(
        'Google Translate returned the original text unchanged (possible temporary IP rate limit).',
      );
    }
  }

  /// Splits text into clean <= [maxChars] chunks on sentence/word boundaries.
  static List<String> splitIntoBoundedChunks(String text, int maxChars) {
    final trimmed = text.trim();
    if (trimmed.length <= maxChars) return [trimmed];

    final chunks = <String>[];
    final sentences = trimmed.split(RegExp(r'(?<=[.!?؟؛。！？])\s+'));
    var current = '';

    void emitLongWordOrClause(String segment) {
      final words = segment.split(RegExp(r'\s+'));
      var line = '';
      for (final w in words) {
        if (w.isEmpty) continue;
        if (w.length > maxChars) {
          if (line.isNotEmpty) {
            chunks.add(line.trim());
            line = '';
          }
          for (int k = 0; k < w.length; k += maxChars) {
            chunks.add(w.substring(k, math.min(k + maxChars, w.length)));
          }
          continue;
        }
        if (line.isEmpty) {
          line = w;
        } else if (line.length + 1 + w.length > maxChars) {
          chunks.add(line.trim());
          line = w;
        } else {
          line = '$line $w';
        }
      }
      if (line.isNotEmpty) chunks.add(line.trim());
    }

    for (final s in sentences) {
      if (s.length > maxChars) {
        if (current.isNotEmpty) {
          chunks.add(current.trim());
          current = '';
        }
        emitLongWordOrClause(s);
      } else if (current.isEmpty) {
        current = s;
      } else if (current.length + 1 + s.length > maxChars) {
        chunks.add(current.trim());
        current = s;
      } else {
        current = '$current $s';
      }
    }
    if (current.isNotEmpty) chunks.add(current.trim());
    return chunks.isEmpty ? [trimmed] : chunks;
  }

  static String _mapLanguageCode(String lang, {required bool isSource}) {
    final clean = lang.trim();
    if (isSource && (clean.isEmpty || clean.toLowerCase() == 'auto')) {
      return 'auto';
    }
    const map = {
      'English': 'en',
      'Persian': 'fa',
      'Farsi': 'fa',
      'Arabic': 'ar',
      'Chinese': 'zh-CN',
      'zh': 'zh-CN',
      'Japanese': 'ja',
      'Korean': 'ko',
      'Spanish': 'es',
      'French': 'fr',
      'German': 'de',
      'Italian': 'it',
      'Portuguese': 'pt',
      'Russian': 'ru',
      'Turkish': 'tr',
      'Hindi': 'hi',
      'Urdu': 'ur',
    };
    return map[clean] ?? clean.toLowerCase();
  }
}

/// Engine B — Simple BYOK AI Client.
/// - OpenAI-compatible: `POST ${baseUrl}/chat/completions` (`Bearer $apiKey`)
/// - Google Gemini native: `POST https://generativelanguage.googleapis.com/v1beta/models/${model}:generateContent?key=${apiKey}`
/// - Live model discovery directly from each provider's real API endpoint
/// - NO silent model swapping, NO hidden retry cascades, NO thinkingConfig injection
class SimpleAiClient {
  static const Duration _connectTimeout = Duration(seconds: 15);
  static const Duration _sendTimeout = Duration(seconds: 25);
  static const Duration _receiveTimeout = Duration(seconds: 60);

  static const int defaultBatchMaxChars = 8000;
  static const int defaultBatchMaxParagraphs = 120;
  static const double defaultTemperature = 0.2;
  static const Duration interBatchDelay = Duration(milliseconds: 800);
  static const List<int> rateLimitBackoffSeconds = [8, 15, 25];
  static const String defaultMinimalPersianSystemPrompt =
      'Translate ALL text (including German/French/Italian quotes) into natural, uncensored Persian. Fix obvious source OCR homoglyph/letter confusions from surrounding context and keep proper nouns, character names, and mythological/technical terms 100% consistent across all pages. ALWAYS adapt ALL punctuation (commas، semicolons؛ question marks؟ quotation marks«» colons: periods. and dashes) to natural Persian grammar instead of copying source-language punctuation 1-to-1 or using em-dashes (—). Write clean modern Persian WITHOUT unnecessary vowel diacritics (never add فتحته/کسره/ضمه/سکون like ـَ ـِ ـُ ـْ on words such as گورِ or قلبِ; keep ضروری تشدید ّ and نیم‌فاصله ZWNJ only where required). Never output markdown dividers (--- or ___), underscores (_), or leftover English sentences. Emit [[FOOTNOTE: <note text>]] for source footnotes AND whenever a key mythological, historical, literary, or philosophical term/name benefits from a brief scholarly note (placed cleanly at the bottom of the page by the PDF engine). NEVER wrap copyright lines, metadata, or poem/section titles in FOOTNOTE tags, and NEVER write manual table-of-contents or end-of-book analysis sections. Keep section/chapter headings clean on their own line so the book layout renders them bold. Use native Persian digits (۰۱۲۳۴۵۶۷۸۹) for numbers in prose and anchor every [[FOOTNOTE: ...]] immediately after its word/punctuation without spaces. Preserve existing footnote markers and line breaks. Output ONLY translation.';

  static const String imagePlaceholderPromptInstruction =
      'If the source contains [[IMAGE_0]], [[IMAGE_1]], etc., keep EVERY [[IMAGE_N]] marker verbatim on its own line and place it right where the text references that figure/illustration or immediately below its matching paragraph/caption.';

  static String _targetPunctuationRule(String targetLang, String targetName) {
    final code = targetLang.trim().toLowerCase().split(RegExp(r'[-_]')).first;
    switch (code) {
      case 'ar':
        return 'Use standard Arabic punctuation (، ؛ ؟ «...») with strict RTL flow, clean modern Arabic without stray short-vowel diacritics, and no leftover Latin punctuation.';
      case 'de':
        return 'Use native German quotation marks („...") and standard German comma/spacing rules without stray Arabic/Persian commas or semicolons.';
      case 'fr':
        return 'Use native French guillemets (« ... ») with proper thin-space spacing before ; : ? ! (without awkward line-break orphans) and never leak Arabic/Persian punctuation.';
      case 'es':
        return 'Use native Spanish punctuation (¿...?, ¡...!, «...» or "...") with proper spacing and no stray Arabic/Persian punctuation.';
      case 'ru':
        return 'Use native Russian guillemets («...») and Russian dash/comma/spacing rules with no stray Arabic/Persian punctuation.';
      case 'en':
        return 'Use standard English quotation marks ("...") and clean punctuation spacing with no stray Arabic/Persian commas or semicolons.';
      case 'zh':
      case 'ja':
      case 'ko':
        return 'Use native CJK full-width punctuation (， 。 「」 《》${code == 'ja' ? ' 、' : ''}) cleanly inside $targetName prose without mixing stray half-width ASCII or Arabic/Persian punctuation.';
      default:
        return 'Use $targetName\'s native quotation marks and punctuation spacing cleanly without stray foreign punctuation.';
    }
  }

  static String buildDefaultSystemPrompt({
    required String targetLang,
    required String targetName,
    String customPrompt = '',
    bool hasImagePlaceholders = false,
  }) {
    final base = targetLang.toLowerCase() == 'fa'
        ? defaultMinimalPersianSystemPrompt
        : 'Translate ALL text (including foreign quotes) into natural, uncensored $targetName. Fix obvious source OCR homoglyph/character confusions from surrounding context and keep proper nouns, character names, and mythological/technical terms 100% consistent across all pages. ALWAYS adapt ALL punctuation (commas, semicolons, periods, quotation marks, colons, and dashes) to $targetName\'s natural grammar and typography instead of copying source-language punctuation 1-to-1; ${_targetPunctuationRule(targetLang, targetName)} Avoid unnecessary em-dashes (—), en-dashes (–), and tatweel/kashida (ـ); use a dash only when strictly required by target-language grammar. Never output --- or ___ or leftover source sentences. Emit [[FOOTNOTE: <note text>]] for source footnotes AND whenever a key literary, historical, or technical term benefits from a brief translator note (rendered at the bottom of the page by the book layout). NEVER wrap copyright notices, metadata, or poem/section titles in FOOTNOTE tags, and NEVER generate manual table-of-contents or end-of-book analysis sections. Keep chapter/section headings clean on their own line so the layout engine styles them bold. Use target-language native numerals (Arabic-Indic ٠-٩ for Arabic, Persian ۰-۹ for Persian, Western 0-9 for LTR languages) and anchor every [[FOOTNOTE: ...]] tightly next to its word/punctuation without spaces. Preserve line breaks. Output ONLY translation.';
    final parts = <String>[base];
    if (hasImagePlaceholders) {
      parts.add(imagePlaceholderPromptInstruction);
    }
    final custom = customPrompt.trim();
    if (custom.isNotEmpty) {
      parts.add(custom);
    }
    return parts.join('\n');
  }

  static Map<String, dynamic> buildOpenAiChatBody({
    required String model,
    required String systemPrompt,
    required String userPrompt,
    double temperature = defaultTemperature,
  }) {
    return <String, dynamic>{
      'model': model,
      'messages': [
        if (systemPrompt.trim().isNotEmpty)
          {'role': 'system', 'content': systemPrompt.trim()},
        {'role': 'user', 'content': userPrompt},
      ],
      'temperature': temperature,
      'stream': false,
    };
  }

  static bool isRateLimitError(Object error) {
    if (error is AiHttpException) return error.isRateLimit;
    if (error is DioException && error.response?.statusCode == 429) {
      return true;
    }
    final msg = error.toString();
    final lower = msg.toLowerCase();
    return msg.contains('(429)') ||
        lower.contains('http 429') ||
        lower.contains('status 429') ||
        lower.contains('rate limit') ||
        lower.contains('rate_limit') ||
        msg.contains('RESOURCE_EXHAUSTED') ||
        lower.contains('too many requests');
  }

  /// Detects temporary server overload (`503` / `502` / `504` / `529`), "overloaded",
  /// or transient socket/timeout errors that should back off cleanly before alerting the user.
  static bool isTransientOverloadError(Object error) {
    if (error is AiHttpException) {
      const transientCodes = {502, 503, 504, 529};
      if (transientCodes.contains(error.statusCode)) return true;
    }
    if (error is DioException) {
      const transientCodes = {502, 503, 504, 529};
      if (transientCodes.contains(error.response?.statusCode)) return true;
      if (error.type == DioExceptionType.connectionTimeout ||
          error.type == DioExceptionType.receiveTimeout ||
          error.type == DioExceptionType.sendTimeout ||
          error.type == DioExceptionType.connectionError) {
        return true;
      }
    }
    final lower = error.toString().toLowerCase();
    return lower.contains('(503)') ||
        lower.contains('(502)') ||
        lower.contains('(504)') ||
        lower.contains('(529)') ||
        lower.contains('overloaded') ||
        lower.contains('service unavailable') ||
        lower.contains('temporarily unavailable') ||
        lower.contains('high demand') ||
        lower.contains('timeout') ||
        lower.contains('خطای شبکه') ||
        lower.contains('اتصال');
  }

  static bool isContentSafetyError(Object error) {
    final lower = error.toString().toLowerCase();
    return lower.contains('prohibited_content') ||
        lower.contains('safety') ||
        lower.contains('recitation') ||
        lower.contains('blocklist') ||
        lower.contains('فیلتر ایمنی');
  }

  /// Concise Persian notification summary for background failures/overload alerts.
  static String summarizeErrorForNotification(Object error) {
    if (isRateLimitError(error)) {
      return 'Rate limit / quota exceeded (429)';
    }
    if (isContentSafetyError(error)) {
      return 'Content blocked by model safety filter (PROHIBITED_CONTENT)';
    }
    if (isTransientOverloadError(error)) {
      return 'Model overloaded or server unavailable (503 / Timeout)';
    }
    final raw = error.toString().replaceFirst('Exception: ', '').trim();
    if (raw.isEmpty) return 'Unexpected translation error';
    return raw.length > 110 ? '${raw.substring(0, 110)}...' : raw;
  }

  /// Removes stray whitespace/newlines from pasted API keys.
  static String sanitizeApiKey(String rawKey) {
    return rawKey.replaceAll(RegExp(r'[\r\n\t\s]+'), '').trim();
  }

  /// Validates obvious provider vs API key prefix mismatches before sending requests.
  static String? validateProviderKeyMismatch(
    SimpleProviderType provider,
    String rawKey,
  ) {
    final key = sanitizeApiKey(rawKey);
    if (key.isEmpty) return null;

    if (provider == SimpleProviderType.gemini) {
      if (key.startsWith('sk-or-')) {
        return 'This key belongs to OpenRouter! Switch provider to OpenRouter or enter a Gemini (AIza...) key.';
      }
      if (key.startsWith('gsk_')) {
        return 'This key belongs to Groq! Switch provider to Groq or enter a Gemini (AIza...) key.';
      }
    } else if (provider == SimpleProviderType.openrouter) {
      if (key.startsWith('AIza')) {
        return 'This key belongs to Google Gemini (AIza...)! Switch provider to Google AI Studio or enter an OpenRouter (sk-or-...) key.';
      }
    }
    return null;
  }

  /// Resolves an empty Vision model field to the provider's empty-field default
  /// while preserving any user-entered model ID verbatim (trimmed).
  static String resolveVisionModelId(
    SimpleProviderType provider,
    String rawModel,
  ) {
    final clean = rawModel.trim();
    if (clean.isEmpty) {
      return provider.defaultVisionModelId;
    }
    return clean;
  }

  static String normalizeBaseUrl(
    SimpleProviderType provider,
    String customBaseUrl,
  ) {
    var raw = customBaseUrl.trim();
    if (raw.isEmpty) {
      raw = provider.defaultBaseUrl;
    }
    raw = raw.replaceAll(RegExp(r'/+$'), '');
    for (final suffix in ['/chat/completions', '/completions', '/models', '/messages']) {
      if (raw.toLowerCase().endsWith(suffix)) {
        raw = raw.substring(0, raw.length - suffix.length).replaceAll(RegExp(r'/+$'), '');
      }
    }
    raw = raw.replaceAll(RegExp(r'/v1/v1(?=/|$)'), '/v1');
    return raw;
  }

  static Dio _createDio({
    Duration connectTimeout = _connectTimeout,
    Duration sendTimeout = _sendTimeout,
    Duration receiveTimeout = _receiveTimeout,
  }) {
    return Dio(
      BaseOptions(
        connectTimeout: connectTimeout,
        sendTimeout: sendTimeout,
        receiveTimeout: receiveTimeout,
        // Always accept HTTP responses up to 599 so we can extract exact JSON error.message cleanly
        validateStatus: (status) => status != null && status < 600,
      ),
    );
  }

  static Map<String, String> _buildOpenAiHeaders(
    SimpleProviderType provider,
    String cleanBaseUrl,
    String apiKey,
  ) {
    final headers = <String, String>{
      'Content-Type': 'application/json',
    };
    if (apiKey.trim().isNotEmpty) {
      headers['Authorization'] = 'Bearer ${apiKey.trim()}';
    }
    if (provider == SimpleProviderType.openrouter ||
        cleanBaseUrl.contains('openrouter.ai')) {
      headers['HTTP-Referer'] = 'https://holkimanyus.app';
      headers['X-Title'] = 'Holkimanyus';
    }
    return headers;
  }

  /// Extracts exact JSON `error.message` (or message/detail/raw body) and formats clearly in Persian.
  static String extractHttpError(
    int? statusCode,
    dynamic data, [
    Object? fallbackError,
  ]) {
    String? serverMsg;

    final rawText = decodeRawBodyText(data).trim();
    dynamic parsed = data;
    if (parsed is List<int>) {
      try {
        parsed = jsonDecode(rawText);
      } catch (_) {
        parsed = rawText;
      }
    } else if (parsed is String && parsed.trim().isNotEmpty) {
      try {
        parsed = jsonDecode(parsed);
      } catch (_) {
        // Keep raw plain-text message
      }
    }

    final map = ResponseParser.asMap(parsed);
    if (map != null) {
      final err = map['error'];
      if (err is Map) {
        serverMsg = err['message']?.toString() ??
            err['detail']?.toString() ??
            err['status']?.toString() ??
            err.toString();
        final meta = err['metadata'];
        if (meta is Map && meta['raw'] != null) {
          final rawDetail = meta['raw'].toString().trim();
          if (rawDetail.isNotEmpty && !serverMsg.contains(rawDetail)) {
            final clipped = rawDetail.length > 160
                ? '${rawDetail.substring(0, 160)}...'
                : rawDetail;
            serverMsg = '$serverMsg ($clipped)';
          }
        }
      } else if (err is String && err.trim().isNotEmpty) {
        serverMsg = err.trim();
      }
      serverMsg ??= map['message']?.toString();
      serverMsg ??= map['detail']?.toString();
      if (serverMsg == null && map['errors'] is List && (map['errors'] as List).isNotEmpty) {
        final firstErr = (map['errors'] as List).first;
        if (firstErr is Map) {
          serverMsg = firstErr['message']?.toString() ?? firstErr.toString();
        } else {
          serverMsg = firstErr.toString();
        }
      }
    } else if (rawText.isNotEmpty) {
      serverMsg = rawText.length > 260 ? '${rawText.substring(0, 260)}...' : rawText;
    }

    final finalMsg = (serverMsg != null && serverMsg.trim().isNotEmpty)
        ? serverMsg.trim()
        : (fallbackError?.toString() ?? 'Unknown error response from server');

    switch (statusCode) {
      case 400:
        return 'Bad request (400): $finalMsg';
      case 401:
        return 'Invalid or expired API key (401): $finalMsg';
      case 403:
        return 'Unauthorized or region/key restricted (403): $finalMsg';
      case 404:
        return 'Model or API endpoint not found (404): $finalMsg';
      case 429:
        return 'Rate limit or quota exceeded (429): $finalMsg';
      default:
        if (statusCode != null && statusCode > 0) {
          return 'Server error ($statusCode): $finalMsg';
        }
        return finalMsg;
    }
  }

  /// Detects if a model supports vision / image input from modalities or model name.
  static bool detectVisionModel(
    String id,
    String name, {
    List<String> inputModalities = const [],
  }) {
    for (final mod in inputModalities) {
      final m = mod.toLowerCase().trim();
      if (m == 'image' || m == 'vision' || m == 'multimodal') {
        return true;
      }
    }
    final combined = '${id.toLowerCase()} ${name.toLowerCase()}';
    if (combined.contains('gemma-3-1b')) {
      return false;
    }
    const keywords = [
      'vision',
      'vl',
      'flash',
      'gemma-3',
      'gemini',
      '4o',
      'pixtral',
      'llama-3.2-11b',
      'llama-3.2-90b',
      'llama-4',
    ];
    for (final kw in keywords) {
      if (combined.contains(kw)) return true;
    }
    return false;
  }

  /// Fetches live, real-time models directly from each provider's own API endpoint.
  /// Never falls back to stale hardcoded pay-as-you-go lists.
  Future<List<LiveDiscoveredModel>> fetchLiveModels({
    required SimpleProviderType provider,
    required String baseUrl,
    required String apiKey,
    CancelToken? cancelToken,
  }) async {
    final cleanKey = apiKey.trim();
    final cleanBase = normalizeBaseUrl(provider, baseUrl);

    if (provider == SimpleProviderType.custom && cleanBase.isEmpty) {
      throw Exception('For Custom provider, please enter a Base URL.');
    }
    if (provider != SimpleProviderType.openrouter &&
        provider != SimpleProviderType.custom &&
        cleanKey.isEmpty) {
      throw Exception(
        'Enter an API key first to fetch ${provider.displayName} models.',
      );
    }

    final dio = _createDio(
      connectTimeout: const Duration(seconds: 15),
      receiveTimeout: const Duration(seconds: 25),
    );

    try {
      // 1. OpenRouter: GET https://openrouter.ai/api/v1/models
      if (provider == SimpleProviderType.openrouter) {
        final target = cleanBase.isNotEmpty
            ? '$cleanBase/models'
            : 'https://openrouter.ai/api/v1/models';
        final response = await dio
            .get<dynamic>(
              target,
              cancelToken: cancelToken,
              options: Options(
                headers: _buildOpenAiHeaders(provider, cleanBase, cleanKey),
              ),
            )
            .timeout(const Duration(seconds: 28));

        final code = response.statusCode ?? 0;
        if (code < 200 || code >= 300) {
          throw Exception(extractHttpError(code, response.data));
        }

        final map = ResponseParser.asMap(response.data);
        final list = (map?['data'] as List?) ?? [];
        final results = <LiveDiscoveredModel>[];

        for (final item in list) {
          if (item is! Map) continue;
          final id = item['id']?.toString().trim() ?? '';
          if (id.isEmpty) continue;

          final name = item['name']?.toString().trim() ?? id;
          final pricing = item['pricing'];
          bool isFree = id.endsWith(':free');
          if (!isFree && pricing is Map) {
            final pNum = double.tryParse(pricing['prompt']?.toString() ?? '');
            final cNum = double.tryParse(pricing['completion']?.toString() ?? '');
            if (pNum != null && cNum != null && pNum == 0.0 && cNum == 0.0) {
              isFree = true;
            }
          }
          if (!isFree) continue;

          final lowerId = id.toLowerCase();
          if (lowerId.contains('embed') || lowerId.contains('tts')) continue;

          final arch = item['architecture'];
          final modalities = <String>[];
          if (arch is Map && arch['input_modalities'] is List) {
            for (final m in arch['input_modalities'] as List) {
              modalities.add(m.toString());
            }
          }
          if (item['input_modalities'] is List) {
            for (final m in item['input_modalities'] as List) {
              modalities.add(m.toString());
            }
          }

          final ctx = int.tryParse(item['context_length']?.toString() ?? '0') ?? 0;
          results.add(
            LiveDiscoveredModel(
              id: id,
              name: name,
              provider: provider,
              baseUrl: cleanBase,
              apiKey: cleanKey,
              isVision: detectVisionModel(id, name, inputModalities: modalities),
              contextLength: ctx,
            ),
          );
        }

        if (results.isEmpty) {
          throw Exception(
            'No free models found in the live OpenRouter list.',
          );
        }
        results.sort((a, b) {
          if (a.isVision != b.isVision) return a.isVision ? -1 : 1;
          return b.contextLength.compareTo(a.contextLength);
        });
        return results;
      }

      // 2. Google AI Studio (Gemini): GET https://generativelanguage.googleapis.com/v1beta/models?key=${apiKey}
      if (provider == SimpleProviderType.gemini) {
        final uri = Uri.https(
          'generativelanguage.googleapis.com',
          '/v1beta/models',
          {'key': cleanKey},
        );
        final response = await dio
            .getUri<dynamic>(
              uri,
              cancelToken: cancelToken,
              options: Options(headers: const {'Content-Type': 'application/json'}),
            )
            .timeout(const Duration(seconds: 25));

        final code = response.statusCode ?? 0;
        if (code < 200 || code >= 300) {
          throw Exception(extractHttpError(code, response.data));
        }

        final map = ResponseParser.asMap(response.data);
        final list = (map?['models'] as List?) ?? [];
        final results = <LiveDiscoveredModel>[];

        for (final item in list) {
          if (item is! Map) continue;
          final rawName = item['name']?.toString().trim() ?? '';
          final id = rawName.replaceFirst(RegExp(r'^models/'), '');
          if (id.isEmpty) continue;

          final methods = (item['supportedGenerationMethods'] as List?)
                  ?.map((e) => e.toString())
                  .toList() ??
              [];
          if (!methods.contains('generateContent')) continue;

          final lower = id.toLowerCase();
          if (lower.contains('embedding') ||
              lower.contains('embed') ||
              lower.contains('tts') ||
              lower.contains('imagen') ||
              lower.contains('aqa') ||
              lower.contains('veo')) {
            continue;
          }

          final displayName = item['displayName']?.toString().trim() ?? id;
          final ctx = int.tryParse(item['inputTokenLimit']?.toString() ?? '0') ?? 0;
          results.add(
            LiveDiscoveredModel(
              id: id,
              name: displayName,
              provider: provider,
              baseUrl: cleanBase,
              apiKey: cleanKey,
              isVision: detectVisionModel(id, displayName),
              contextLength: ctx,
            ),
          );
        }

        if (results.isEmpty) {
          throw Exception(
            'No active generateContent models found for this Google AI Studio key.',
          );
        }
        results.sort((a, b) => a.id.compareTo(b.id));
        return results;
      }

      // 3. GitHub Models Catalog (native catalog endpoint or custom /models)
      if (provider == SimpleProviderType.github &&
          (cleanBase.isEmpty || cleanBase.contains('models.github.ai'))) {
        final response = await dio
            .get<dynamic>(
              'https://models.github.ai/catalog/models',
              cancelToken: cancelToken,
              options: Options(
                headers: {
                  'Accept': 'application/vnd.github+json',
                  'Authorization': 'Bearer $cleanKey',
                  'X-GitHub-Api-Version': '2022-11-28',
                },
              ),
            )
            .timeout(const Duration(seconds: 25));

        final code = response.statusCode ?? 0;
        if (code < 200 || code >= 300) {
          throw Exception(extractHttpError(code, response.data));
        }

        dynamic rawData = response.data;
        if (rawData is String) {
          rawData = jsonDecode(rawData);
        } else if (rawData is List<int>) {
          rawData = jsonDecode(utf8.decode(rawData, allowMalformed: true));
        }

        final list = rawData is List
            ? rawData
            : ((ResponseParser.asMap(rawData)?['data'] as List?) ??
                (ResponseParser.asMap(rawData)?['models'] as List?) ??
                []);

        final results = <LiveDiscoveredModel>[];
        for (final item in list) {
          if (item is! Map) continue;
          final id = item['id']?.toString().trim() ?? '';
          if (id.isEmpty) continue;
          final lower = id.toLowerCase();
          final task = item['task']?.toString().toLowerCase() ?? '';
          if (task.contains('embed') ||
              lower.contains('embed') ||
              lower.contains('tts') ||
              lower.contains('whisper')) {
            continue;
          }
          final name = item['name']?.toString().trim() ?? id;
          final modalities = <String>[];
          if (item['supported_input_modalities'] is List) {
            for (final m in item['supported_input_modalities'] as List) {
              modalities.add(m.toString());
            }
          }
          final limits = item['limits'];
          final ctx = limits is Map
              ? (int.tryParse(limits['max_input_tokens']?.toString() ?? '0') ?? 0)
              : 0;

          results.add(
            LiveDiscoveredModel(
              id: id,
              name: name,
              provider: provider,
              baseUrl: cleanBase,
              apiKey: cleanKey,
              isVision: detectVisionModel(id, name, inputModalities: modalities),
              contextLength: ctx,
            ),
          );
        }

        if (results.isEmpty) {
          throw Exception('No models received from GitHub Models.');
        }
        return results;
      }

      // 4. Groq, Cerebras, Mistral, Cohere, NVIDIA, HuggingFace, Together, DeepSeek, Custom
      var modelsUrl = '$cleanBase/models';
      var response = await dio
          .get<dynamic>(
            modelsUrl,
            cancelToken: cancelToken,
            options: Options(
              headers: _buildOpenAiHeaders(provider, cleanBase, cleanKey),
            ),
          )
          .timeout(const Duration(seconds: 25));

      var code = response.statusCode ?? 0;
      if (code == 404 &&
          provider == SimpleProviderType.cohere &&
          cleanBase.toLowerCase().endsWith('/compatibility/v1')) {
        final cohereBase = cleanBase.substring(
          0,
          cleanBase.length - '/compatibility/v1'.length,
        );
        modelsUrl = '$cohereBase/v1/models';
        response = await dio
            .get<dynamic>(
              modelsUrl,
              cancelToken: cancelToken,
              options: Options(
                headers: _buildOpenAiHeaders(provider, cleanBase, cleanKey),
              ),
            )
            .timeout(const Duration(seconds: 25));
        code = response.statusCode ?? 0;
      }

      if (code < 200 || code >= 300) {
        throw Exception(extractHttpError(code, response.data));
      }

      dynamic rawData = response.data;
      if (rawData is List<int>) {
        rawData = jsonDecode(utf8.decode(rawData, allowMalformed: true));
      } else if (rawData is String) {
        rawData = jsonDecode(rawData);
      }

      List<dynamic> list = <dynamic>[];
      if (rawData is List) {
        list = rawData;
      } else {
        final map = ResponseParser.asMap(rawData);
        if (map != null) {
          if (map['data'] is List) {
            list = map['data'] as List;
          } else if (map['models'] is List) {
            list = map['models'] as List;
          }
        }
      }

      final results = <LiveDiscoveredModel>[];
      for (final item in list) {
        if (item is! Map) {
          final idStr = item.toString().trim();
          if (idStr.isNotEmpty) {
            results.add(
              LiveDiscoveredModel(
                id: idStr,
                name: idStr,
                provider: provider,
                baseUrl: cleanBase,
                apiKey: cleanKey,
                isVision: detectVisionModel(idStr, idStr),
              ),
            );
          }
          continue;
        }

        final id = (item['id'] ?? item['name'] ?? '').toString().trim();
        if (id.isEmpty) continue;

        if (provider == SimpleProviderType.groq) {
          if (item['active'] == false) continue;
        }

        if (item['endpoints'] is List) {
          final endpoints = (item['endpoints'] as List)
              .map((e) => e.toString().toLowerCase())
              .toList();
          if (endpoints.isNotEmpty && !endpoints.contains('chat')) {
            continue;
          }
        }

        final lower = id.toLowerCase();
        final modelType = item['type']?.toString().toLowerCase() ?? '';
        if (modelType.contains('embed') ||
            modelType.contains('rerank') ||
            modelType.contains('audio') ||
            modelType == 'image' ||
            lower.contains('whisper') ||
            lower.contains('tts') ||
            lower.contains('orpheus') ||
            lower.contains('guard') ||
            lower.contains('embed') ||
            lower.contains('rerank') ||
            lower.contains('moderation')) {
          continue;
        }

        final name = (item['display_name'] ?? item['name'] ?? id).toString().trim();
        final modalities = <String>[];
        if (item['supports_vision'] == true) {
          modalities.add('vision');
        }
        for (final key in ['input_modalities', 'modalities', 'capabilities']) {
          final rawMods = item[key];
          if (rawMods is List) {
            for (final m in rawMods) {
              modalities.add(m.toString());
            }
          } else if (rawMods is Map && rawMods['vision'] == true) {
            modalities.add('vision');
          }
        }
        if (item['architecture'] is Map &&
            (item['architecture'] as Map)['input_modalities'] is List) {
          for (final m in (item['architecture'] as Map)['input_modalities'] as List) {
            modalities.add(m.toString());
          }
        }

        final ctx = int.tryParse(
              (item['context_length'] ??
                      item['context_window'] ??
                      item['max_context_length'] ??
                      0)
                  .toString(),
            ) ??
            0;

        results.add(
          LiveDiscoveredModel(
            id: id,
            name: name,
            provider: provider,
            baseUrl: cleanBase,
            apiKey: cleanKey,
            isVision: detectVisionModel(id, name, inputModalities: modalities),
            contextLength: ctx,
          ),
        );
      }

      if (results.isEmpty) {
        throw Exception(
          'No active chat models returned by ${provider.displayName}.',
        );
      }

      results.sort((a, b) {
        if (a.isVision != b.isVision) return a.isVision ? -1 : 1;
        return a.id.compareTo(b.id);
      });
      return results;
    } on TimeoutException {
      throw Exception('Timed out fetching models from ${provider.displayName}.');
    } on DioException catch (e) {
      if (e.type == DioExceptionType.cancel) rethrow;
      if (e.response != null) {
        throw Exception(extractHttpError(e.response?.statusCode, e.response?.data, e.message));
      }
      throw Exception('Network error fetching models: ${e.message ?? e.type.name}');
    } finally {
      dio.close();
    }
  }

  /// Sends a straightforward text completion request with ZERO silent model swap,
  /// ZERO hidden retry cascades, and ZERO thinkingConfig injection.
  Future<String> completeText({
    required SimpleProviderType provider,
    required String baseUrl,
    required String apiKey,
    required String model,
    required String systemPrompt,
    required String userPrompt,
    double temperature = defaultTemperature,
    CancelToken? cancelToken,
  }) async {
    final cleanModel = model.trim();
    final cleanKey = sanitizeApiKey(apiKey);
    final cleanBase = normalizeBaseUrl(provider, baseUrl);

    if (cleanModel.isEmpty) {
      throw Exception('Model ID is empty.');
    }
    if (provider != SimpleProviderType.custom && cleanKey.isEmpty) {
      throw Exception('API key for ${provider.displayName} is missing.');
    }
    final mismatch = validateProviderKeyMismatch(provider, cleanKey);
    if (mismatch != null) {
      throw Exception(mismatch);
    }
    if (provider == SimpleProviderType.custom && cleanBase.isEmpty) {
      throw Exception('Base URL for Custom provider is missing.');
    }

    final dio = _createDio();
    try {
      Response<dynamic> response;

      if (provider.isGeminiNative) {
        final modelPath = cleanModel.startsWith('models/')
            ? cleanModel.substring('models/'.length)
            : cleanModel;
        final url =
            'https://generativelanguage.googleapis.com/v1beta/models/$modelPath:generateContent?key=$cleanKey';

        final isGemmaModel = modelPath.toLowerCase().startsWith('gemma');
        final Map<String, dynamic> body;
        if (isGemmaModel && systemPrompt.trim().isNotEmpty) {
          body = {
            'contents': [
              {
                'parts': [
                  {'text': '${systemPrompt.trim()}\n\n$userPrompt'},
                ],
              },
            ],
            'generationConfig': {'temperature': temperature},
          };
        } else {
          body = {
            if (systemPrompt.trim().isNotEmpty)
              'systemInstruction': {
                'parts': [
                  {'text': systemPrompt.trim()},
                ],
              },
            'contents': [
              {
                'parts': [
                  {'text': userPrompt},
                ],
              },
            ],
            'generationConfig': {'temperature': temperature},
          };
        }

        response = await dio
            .post<dynamic>(
              url,
              data: body,
              cancelToken: cancelToken,
              options: Options(headers: const {'Content-Type': 'application/json'}),
            )
            .timeout(const Duration(seconds: 65));
      } else {
        final postUrl = '$cleanBase/chat/completions';
        final headers = _buildOpenAiHeaders(provider, cleanBase, cleanKey);
        final body = buildOpenAiChatBody(
          model: cleanModel,
          systemPrompt: systemPrompt,
          userPrompt: userPrompt,
          temperature: temperature,
        );

        response = await dio
            .post<dynamic>(
              postUrl,
              data: body,
              cancelToken: cancelToken,
              options: Options(headers: headers),
            )
            .timeout(const Duration(seconds: 65));
      }

      final code = response.statusCode ?? 0;
      if (code < 200 || code >= 300) {
        throw AiHttpException(code, extractHttpError(code, response.data));
      }

      final map = ResponseParser.asMap(response.data);
      if (map == null) {
        throw Exception('Empty or invalid response from server.');
      }

      final errObj = map['error'];
      if (errObj is Map) {
        final rawCode = errObj['code'];
        final parsedCode = rawCode is int ? rawCode : int.tryParse('$rawCode');
        if (parsedCode != null && parsedCode >= 400) {
          throw AiHttpException(parsedCode, extractHttpError(parsedCode, map));
        }
      }

      final extracted = ResponseParser.extractContent(map)
          .replaceAll(RegExp(r'<think>[\s\S]*?</think>', caseSensitive: false), '')
          .replaceAll(RegExp(r'<thought>[\s\S]*?</thought>', caseSensitive: false), '')
          .trim();

      if (extracted.isEmpty) {
        throw Exception('Model returned empty text output.');
      }
      return extracted;
    } on TimeoutException {
      throw Exception('Server response timed out.');
    } on DioException catch (e) {
      if (e.type == DioExceptionType.cancel) rethrow;
      if (e.response != null) {
        throw AiHttpException(
          e.response?.statusCode,
          extractHttpError(e.response?.statusCode, e.response?.data, e.message),
        );
      }
      throw Exception('Network error: ${e.message ?? e.type.name}');
    } finally {
      dio.close();
    }
  }

  /// Sends a multimodal Vision request (text prompt + JPEG image) with ZERO silent model swap
  /// and ZERO thinkingConfig injection. Works with any OpenAI-compatible provider or Gemini Native.
  Future<String> completeVision({
    required SimpleProviderType provider,
    required String baseUrl,
    required String apiKey,
    required String model,
    required String prompt,
    required String base64Jpeg,
    double temperature = 0.2,
    CancelToken? cancelToken,
  }) async {
    final cleanModel = model.trim();
    final cleanKey = sanitizeApiKey(apiKey);
    final cleanBase = normalizeBaseUrl(provider, baseUrl);

    if (cleanModel.isEmpty) {
      throw Exception('No Vision model selected or entered.');
    }
    if (provider != SimpleProviderType.custom && cleanKey.isEmpty) {
      throw Exception('Vision API key for ${provider.displayName} is missing.');
    }
    final mismatch = validateProviderKeyMismatch(provider, cleanKey);
    if (mismatch != null) {
      throw Exception(mismatch);
    }
    if (provider == SimpleProviderType.custom && cleanBase.isEmpty) {
      throw Exception('Base URL for Custom provider is missing.');
    }

    final dio = _createDio(
      connectTimeout: const Duration(seconds: 15),
      sendTimeout: const Duration(seconds: 30),
      receiveTimeout: const Duration(seconds: 65),
    );
    try {
      Response<dynamic> response;

      if (provider.isGeminiNative) {
        final modelPath = cleanModel.startsWith('models/')
            ? cleanModel.substring('models/'.length)
            : cleanModel;
        final url =
            'https://generativelanguage.googleapis.com/v1beta/models/$modelPath:generateContent?key=$cleanKey';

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
            'temperature': temperature,
          },
        };

        response = await dio
            .post<dynamic>(
              url,
              data: body,
              cancelToken: cancelToken,
              options: Options(headers: const {'Content-Type': 'application/json'}),
            )
            .timeout(const Duration(seconds: 70));
      } else {
        final postUrl = '$cleanBase/chat/completions';
        final headers = _buildOpenAiHeaders(provider, cleanBase, cleanKey);
        final body = <String, dynamic>{
          'model': cleanModel,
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
          'temperature': temperature,
          'stream': false,
        };

        response = await dio
            .post<dynamic>(
              postUrl,
              data: body,
              cancelToken: cancelToken,
              options: Options(headers: headers),
            )
            .timeout(const Duration(seconds: 70));
      }

      final code = response.statusCode ?? 0;
      if (code < 200 || code >= 300) {
        throw AiHttpException(code, extractHttpError(code, response.data));
      }

      final map = ResponseParser.asMap(response.data);
      if (map == null) {
        throw Exception('Empty response from Vision API.');
      }

      return ResponseParser.extractContent(map);
    } on TimeoutException {
      throw Exception('Vision API timed out.');
    } on DioException catch (e) {
      if (e.type == DioExceptionType.cancel) rethrow;
      if (e.response != null) {
        throw AiHttpException(
          e.response?.statusCode,
          extractHttpError(e.response?.statusCode, e.response?.data, e.message),
        );
      }
      throw Exception('Vision API network error: ${e.message ?? e.type.name}');
    } finally {
      dio.close();
    }
  }
}
