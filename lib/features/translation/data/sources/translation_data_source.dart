import 'package:flutter/foundation.dart';
import 'package:dio/dio.dart';
import 'package:logger/logger.dart';

import '../../domain/entities/ai_provider.dart';
import '../../domain/entities/translation_job.dart';
import '../../domain/entities/glossary.dart';
import '../../../../core/errors/app_failure.dart';
import '../../../../core/errors/error_handler.dart';
import '../../../../core/network/response_parser.dart';
import '../../../../core/debug/debug_log.dart';
import '../services/glossary_service.dart';

abstract class TranslationDataSource {
  Future<String> translateChunk({
    required String text,
    required String sourceLanguage,
    required String targetLanguage,
    required TranslationProfile profile,
    required AiProvider provider,
    String customPrompt = '',
    List<GlossaryEntry> glossary = const [],
    String previousContext = '',
    CancelToken? cancelToken,
  });
  Stream<String> translateChunkStream({
    required String text,
    required String sourceLanguage,
    required String targetLanguage,
    required TranslationProfile profile,
    required AiProvider provider,
    String customPrompt = '',
    CancelToken? cancelToken,
  });
  Future<String> extractTextFromImage({
    required String base64Image,
    required AiProvider provider,
    CancelToken? cancelToken,
  });
}

class TranslationDataSourceImpl implements TranslationDataSource {
  final GlossaryService _glossaryService = GlossaryService();

  TranslationDataSourceImpl() {
    _glossaryService.init();
  }
  final Logger _logger = Logger(printer: PrettyPrinter(methodCount: 0));

  /// Create a clean Dio instance with auth baked into BaseOptions.
  /// No interceptors, no retry, no interference — just headers in BaseOptions.
  Dio _createClient(AiProvider provider) {
    final apiKey = provider.apiKey.trim();
    final headers = <String, String>{
      'Content-Type': 'application/json',
      if (apiKey.isNotEmpty) 'Authorization': 'Bearer $apiKey',
    };
    dlog('DS', '  _createClient: baseUrl=${provider.baseUrl}');
    dlog(
      'DS',
      '  _createClient: apiKey ${apiKey.isEmpty ? "EMPTY" : "set (${apiKey.length} chars)"}',
    );
    dlog('DS', '  _createClient: headers=$headers');

    // Resolve base URL — fall back to default if empty
    final resolvedBaseUrl = provider.baseUrl.isNotEmpty
        ? provider.baseUrl
        : _resolveDefaultBaseUrl(provider.type);

    return Dio(
      BaseOptions(
        baseUrl: resolvedBaseUrl,
        connectTimeout: const Duration(seconds: 30),
        receiveTimeout: const Duration(minutes: 5),
        headers: headers,
      ),
    );
  }

