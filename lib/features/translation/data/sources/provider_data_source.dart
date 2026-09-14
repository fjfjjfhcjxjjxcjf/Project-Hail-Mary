import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:logger/logger.dart';

import '../../domain/entities/ai_provider.dart';
import '../../../../core/errors/error_handler.dart';
import '../../../../core/network/api_client.dart';
import '../../domain/services/ai_provider_interface.dart';
import '../../domain/services/profile_engine.dart';
import '../../domain/services/prompt_template_engine.dart';

abstract class ProviderDataSource {
  Future<List<String>> fetchModels(AiProvider provider);
  Future<bool> validateApiKey(AiProvider provider);
  Future<TestConnectionResult> testConnection(AiProvider provider);
  Future<String> translate({
    required String text,
    required String sourceLang,
    required String targetLang,
    required AiProvider provider,
    required TranslationProfileConfig profile,
    String? glossaryId,
    double? temperature,
    int? maxTokens,
  });
}

class ProviderDataSourceImpl
    implements ProviderDataSource, AIProviderInterface {
  final Logger _logger = Logger(printer: PrettyPrinter(methodCount: 0));

  @override
  Future<List<String>> fetchModels(AiProvider provider) async {
    // Google Free doesn't have models to fetch
    if (provider.type == ProviderType.googleFree) {
      return [];
    }

    final client = _buildClient(provider);
    try {
      String endpoint;
      switch (provider.type) {
        case ProviderType.gemini:
          endpoint = '/v1beta/models';
          break;
        case ProviderType.googleAI:
          endpoint = '/models';
          break;
        case ProviderType.ollama:
        case ProviderType.lmStudio:
          endpoint = '/api/tags';
          break;
        default:
          // OpenAI, OpenRouter, DeepSeek, Custom, etc.
          endpoint = '/models';
      }

      final response = await client.get<Map<String, dynamic>>(endpoint);
      final data = response.data;
      if (data == null) return [];

      // Parse models based on provider type
      if (provider.type == ProviderType.ollama ||
          provider.type == ProviderType.lmStudio) {
        final models = data['models'] as List? ?? [];
        return models.map((m) => m['name'] as String).toList();
      }

      if (provider.type == ProviderType.gemini) {
        final models = data['models'] as List? ?? [];
        return models
            .map((m) => (m['name'] as String).replaceAll('models/', ''))
            .toList();
      }

      // OpenAI-compatible
      final models = data['data'] as List? ?? [];
      return models.map((m) => m['id'] as String).toList();
    } on DioException catch (e) {
      _logger.e('Fetch models error: ${e.message}');
      throw mapDioException(e);
    } finally {
      client.dispose();
    }
  }

  @override
  Future<bool> validateApiKey(AiProvider provider) async {
    try {
      await fetchModels(provider);
      return true;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<TestConnectionResult> testConnection(AiProvider provider) async {
    final stopwatch = Stopwatch()..start();
    try {
      // Special handling for Google Free - just test if we can reach the API
      if (provider.type == ProviderType.googleFree) {
        final client = Dio(
          BaseOptions(
            connectTimeout: const Duration(seconds: 10),
            receiveTimeout: const Duration(seconds: 10),
          ),
        );
        try {
          final response = await client.get(
            'https://translate.googleapis.com/translate_a/single',
            queryParameters: {
              'client': 'gtx',
              'sl': 'en',
              'tl': 'fa',
              'dt': 't',
              'q': 'test',
            },
            options: Options(
              headers: {
                'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36',
              },
            ),
          );
          stopwatch.stop();
          return TestConnectionResult(
            success: response.statusCode == 200,
            statusCode: response.statusCode ?? 0,
            errorMessage: '',
            responseTime: stopwatch.elapsedMilliseconds,
            providerType: provider.type.name,
          );
        } finally {
          client.close();
        }
      }

      final client = _buildClient(provider);
      final response = await client.get<Map<String, dynamic>>('/models');
      stopwatch.stop();

      final statusCode = response.statusCode ?? 0;
      final success = statusCode >= 200 && statusCode < 300;

      return TestConnectionResult(
        success: success,
        statusCode: statusCode,
        errorMessage: success
            ? ''
            : response.data?['error']?['message'] ?? 'Unknown error',
        responseTime: stopwatch.elapsedMilliseconds,
        providerType: provider.type.name,
      );
    } on DioException catch (e) {
      stopwatch.stop();
      return TestConnectionResult(
        success: false,
        statusCode: e.response?.statusCode ?? 0,
        errorMessage:
            e.response?.data?['error']?['message'] ??
            e.message ??
            'Network error',
        responseTime: stopwatch.elapsedMilliseconds,
        providerType: provider.type.name,
      );
    } catch (e) {
      stopwatch.stop();
      return TestConnectionResult(
        success: false,
        statusCode: 0,
        errorMessage: e.toString(),
        responseTime: stopwatch.elapsedMilliseconds,
        providerType: provider.type.name,
      );
    }
  }

  @override
  Future<String> translate({
    required String text,
    required String sourceLang,
    required String targetLang,
    required AiProvider provider,
    TranslationProfileConfig? profile,
    String? glossaryId,
    double? temperature,
    int? maxTokens,
  }) async {
    // Special handling for Google Free translation
    if (provider.type == ProviderType.googleFree) {
      return _translateWithGoogleFree(text, sourceLang, targetLang);
    }

    const int maxRetries = 3;
    Duration delay = const Duration(seconds: 2);

    for (int attempt = 1; attempt <= maxRetries; attempt++) {
      final client = _buildClient(provider);
      try {
        final systemPrompt = PromptTemplateEngine.buildSystemPrompt(
          contentType: 'novels',
          sourceLang: sourceLang,
          targetLang: targetLang,
          profile:
              profile ??
              const TranslationProfileConfig(
                id: 'default',
                name: 'Default',
                description: 'Default translation profile',
                systemPrompt: '',
              ),
        );

        final response = await client.post<Map<String, dynamic>>(
          '/chat/completions',
          data: {
            'model': provider.selectedModel,
            'messages': [
              {'role': 'system', 'content': systemPrompt},
              {'role': 'user', 'content': text},
            ],
            'temperature': temperature ?? (profile?.defaultTemperature ?? 0.3),
            'max_tokens': maxTokens ?? 4096,
          },
        );

        final data = response.data;
        if (data == null) throw Exception('Empty response');

        final choices = data['choices'] as List? ?? [];
        if (choices.isEmpty) throw Exception('No choices in response');

        final message = choices[0]['message'];
        if (message is! Map) throw Exception('Invalid message format');

        final content = message['content'] as String? ?? '';
        return content;
      } on DioException catch (e) {
        final statusCode = e.response?.statusCode;
        // Check for rate limit (429) or server error (503 / 502 / 500)
        if ((statusCode == 429 || (statusCode != null && statusCode >= 500)) &&
            attempt < maxRetries) {
          _logger.w(
            'API error $statusCode encountered. Retrying in ${delay.inSeconds}s (Attempt $attempt/$maxRetries)...',
          );
          await Future.delayed(delay);
          delay *= 2; // Exponential backoff
          continue;
        }
        _logger.e('Translate error: ${e.message}');
        throw mapDioException(e);
      } finally {
        client.dispose();
      }
    }
    throw Exception(
      'Translation failed after $maxRetries attempts due to network/rate-limit errors.',
    );
  }

  /// Translate using Google Free API (no API key required)
  Future<String> _translateWithGoogleFree(
    String text,
    String sourceLang,
    String targetLang,
  ) async {
    const int maxRetries = 3;
    const int maxChunkSize = 4500; // Google Translate limit per request
    const Duration retryDelay = Duration(seconds: 2);

    // Auto-detect language if set to 'auto'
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
          break; // Success, move to next chunk
        } catch (e) {
          _logger.w('Google Free chunk $i attempt $attempt failed: $e');
          if (attempt < maxRetries) {
            await Future.delayed(retryDelay * attempt); // Exponential backoff
          } else {
            // All retries failed for this chunk, use original text
            _logger.e('Google Free chunk $i failed after $maxRetries attempts');
            translated = chunks[i]; // Keep original as fallback
          }
        }
      }

      translatedChunks.add(translated);
    }

    return translatedChunks.join();
  }

  /// Single Google Translate request using the internal RPC Batchexecute API (Calibre Method)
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
      // 1. Construct the inner payload array
      final innerArray = [
        [text, sourceCode, targetCode, true],
        [1], // [1] preserves basic formatting
      ];
      final innerJson = jsonEncode(innerArray);

      // 2. Construct the outer Batchexecute envelope
      final outerArray = [
        [
          ["MkEWBc", innerJson, null, "generic"],
        ],
      ];
      final outerJson = jsonEncode(outerArray);

      // 3. Send the request as form URL-encoded
      final response = await client.post(
        'https://translate.google.com/_/TranslateWebserverUi/data/batchexecute',
        data: 'f.req=${Uri.encodeComponent(outerJson)}',
        options: Options(
          headers: {
            'Content-Type': 'application/x-www-form-urlencoded;charset=utf-8',
            'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36',
            'Accept': '*/*',
          },
        ),
      );

      // 4. Clean the anti-hijacking prefix )]}'
      final rawData = response.data.toString();
      final cleanData = rawData.replaceFirst(RegExp(r"^\)\]\}'\s*"), '');

      // 5. Parse the deeply nested JSON response
      final parsedOuter = jsonDecode(cleanData) as List;
      final innerPayloadString = parsedOuter[0][2] as String;
      final parsedInner = jsonDecode(innerPayloadString) as List;

      // 6. Extract the translated segments robustly
      final buffer = StringBuffer();

      try {
        final segments = parsedInner[1][0][0][5] as List;
        for (final segment in segments) {
          if (segment != null && segment is List && segment.isNotEmpty) {
            buffer.write(segment[0].toString());
          }
        }
      } catch (e) {
        // Fallback for extremely short texts or alternative JSON structures
        buffer.write(parsedInner[1][0][0][0].toString());
      }

      return buffer.toString().trim();
    } catch (e) {
      _logger.e('Google RPC Batchexecute Error: $e');
      throw Exception(
        'Failed to parse Google RPC response. Engine structure may have changed.',
      );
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
        // Paragraph itself is too large, split by sentences
        if (currentChunk.isNotEmpty) {
          chunks.add(currentChunk.trim());
          currentChunk = '';
        }
        final sentences = _splitBySentences(paragraph, maxChunkSize);
        chunks.addAll(sentences);
      } else if (currentChunk.length + paragraph.length + 2 > maxChunkSize) {
        // Adding this paragraph would exceed limit
        if (currentChunk.isNotEmpty) {
          chunks.add(currentChunk.trim());
        }
        currentChunk = paragraph;
      } else {
        // Safe to add
        if (currentChunk.isNotEmpty) {
          currentChunk += '\n\n$paragraph';
        } else {
          currentChunk = paragraph;
        }
      }
    }

    if (currentChunk.isNotEmpty) {
      chunks.add(currentChunk.trim());
    }

    return chunks.isEmpty ? [text] : chunks;
  }

  /// Split a large paragraph by sentences
  List<String> _splitBySentences(String text, int maxChunkSize) {
    final sentences = <String>[];
    final regex = RegExp(r'(?<=[.!?])\s+');
    final parts = text.split(regex);

    String current = '';
    for (final part in parts) {
      if (current.length + part.length + 1 > maxChunkSize) {
        if (current.isNotEmpty) sentences.add(current.trim());
        current = part;
      } else {
        current = current.isEmpty ? part : '$current $part';
      }
    }
    if (current.isNotEmpty) sentences.add(current.trim());

    return sentences.isEmpty ? [text] : sentences;
  }

  /// Map language names to Google Translate language codes
  String _mapLanguageToGoogleCode(String lang) {
    final Map<String, String> languageMap = {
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
      'Catalan': 'ca',
      'Filipino': 'tl',
      'Malay': 'ms',
      'Swahili': 'sw',
      'Auto': 'auto',
    };

    return languageMap[lang] ?? lang.toLowerCase();
  }

  @override
  Future<String> stream({
    required String prompt,
    required AiProvider provider,
    String? systemPrompt,
    double? temperature,
    int? maxTokens,
  }) async {
    // TODO: implement streaming
    return '';
  }

  @override
  Future<List<String>> availableModels(AiProvider provider) async {
    return fetchModels(provider);
  }

  @override
  String defaultEndpoint(ProviderType type) {
    switch (type) {
      case ProviderType.openai:
        return 'https://api.openai.com/v1';
      case ProviderType.gemini:
        return 'https://generativelanguage.googleapis.com';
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
      case ProviderType.custom:
        return '';
    }
  }

  ApiClient _buildClient(AiProvider provider) {
    String baseUrl;
    if (provider.type == ProviderType.custom) {
      baseUrl = provider.baseUrl;
      // Normalize baseUrl: remove trailing slashes
      baseUrl = baseUrl.replaceAll(RegExp(r'/+$'), '');
      _logger.d('Custom Provider Base URL: $baseUrl');
    } else {
      baseUrl = defaultEndpoint(provider.type);
      _logger.d('Official Provider Base URL: $baseUrl');
    }

    final client = ApiClient(baseUrl: baseUrl);
    if (provider.apiKey.isNotEmpty) {
      client.setAuthToken(provider.apiKey);
    }

    // Add OpenRouter-specific headers
    if (provider.type == ProviderType.openrouter ||
        (provider.type == ProviderType.custom &&
            baseUrl.contains('openrouter.ai'))) {
      client.setHeaders({
        'HTTP-Referer': 'https://holkimanyus.app',
        'X-Title': 'Holkimanyus',
      });
      _logger.d('Added OpenRouter headers');
    }

    _logger.d('Final Base URL: ${client.dio.options.baseUrl}');
    _logger.d('Headers: ${client.dio.options.headers}');
    return client;
  }
}