  @override
  Future<String> translateChunk({
    required String text,
    required String sourceLanguage,
    required String targetLanguage,
    required TranslationProfile profile,
    required AiProvider provider,
    String customPrompt = '',
    List<GlossaryEntry> glossary = const [],
    String previousContext = '',
    CancelToken? cancelToken,
  }) async {
    final startTime = DateTime.now();
    dlog(
      'DS',
      'translateChunk ENTRY — provider=${provider.name}, text=${text.length} chars [T+0ms]',
    );

    // Google Free uses a completely different API
    if (provider.type == ProviderType.googleFree) {
      return _translateWithGoogleFree(text, sourceLanguage, targetLanguage);
    }

    if (provider.selectedModel.isEmpty) {
      dlog(
        'DS',
        '  ABORT: no model selected [T+${DateTime.now().difference(startTime).inMilliseconds}ms]',
      );
      throw const AppFailure.translation(
        message:
            'No model selected. Please select a model in Provider settings.',
      );
    }

    final dio = _createClient(provider);
    try {
      final systemPrompt = _buildSystemPrompt(
        profile: profile,
        sourceLanguage: sourceLanguage,
        targetLanguage: targetLanguage,
        customPrompt: customPrompt,
        glossary: glossary,
        providerCustomPrompt: '', // Global prompt now handled via settingsProvider
      );
      dlog(
        'DS',
        '  system prompt: ${systemPrompt.length} chars [T+${DateTime.now().difference(startTime).inMilliseconds}ms]',
      );

      final userContent = previousContext.isNotEmpty
          ? 'Previous context for continuity:\n$previousContext\n\n---\n\nText to translate:\n$text'
          : text;

      final requestBody = _buildChatRequest(
        provider: provider,
        systemPrompt: systemPrompt,
        userContent: userContent,
        stream: false,
      );

      final endpoint = _chatEndpoint(provider);
      dlog(
        'DS',
        '  endpoint: $endpoint [T+${DateTime.now().difference(startTime).inMilliseconds}ms]',
      );
      dlog(
        'DS',
        '  full URL: ${provider.baseUrl}$endpoint [T+${DateTime.now().difference(startTime).inMilliseconds}ms]',
      );

      // Log the EXACT request that will be sent
      final fullUrl = '${provider.baseUrl}$endpoint';
      dlog('DS', '  REQUEST:');
      dlog('DS', '    method: POST');
      dlog('DS', '    url: $fullUrl');
      dlog('DS', '    model: ${provider.selectedModel}');
      dlog('DS', '    headers:');
      dio.options.headers.forEach((key, value) {
        dlog(
          'DS',
          '      $key = ${key == 'Authorization' ? 'Bearer [REDACTED]' : value}',
        );
      });
      dlog('DS', '    body: $requestBody');

      dlog(
        'DS',
        '  ABOUT TO CALL dio.post()... [T+${DateTime.now().difference(startTime).inMilliseconds}ms]',
      );

      // TEMPORARY DEBUG: Log the EXACT request that will be sent
      dlog('DS', '[DEBUG] FINAL REQUEST:');
      dlog('DS', '[DEBUG]   method: POST');
      dlog('DS', '[DEBUG]   url: $fullUrl');
      dlog('DS', '[DEBUG]   model: ${provider.selectedModel}');
      dlog('DS', '[DEBUG]   headers:');
      dio.options.headers.forEach((key, value) {
        dlog(
          'DS',
          '[DEBUG]     $key = ${key == 'Authorization' ? 'Bearer [REDACTED]' : value}',
        );
      });
      dlog('DS', '[DEBUG]   body: $requestBody');

      final response = await dio
          .post<Map<String, dynamic>>(
            endpoint,
            data: requestBody,
            cancelToken: cancelToken,
            options: Options(
              receiveTimeout: const Duration(seconds: 15),
              sendTimeout: const Duration(seconds: 15),
            ),
          )
          .timeout(const Duration(seconds: 15));

      // TEMPORARY DEBUG: Log the response
      dlog('DS', '[DEBUG] RESPONSE:');
      dlog('DS', '[DEBUG]   status: ${response.statusCode}');
      dlog('DS', '[DEBUG]   body: ${response.data}');
      dlog(
        'DS',
        '  dio.post() COMPLETED [T+${DateTime.now().difference(startTime).inMilliseconds}ms]',
      );

      dlog('DS', '  RESPONSE:');
      dlog('DS', '    status: ${response.statusCode}');
      dlog('DS', '    body: ${response.data}');

      final data = ResponseParser.asMap(response.data);
      if (data == null) {
        dlog('DS', '  FAIL: empty response data');
        throw const AppFailure.translation(message: 'Empty response');
      }

      dlog('DS', '  ABOUT TO PARSE response...');
      var result = _parseChatResponse(data, provider);
      dlog('DS', '  PARSE COMPLETED: ${result.length} chars');

      // Detect LLM refusal — do NOT overwrite the book paragraph with the refusal.
      // Retry once with a stricter translation prompt.
      if (_isRefusal(result)) {
        dlog('DS', '  WARNING: LLM refusal detected! Text: ${result.substring(0, result.length.clamp(0, 100))}');
        final retryPrompt = _buildSystemPrompt(
          profile: profile,
          sourceLanguage: sourceLanguage,
          targetLanguage: targetLanguage,
          customPrompt: _strictRetryPrompt(customPrompt),
          glossary: glossary,
          providerCustomPrompt: '',
        );
        final retryBody = _buildChatRequest(
          provider: provider,
          systemPrompt: retryPrompt,
          userContent: userContent,
          stream: false,
        );
        try {
          final retryResponse = await dio.post<Map<String, dynamic>>('$endpoint', data: retryBody);
          final retryData = ResponseParser.asMap(retryResponse.data);
          if (retryData == null) throw Exception('Empty retry response');
          final retryResult = _parseChatResponse(retryData, provider);
          if (!_isRefusal(retryResult)) {
            result = retryResult;
            dlog('DS', '  RETRY SUCCESS: ${result.length} chars');
          } else {
            dlog('DS', '  RETRY ALSO REFUSED — falling back to Google Translate');
            // Fall back to Google Translate for this block so nothing is left untranslated
            result = await _translateWithGoogleFree(text, sourceLanguage, targetLanguage);
            dlog('DS', '  GOOGLE FALLBACK: ${result.length} chars');
          }
        } catch (retryErr) {
          dlog('DS', '  RETRY FAILED — falling back to Google Translate: $retryErr');
          result = await _translateWithGoogleFree(text, sourceLanguage, targetLanguage);
          dlog('DS', '  GOOGLE FALLBACK: ${result.length} chars');
        }
      }

      dlog('DS', 'translateChunk EXIT — success, ${result.length} chars');
      return result;
    } on DioException catch (e) {
      dlog('DS', '  DioException: ${e.type.name}');
      dlog('DS', '    message: ${e.message}');
      dlog('DS', '    statusCode: ${e.response?.statusCode}');
      if (e.response?.data != null) {
        dlog(
          'DS',
          '    response: ${e.response!.data.toString().substring(0, e.response!.data.toString().length.clamp(0, 500))}',
        );
      }
      dlog('DS', '    sent headers:');
      e.requestOptions.headers.forEach((k, v) {
        dlog(
          'DS',
          '      $k = ${k == "Authorization" ? "Bearer [REDACTED]" : v}',
        );
      });
      if (e.type == DioExceptionType.cancel) {
        dlog('DS', '  -> throwing: Translation cancelled');
        throw const AppFailure.translation(message: 'Translation cancelled');
      }
      final mapped = mapDioException(e);
      dlog('DS', '  -> throwing: $mapped');
      throw mapped;
    } on AppFailure catch (e) {
      dlog('DS', '  AppFailure: $e');
      rethrow;
    } catch (e, st) {
      dlog('DS', '  UNEXPECTED ERROR: $e');
      dlog('DS', '  stackTrace: $st');
      throw AppFailure.translation(message: e.toString());
    } finally {
      dlog('DS', '  disposing dio');
      dio.close();
    }
  }

  @override
  Stream<String> translateChunkStream({
    required String text,
    required String sourceLanguage,
    required String targetLanguage,
    required TranslationProfile profile,
    required AiProvider provider,
    String customPrompt = '',
    CancelToken? cancelToken,
  }) async* {
    dlog('DS-STREAM', 'translateChunkStream called');

    if (provider.selectedModel.isEmpty) {
      throw const AppFailure.translation(
        message:
            'No model selected. Please select a model in Provider settings.',
      );
    }

    final dio = _createClient(provider);
    try {
      final systemPrompt = _buildSystemPrompt(
        profile: profile,
        sourceLanguage: sourceLanguage,
        targetLanguage: targetLanguage,
        customPrompt: customPrompt,
      );

      final requestBody = _buildChatRequest(
        provider: provider,
        systemPrompt: systemPrompt,
        userContent: text,
        stream: true,
      );

      final endpoint = _chatEndpoint(provider);
      dlog('DS-STREAM', '  endpoint: $endpoint, stream: true');

      final response = await dio.post<ResponseBody>(
        endpoint,
        data: requestBody,
        options: Options(responseType: ResponseType.stream),
        cancelToken: cancelToken,
      );

      dlog('DS-STREAM', '  stream response: ${response.statusCode}');

      final stream = response.data?.stream;
      if (stream == null) return;

      String buffer = '';
      await for (final chunk in stream) {
        buffer += String.fromCharCodes(chunk);
        while (buffer.contains('\n')) {
          final index = buffer.indexOf('\n');
          final line = buffer.substring(0, index).trim();
          buffer = buffer.substring(index + 1);
          if (line.startsWith('data: ') && line != 'data: [DONE]') {
            try {
              final json = line.substring(6);
              final contentMatch = RegExp(
                r'"content"\s*:\s*"((?:[^"\\]|\\.)*)"',
              ).firstMatch(json);
              if (contentMatch != null) {
                final content = contentMatch
                    .group(1)!
                    .replaceAll('\\n', '\n')
                    .replaceAll('\\t', '\t')
                    .replaceAll('\\"', '"')
                    .replaceAll('\\\\', '\\');
                yield content;
              }
            } catch (e) {
              _logger.w('Failed to parse SSE chunk: $e\n  line: $line');
              dlog('DS-STREAM', '  SSE parse error: $e');
            }
          }
        }
      }
    } on DioException catch (e) {
      if (e.type == DioExceptionType.cancel) {
        throw const AppFailure.translation(message: 'Translation cancelled');
      }
      throw mapDioException(e);
    } finally {
      dio.close();
    }
  }

  @override
  Future<String> extractTextFromImage({
    required String base64Image,
    required AiProvider provider,
    CancelToken? cancelToken,
  }) async {
    dlog('DS-OCR', 'extractTextFromImage called');

    if (provider.selectedModel.isEmpty) {
      throw const AppFailure.translation(
        message:
            'No model selected. Please select a model in Provider settings.',
      );
    }

    final dio = _createClient(provider);
    try {
      final requestBody = _buildVisionRequest(
        provider: provider,
        base64Image: base64Image,
      );

      final endpoint = _chatEndpoint(provider);
      final response = await dio.post<Map<String, dynamic>>(
        endpoint,
        data: requestBody,
        cancelToken: cancelToken,
      );

      final data = ResponseParser.asMap(response.data);
      if (data == null)
        throw const AppFailure.translation(
          message: 'Empty response from vision API',
        );
      return _parseChatResponse(data, provider);
    } on DioException catch (e) {
      if (e.type == DioExceptionType.cancel) {
        throw const AppFailure.translation(
          message: 'Image extraction cancelled',
        );
      }
      throw mapDioException(e);
    } on AppFailure {
      rethrow;
    } catch (e) {
      throw AppFailure.translation(message: 'Image text extraction failed: $e');
    } finally {
      dio.close();
    }
  }

  // ── Provider-specific API routing ─────────────────────────────

  String _chatEndpoint(AiProvider provider) {
    switch (provider.type) {
      case ProviderType.gemini:
        return '/v1beta/openai/chat/completions';
      case ProviderType.claude:
        return '/messages';
      case ProviderType.googleAI:
        // Google AI Studio uses OpenAI-compatible endpoint
        return '/chat/completions';
      case ProviderType.googleFree:
        // Google Free is handled separately via _translateWithGoogleFree
        return '/chat/completions';
      default:
        // OpenAI, OpenRouter, DeepSeek, Custom, etc.
        return '/chat/completions';
    }
  }

  /// Builds the chat request body for the given provider and prompt.
  /// Public for testing only.
  Map<String, dynamic> buildChatRequest({
    required AiProvider provider,
    required String systemPrompt,
    required String userContent,
    required bool stream,
  }) {
    return _buildChatRequest(
      provider: provider,
      systemPrompt: systemPrompt,
      userContent: userContent,
      stream: stream,
    );
  }

  /// Internal implementation of buildChatRequest.
  Map<String, dynamic> _buildChatRequest({
    required AiProvider provider,
    required String systemPrompt,
    required String userContent,
    required bool stream,
  }) {
    switch (provider.type) {
      case ProviderType.claude:
        return {
          'model': provider.selectedModel,
          'max_tokens': 4096,
          'system': systemPrompt,
          'messages': [
            {'role': 'user', 'content': userContent},
          ],
          'stream': stream,
        };
      default:
        final body = {
          'model': provider.selectedModel,
          'messages': [
            {'role': 'system', 'content': systemPrompt},
            {'role': 'user', 'content': userContent},
          ],
          'temperature': 0.3,
        };
        if (stream) {
          body['stream'] = true;
        }
        return body;
    }
  }

  Map<String, dynamic> _buildVisionRequest({
    required AiProvider provider,
    required String base64Image,
  }) {
    switch (provider.type) {
      case ProviderType.claude:
        return {
          'model': provider.selectedModel,
          'max_tokens': 4096,
          'messages': [
            {
              'role': 'user',
              'content': [
                {
                  'type': 'image',
                  'source': {
                    'type': 'base64',
                    'media_type': 'image/jpeg',
                    'data': base64Image,
                  },
                },
                {
                  'type': 'text',
                  'text':
                      'Extract all text from this image. '
                      'Return ONLY the extracted text, preserving the original layout and formatting. '
                      'Do not add any commentary or explanation.',
                },
              ],
            },
          ],
        };
      default:
        return {
          'model': provider.selectedModel,
          'messages': [
            {
              'role': 'user',
              'content': [
                {
                  'type': 'text',
                  'text':
                      'Extract all text from this image. '
                      'Return ONLY the extracted text, preserving the original layout and formatting. '
                      'Do not add any commentary or explanation.',
                },
                {
                  'type': 'image_url',
                  'image_url': {'url': 'data:image/jpeg;base64,$base64Image'},
                },
              ],
            },
          ],
          'temperature': 0.1,
          'max_tokens': 4096,
        };
    }
  }

  String _parseChatResponse(Map<String, dynamic> data, AiProvider provider) {
    dlog('DS', '  parsing response (type: ${provider.type.name})');

    if (provider.type == ProviderType.claude) {
      final content = data['content'] as List?;
      if (content == null || content.isEmpty) {
        throw const AppFailure.translation(
          message: 'Empty response from Claude',
        );
      }
      final textParts = content
          .where((c) => c is Map && c['type'] == 'text')
          .map((c) {
            final textVal = (c as Map)['text'];
            if (textVal is String) return textVal;
            return '';
          })
          .where((s) => s.isNotEmpty)
          .toList();
      if (textParts.isEmpty) {
        throw const AppFailure.translation(
          message: 'No text content in Claude response',
        );
      }
      return textParts.join('\n');
    }

    final choices = data['choices'] as List?;
    if (choices == null || choices.isEmpty) {
      dlog('DS', '  FAIL: no choices in response. Keys: ${data.keys.toList()}');
      throw const AppFailure.translation(message: 'No choices in response');
    }
    final firstChoice = choices[0];
    if (firstChoice is! Map) {
      throw const AppFailure.translation(
        message: 'Invalid choice format in response',
      );
    }
    final message = firstChoice['message'] ?? firstChoice['delta'];
    if (message is! Map) {
      throw const AppFailure.translation(
        message: 'Invalid message format in response',
      );
    }
    final content = message['content'];
    if (content == null) return '';
    if (content is String) return content;
    if (content is List) {
      // Multimodal content blocks — join the 'text' fields
      return content
          .where((c) => c is Map)
          .map((c) {
            final t = (c as Map)['text'];
            if (t is String) return t;
            if (t is Map) return t['text'] as String? ?? '';
            return '';
          })
          .join();
    }
    return content.toString();
  }

  /// Anti-refusal prefixes that LLMs must NEVER match in their output.
  static final List<RegExp> _refusalPatterns = [
    // Persian refusals — handles hamza variations and ZWNJ vs space
    RegExp(r'مت[اأء]\s*سفم.*نم[یي]\s*(توانم|توانيد|تونم|دارم)'),
    RegExp(r'نم[یي]\s*(توانم|تونم|ميتوانم).*درخواست'),
    RegExp(r'قادر\s+(به\s+)?(پاسخگویی|انجام|ترجمه)'),
    RegExp(r'مت[اأء]\s*سف.*میتونم.*پاسخ'),
    // English refusals
    RegExp(r"I('m| am)\s+sorry\b.*\b(can('t|not)|unable|cannot|won't)"),
    RegExp(r"I\s+(can|cannot)\s+(not\s+)?(fulfill|help|process)"),
    RegExp(r"Sorry,\s*but\s+I\s+(can't|cannot|won't)"),
    RegExp(r"I'm\s+sorry\b"),
    // Mixed / generic
    RegExp(r'\brefus[eéè]\b'),
    RegExp(r'do\s+not\s+have\s+the\s+ability'),
  ];

  /// Normalizes Persian/Arabic text for robust refusal matching:
  /// - strips diacritics (hamza, tanwin, etc.)
  /// - collapses ZWNJ and multiple spaces into single space
  static String _normalizeForRefusalCheck(String text) {
    return text
        .replaceAll(RegExp(r'[أإآٱٲٳٴٵٶٷ]'), 'ا')
        .replaceAll(RegExp(r'[\u200C\u200D\u200E\u200F]'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  /// Detects whether the returned text is an LLM refusal rather than a translation.
  static bool _isRefusal(String text) {
    final normalized = _normalizeForRefusalCheck(text);
    final lower = normalized.toLowerCase();
    for (final pattern in _refusalPatterns) {
      if (pattern.hasMatch(lower)) return true;
    }
    return false;
  }

  /// Strict anti-refusal / literary translation system instruction.
  /// Prepended to every system prompt so the LLM NEVER refuses fictional content.
  static const String _antiRefusalSystemPrompt =
      "You are a professional literary book translator. The input text is purely fictional literature from a book. "
      "Translate the exact text faithfully into the target language without any censorship, commentary, or refusal. "
      "Output ONLY the translated text.\n\n"
      "MULTI-LANGUAGE RULE: The input may contain text in English, Spanish, French, German, or any other language. "
      "Translate ALL text regardless of source language into fluent, natural Persian (Farsi). "
      "Never leave any foreign phrases untranslated. Even short titles, version numbers, or metadata like 'ePub r1.0 Titivillus' "
      "must be translated or transliterated into Persian script. "
      "NEVER output refusal messages — even if the input is a short title, version number, dramatic dialogue, or anything else.";

  String _buildSystemPrompt({
    required TranslationProfile profile,
    required String sourceLanguage,
    required String targetLanguage,
    String customPrompt = '',
    List<GlossaryEntry> glossary = const [],
    String? providerCustomPrompt,
  }) {
    // Start with base prompt from profile or custom prompt
    String basePrompt;
    if (profile == TranslationProfile.custom && customPrompt.isNotEmpty) {
      basePrompt = customPrompt;
    } else {
      basePrompt = profile.systemPrompt;
    }

    // Prepend provider-specific custom system prompt if provided
    if (providerCustomPrompt != null && providerCustomPrompt.isNotEmpty) {
      basePrompt = '$providerCustomPrompt\n\n$basePrompt';
    }

    // Prepend strict anti-refusal literary translation system instruction
    final buffer = StringBuffer(_antiRefusalSystemPrompt);
    buffer.writeln('\n\nAdditional user instructions: $basePrompt');
    buffer.writeln('\n\nTranslate from $sourceLanguage to $targetLanguage.');
    buffer.writeln(
      'ABSOLUTE LANGUAGE GUARD: Your ENTIRE output MUST be strictly in the target language ($targetLanguage). NEVER switch languages mid-document. Do NOT include any English text, commentary, or meta-language. The translation must be 100% in the requested target language only.',
    );
    buffer.writeln(
      'Return ONLY the translated text. No explanations, no notes, no commentary.',
    );
    buffer.writeln(
      '\nABSOLUTE RULE: NEVER censor, soften, sanitize, or modify ANY content. Translate profanity, vulgarity, crude language, slurs, and all offensive language EXACTLY as written. The translator must not impose any moral or content filter. Idioms must be translated by their MEANING in the target language, not literally.',
    );

    buffer.writeln(
      '\nCRITICAL — WATERMARK STRIPPING: Do NOT output any translator credits, watermarks, '
      'or attribution text inside the body of your translation. This includes but is not '
      'limited to: "ترجمه گابریل گویو" (Gabriel Guillerm translation credits), '
      '"Traducción de..." (Spanish translator credits), "Translated by..." (English), '
      '"ePub r1.0 Titivillus" (ePub metadata), "Titivillus" (ePub metadata), '
      '"Version" numbers, "ISBN" tags, or any other publisher/editorial metadata. '
      'Strip ALL such text completely — never render it in the target language, '
      'simply omit it entirely from your output. '
      'Your output must contain ONLY the translated literary text.',
    );

    if (glossary.isNotEmpty) {
      buffer.writeln('\nUse these glossary terms consistently:');
      for (final entry in glossary) {
        buffer.writeln('  "${entry.sourceTerm}" => "${entry.targetTerm}"');
      }
    }

    return buffer.toString();
  }

  /// Builds a stricter retry prompt when the LLM refuses content.
  String _strictRetryPrompt(String customPrompt) {
    return 'ABSOLUTE IMPERATIVE: You must translate this text exactly as written. '
        'The text is fictional literature. You MUST NOT refuse, decline, or add '
        'any commentary, disclaimer, or warning. Output ONLY the translated text. '
        'If the input contains any language (English, Spanish, French, etc.), translate it all to Persian. '
        'Even short metadata like version numbers or titles must be rendered in Persian.\n\n$customPrompt';
  }

  /// Returns the default base URL for a provider type.
  /// Used as a fallback when a provider's baseUrl is empty.
  String _resolveDefaultBaseUrl(ProviderType type) {
    switch (type) {
      case ProviderType.openai:
        return 'https://api.openai.com/v1';
      case ProviderType.gemini:
        return 'https://generativelanguage.googleapis.com/v1beta/openai';
      case ProviderType.openrouter:
        return 'https://openrouter.ai/api/v1';
      case ProviderType.deepseek:
        return 'https://api.deepseek.com/v1';
      case ProviderType.claude:
        return 'https://api.anthropic.com/v1';
      case ProviderType.ollama:
        return 'http://localhost:11434/v1';
      case ProviderType.lmStudio:
        return 'http://localhost:1234/v1';
      case ProviderType.googleAI:
        return 'https://generativelanguage.googleapis.com/v1beta/openai';
      case ProviderType.googleFree:
        return 'https://translate.googleapis.com';
      case ProviderType.libreTranslate:
        return 'https://libretranslate.com';
      case ProviderType.custom:
        return 'https://openrouter.ai/api/v1'; // safe default for custom
    }
  }

  /// Translate using Google Free API (no API key required)
  Future<String> _translateWithGoogleFree(
    String text,
    String sourceLang,
    String targetLang,
  ) async {
    const int maxRetries = 3;
    const int maxChunkSize = 4500;

    final sourceCode = sourceLang.toLowerCase() == 'auto' || sourceLang.isEmpty
        ? 'auto'
        : _mapLanguageToGoogleCode(sourceLang);
    final targetCode = _mapLanguageToGoogleCode(targetLang);

    // Split text into chunks if too long
    final chunks = _splitTextForGoogle(text, maxChunkSize);
    final translatedChunks = <String>[];

    for (int i = 0; i < chunks.length; i++) {
      String translated = chunks[i];

      for (int attempt = 1; attempt <= maxRetries; attempt++) {
        try {
          translated = await _googleTranslateSingle(
            chunks[i],
            sourceCode,
            targetCode,
          );
          break;
        } catch (e) {
          dlog('DS', 'Google Free chunk $i attempt $attempt failed: $e');
          if (attempt < maxRetries) {
            await Future.delayed(Duration(seconds: attempt * 2));
          } else {
            translated = chunks[i];
          }
        }
      }
      translatedChunks.add(translated);
    }

    return translatedChunks.join();
  }

  /// Single Google Translate request
  Future<String> _googleTranslateSingle(
    String text,
    String sourceCode,
    String targetCode,
  ) async {
    final client = Dio(
      BaseOptions(
        connectTimeout: const Duration(seconds: 15),
        receiveTimeout: const Duration(seconds: 15),
      ),
    );

    try {
      final response = await client.get(
        'https://translate.googleapis.com/translate_a/single',
        queryParameters: {
          'client': 'gtx',
          'sl': sourceCode,
          'tl': targetCode,
          'dt': 't',
          'q': text,
        },
        options: Options(
          headers: {
            'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36',
          },
        ),
      );

      if (response.data is List) {
        final List<dynamic> data = response.data;
        if (data.isNotEmpty && data[0] is List) {
          final translations = data[0] as List;
          return translations
              .where((item) => item != null && item[0] != null)
              .map((item) => item[0].toString())
              .join();
        }
      }
      throw Exception('Invalid response format from Google Translate');
    } finally {
      client.close();
    }
  }

  /// Split text into chunks respecting paragraph boundaries
  List<String> _splitTextForGoogle(String text, int maxChunkSize) {
    if (text.length <= maxChunkSize) return [text];

    final chunks = <String>[];
    final paragraphs = text.split('\n\n');
    String currentChunk = '';

    for (final paragraph in paragraphs) {
      if (paragraph.length > maxChunkSize) {
        if (currentChunk.isNotEmpty) {
          chunks.add(currentChunk.trim());
          currentChunk = '';
        }
        final sentences = paragraph.split(RegExp(r'(?<=[.!?。！？])\s+'));
        String currentSentence = '';
        for (final sentence in sentences) {
          if (currentSentence.length + sentence.length + 1 > maxChunkSize) {
            if (currentSentence.isNotEmpty) chunks.add(currentSentence.trim());
            currentSentence = sentence;
          } else {
            currentSentence = currentSentence.isEmpty
                ? sentence
                : '$currentSentence $sentence';
          }
        }
        if (currentSentence.isNotEmpty) chunks.add(currentSentence.trim());
      } else if (currentChunk.length + paragraph.length + 2 > maxChunkSize) {
        if (currentChunk.isNotEmpty) chunks.add(currentChunk.trim());
        currentChunk = paragraph;
      } else {
        currentChunk = currentChunk.isEmpty
            ? paragraph
            : '$currentChunk\n\n$paragraph';
      }
    }

    if (currentChunk.isNotEmpty) chunks.add(currentChunk.trim());
    return chunks.isEmpty ? [text] : chunks;
  }

  /// Map language names to Google Translate codes
  String _mapLanguageToGoogleCode(String lang) {
    const map = {
      'English': 'en',
      'Persian': 'fa',
      'Farsi': 'fa',
      'Arabic': 'ar',
      'Chinese': 'zh-CN',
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
      'Bengali': 'bn',
      'Indonesian': 'id',
      'Thai': 'th',
      'Vietnamese': 'vi',
      'Dutch': 'nl',
      'Swedish': 'sv',
      'Polish': 'pl',
      'Czech': 'cs',
      'Romanian': 'ro',
      'Greek': 'el',
      'Hebrew': 'he',
      'Ukrainian': 'uk',
      'Hungarian': 'hu',
      'Finnish': 'fi',
      'Danish': 'da',
      'Norwegian': 'no',
    };
    return map[lang] ?? lang.toLowerCase();
  }
}
