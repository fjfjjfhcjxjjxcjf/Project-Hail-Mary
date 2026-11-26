import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:logger/logger.dart';

import '../../domain/entities/ai_provider.dart';
import '../../../../core/errors/app_failure.dart';
import '../../../../core/errors/error_handler.dart';
import '../../../../core/network/api_client.dart';
import '../../../../core/network/response_parser.dart';
import '../../../../core/debug/debug_log.dart';
import '../../domain/services/ai_provider_interface.dart';
import '../../domain/services/profile_engine.dart';
import '../../domain/services/prompt_template_engine.dart';

/// Default base URLs for each built-in provider type.
/// Used as a fallback when a provider has no baseUrl set.
final Map<ProviderType, String> kDefaultBaseUrls = {
  ProviderType.openai: 'https://api.openai.com/v1',
  ProviderType.gemini: 'https://generativelanguage.googleapis.com/v1beta/openai',
  ProviderType.openrouter: 'https://openrouter.ai/api/v1',
  ProviderType.deepseek: 'https://api.deepseek.com/v1',
  ProviderType.claude: 'https://api.anthropic.com/v1',
  ProviderType.ollama: 'http://localhost:11434/v1',
  ProviderType.lmStudio: 'http://localhost:1234/v1',
  ProviderType.googleAI: 'https://generativelanguage.googleapis.com/v1beta/openai',
  ProviderType.googleFree: 'https://translate.googleapis.com',
  ProviderType.libreTranslate: 'https://libretranslate.com',
  ProviderType.custom: 'https://openrouter.ai/api/v1',
};

/// The test prompt + system message sent during real connection testing.
const _kTestSystemPrompt =
    'You are a helpful assistant. Respond with exactly one short Persian word: سلام';

const _kTestUserPrompt = 'Hello, friend.';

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

  bool _isGoogleProvider(AiProvider provider) {
    return provider.type == ProviderType.gemini ||
        provider.type == ProviderType.googleAI ||
        provider.baseUrl.contains('generativelanguage.googleapis.com');
  }

  bool _isGoogleOpenAiCompat(AiProvider provider) {
    final clean = provider.baseUrl.trim().replaceAll(RegExp(r'/+$'), '');
    if (clean.isEmpty) {
      final defaultUrl = kDefaultBaseUrls[provider.type] ?? '';
      final cleanDef = defaultUrl.replaceAll(RegExp(r'/+$'), '');
      return cleanDef.endsWith('/v1beta/openai') || cleanDef.endsWith('/openai');
    }
    return clean.endsWith('/v1beta/openai') || clean.endsWith('/openai');
  }

  @override
  Future<List<String>> fetchModels(AiProvider provider) async {
    // Google Free doesn't have models to fetch
    if (provider.type == ProviderType.googleFree) {
      return [];
    }

    if (_isGoogleProvider(provider)) {
      final apiKey = provider.apiKey.trim();
      final isOpenAi = _isGoogleOpenAiCompat(provider);
      final String getUrl;
      final Map<String, dynamic> headers;

      if (isOpenAi) {
        final rawBase = provider.baseUrl.trim().isNotEmpty
            ? provider.baseUrl.trim()
            : (kDefaultBaseUrls[provider.type] ?? 'https://generativelanguage.googleapis.com/v1beta/openai');
        final cleanBase = rawBase.replaceAll(RegExp(r'/+$'), '');
        getUrl = '$cleanBase/models';
        headers = {
          if (apiKey.isNotEmpty) 'Authorization': 'Bearer $apiKey',
        };
      } else {
        getUrl = 'https://generativelanguage.googleapis.com/v1beta/models?key=$apiKey';
        headers = {'Content-Type': 'application/json'};
      }

      final dio = Dio(
        BaseOptions(
          connectTimeout: const Duration(seconds: 15),
          receiveTimeout: const Duration(seconds: 15),
          headers: headers,
        ),
      );

      try {
        final response = await dio.get(getUrl);
        final data = ResponseParser.asMap(response.data);
        if (data == null) return [];

        if (data.containsKey('models')) {
          final list = data['models'] as List? ?? [];
          final models = <String>[];
          for (final item in list) {
            if (item is Map) {
              final name = (item['name']?.toString() ?? '').replaceFirst(RegExp(r'^models/'), '');
              final methods = (item['supportedGenerationMethods'] as List?)?.map((e) => e.toString()).toList() ?? [];
              if (methods.isEmpty || methods.contains('generateContent')) {
                if (name.isNotEmpty && !name.contains('embedding') && !name.contains('aqa') && !name.contains('imagen')) {
                  models.add(name);
                }
              }
            }
          }
          models.removeWhere((m) => m.contains('gemini-3.8'));
          const preferredGemini = [
            'gemini-2.5-flash',
            'gemini-2.0-flash',
            'gemini-1.5-flash',
            'gemini-1.5-pro',
            'gemini-2.0-flash-lite',
            'gemma-3-27b-it',
          ];
          final top = <String>[];
          for (final p in preferredGemini) {
            if (models.remove(p)) {
              top.add(p);
            }
          }
          models.sort();
          return [...top, ...models];
        }

        if (data.containsKey('data')) {
          final list = data['data'] as List? ?? [];
          final models = list
              .map((m) => m is Map ? (m['id'] as String? ?? '') : m.toString())
              .where((s) => s.isNotEmpty)
              .map((s) => s.replaceFirst(RegExp(r'^models/'), ''))
              .toList();
          models.removeWhere((m) => m.contains('gemini-3.8'));
          const preferredGemini = [
            'gemini-2.5-flash',
            'gemini-2.0-flash',
            'gemini-1.5-flash',
            'gemini-1.5-pro',
            'gemini-2.0-flash-lite',
            'gemma-3-27b-it',
          ];
          final top = <String>[];
          for (final p in preferredGemini) {
            if (models.remove(p)) {
              top.add(p);
            }
          }
          models.sort();
          return [...top, ...models];
        }

        return [];
      } on DioException catch (e) {
        _logger.e('Fetch Google models error: ${e.message}');
        throw mapDioException(e);
      } finally {
        dio.close();
      }
    }

    final client = _buildClient(provider);
    try {
      String endpoint;
      switch (provider.type) {
        case ProviderType.ollama:
        case ProviderType.lmStudio:
          endpoint = '/api/tags';
          break;
        default:
          // OpenAI, OpenRouter, DeepSeek, Custom, etc.
          endpoint = '/models';
      }

      final response = await client.get<Map<String, dynamic>>(endpoint);
      final data = ResponseParser.asMap(response.data);
      if (data == null) return [];

      // Parse models based on provider type
      if (provider.type == ProviderType.ollama ||
          provider.type == ProviderType.lmStudio) {
        final models = data['models'] as List? ?? [];
        return models
            .map((m) => m is Map ? (m['name'] as String? ?? '') : m.toString())
            .where((s) => s.isNotEmpty)
            .toList();
      }

      // OpenAI-compatible
      final list = data['data'] as List? ?? [];
      final models = list
          .map((m) => m is Map ? (m['id'] as String? ?? '') : '')
          .where((s) => s.isNotEmpty)
          .toList();

      if (provider.type == ProviderType.openrouter) {
        const preferredFree = [
          'google/gemma-3-27b-it:free',
          'deepseek/deepseek-chat-v3-0324:free',
          'meta-llama/llama-3.3-70b-instruct:free',
          'qwen/qwen-2.5-72b-instruct:free',
          'openrouter/free',
          'mistralai/mistral-small-3.1-24b-instruct:free',
        ];
        final top = <String>[];
        for (final p in preferredFree) {
          if (models.remove(p)) {
            top.add(p);
          }
        }
        bool isTinyOrEmbedId(String id) {
          final l = id.toLowerCase();
          return l.contains('embed') ||
              RegExp(r'(?:^|[^0-9])(0\.5b|0\.6b|1b|1\.2b|1\.5b|1\.7b|2b|3b|4b)(?:[^a-z0-9]|$)').hasMatch(l) ||
              l.contains('nano') ||
              l.contains('micro');
        }
        final capable = models.where((m) => !isTinyOrEmbedId(m)).toList()..sort();
        final tiny = models.where(isTinyOrEmbedId).toList()..sort();
        return [...top, ...capable, ...tiny];
      }

      models.sort();
      return models;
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

  /// Resolves the effective base URL for a provider.
  /// Falls back to the default endpoint if baseUrl is empty or missing.
  String _resolveBaseUrl(AiProvider provider) {
    if (provider.type == ProviderType.custom) {
      if (provider.baseUrl.isNotEmpty) return provider.baseUrl;
      // Custom provider with no URL — use a safe default so it doesn't crash
      return 'https://openrouter.ai/api/v1';
    }
    // For built-in types, use the default endpoint (or override if set)
    final resolved = provider.baseUrl.isNotEmpty
        ? provider.baseUrl
        : kDefaultBaseUrls[provider.type] ?? '';
    return resolved;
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
            modelUsed: 'gtx',
          );
        } finally {
          client.close();
        }
      }

      // Google Gemini & Google AI Studio direct API handling
      if (_isGoogleProvider(provider)) {
        var model = provider.selectedModel.trim().isNotEmpty
            ? provider.selectedModel.trim()
            : 'gemini-2.5-flash';
        if (model.contains('gemini-3.8')) {
          model = 'gemini-2.5-flash';
        }
        final cleanModel = model.startsWith('models/')
            ? model.substring('models/'.length)
            : model;
        final apiKey = provider.apiKey.trim();
        final isOpenAi = _isGoogleOpenAiCompat(provider);

        final String postUrl;
        final Map<String, dynamic> requestHeaders;
        final dynamic requestBody;

        if (isOpenAi) {
          // OpenAI-compatible endpoint: "$baseUrl/chat/completions" (cleanly joined without double slashes)
          final rawBase = provider.baseUrl.trim().isNotEmpty
              ? provider.baseUrl.trim()
              : (kDefaultBaseUrls[provider.type] ?? 'https://generativelanguage.googleapis.com/v1beta/openai');
          final cleanBase = rawBase.replaceAll(RegExp(r'/+$'), '');
          postUrl = '$cleanBase/chat/completions';
          requestHeaders = {
            'Authorization': 'Bearer $apiKey',
            'Content-Type': 'application/json',
          };
          requestBody = {
            'model': cleanModel,
            'messages': [
              {'role': 'system', 'content': _kTestSystemPrompt},
              {'role': 'user', 'content': _kTestUserPrompt},
            ],
            'temperature': 0.3,
          };
        } else {
          // Native endpoint: https://generativelanguage.googleapis.com/v1beta/models/$model:generateContent?key=$apiKey
          postUrl =
              'https://generativelanguage.googleapis.com/v1beta/models/$cleanModel:generateContent?key=$apiKey';
          requestHeaders = {
            'Content-Type': 'application/json',
          };
          requestBody = {
            'contents': [
              {
                'parts': [
                  {'text': 'Hello, friend.'}
                ]
              }
            ]
          };
        }

        dlog('TEST', 'POST $postUrl');
        dlog('TEST', '  model: $cleanModel (isNative: ${!isOpenAi})');

        final dio = Dio(
          BaseOptions(
            connectTimeout: const Duration(seconds: 15),
            receiveTimeout: const Duration(seconds: 20),
            sendTimeout: const Duration(seconds: 15),
            headers: requestHeaders,
          ),
        );

        try {
          final response = await dio.post(
            postUrl,
            data: requestBody,
          );

          stopwatch.stop();

          final statusCode = response.statusCode ?? 0;
          final success = statusCode >= 200 && statusCode < 300;

          String sampleText = '';
          String? serverMessage;

          final map = ResponseParser.asMap(response.data);
          if (map != null) {
            try {
              sampleText = ResponseParser.extractContent(map);
            } catch (e) {
              serverMessage = ResponseParser.extractErrorMessage(response.data) ?? e.toString();
            }
          }

          if (success) {
            return TestConnectionResult(
              success: true,
              statusCode: statusCode,
              errorMessage: '',
              responseTime: stopwatch.elapsedMilliseconds,
              providerType: provider.type.name,
              sampleText: sampleText,
              modelUsed: cleanModel,
            );
          } else {
            final errMsg = serverMessage ??
                ResponseParser.extractErrorMessage(response.data) ??
                'HTTP $statusCode';
            return TestConnectionResult(
              success: false,
              statusCode: statusCode,
              errorMessage: errMsg,
              responseTime: stopwatch.elapsedMilliseconds,
              providerType: provider.type.name,
              sampleText: '',
              modelUsed: cleanModel,
            );
          }
        } finally {
          dio.close();
        }
      }

      // For all other providers, do a REAL end-to-end chat completion test
      final client = _buildClient(provider);
      final endpoint = _chatEndpoint(provider);

      // Build a real chat request: translate "Hello, friend." into Persian
      final requestBody = _buildChatRequest(
        provider: provider,
        systemPrompt: _kTestSystemPrompt,
        userContent: _kTestUserPrompt,
        stream: false,
      );

      dlog('TEST', 'POST ${provider.baseUrl ?? kDefaultBaseUrls[provider.type] ?? ''}$endpoint');
      dlog('TEST', '  model: ${provider.selectedModel}');

      final response = await client.post<Map<String, dynamic>>(
        endpoint,
        data: requestBody,
        options: Options(
          receiveTimeout: const Duration(seconds: 15),
          sendTimeout: const Duration(seconds: 15),
        ),
      ).timeout(const Duration(seconds: 20));

      stopwatch.stop();

      final statusCode = response.statusCode ?? 0;
      final success = statusCode >= 200 && statusCode < 300;

      // Safely extract sample translation from the response
      String sampleText = '';
      String? serverMessage;

      final map = ResponseParser.asMap(response.data);
      if (map != null) {
        try {
          sampleText = ResponseParser.extractContent(map);
        } catch (e) {
          // Could be an error response or empty choices
          serverMessage = ResponseParser.extractErrorMessage(response.data);
          if (serverMessage == null) {
            final err = map['error'];
            if (err is Map) {
              serverMessage = err['message']?.toString() ??
                  err['detail']?.toString() ??
                  err.toString();
            } else if (err is String) {
              serverMessage = err;
            }
          }
        }
      }

      if (success) {
        return TestConnectionResult(
          success: true,
          statusCode: statusCode,
          errorMessage: '',
          responseTime: stopwatch.elapsedMilliseconds,
          providerType: provider.type.name,
          sampleText: sampleText,
          modelUsed: provider.selectedModel,
        );
      } else {
        final errMsg = serverMessage ??
            ResponseParser.extractErrorMessage(response.data) ??
            'HTTP $statusCode';
        return TestConnectionResult(
          success: false,
          statusCode: statusCode,
          errorMessage: errMsg,
          responseTime: stopwatch.elapsedMilliseconds,
          providerType: provider.type.name,
          sampleText: '',
          modelUsed: provider.selectedModel,
        );
      }
    } on DioException catch (e) {
      stopwatch.stop();
      return TestConnectionResult(
        success: false,
        statusCode: e.response?.statusCode ?? 0,
        errorMessage:
            ResponseParser.extractErrorMessage(e.response?.data) ??
            e.message ??
            'Network error',
        responseTime: stopwatch.elapsedMilliseconds,
        providerType: provider.type.name,
        sampleText: '',
        modelUsed: provider.selectedModel,
      );
    } catch (e) {
      stopwatch.stop();
      return TestConnectionResult(
        success: false,
        statusCode: 0,
        errorMessage: e.toString(),
        responseTime: stopwatch.elapsedMilliseconds,
        providerType: provider.type.name,
        modelUsed: provider.selectedModel,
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

    // Direct Google Gemini & Google AI Studio handling
    if (_isGoogleProvider(provider)) {
      final model = provider.selectedModel.trim().isNotEmpty
          ? provider.selectedModel.trim()
          : 'gemini-1.5-flash';
      final cleanModel = model.startsWith('models/')
          ? model.substring('models/'.length)
          : model;
      final apiKey = provider.apiKey.trim();
      final isOpenAi = _isGoogleOpenAiCompat(provider);

      final String postUrl;
      final Map<String, dynamic> requestHeaders;
      final dynamic requestBody;

      if (isOpenAi) {
        final rawBase = provider.baseUrl.trim().isNotEmpty
            ? provider.baseUrl.trim()
            : (kDefaultBaseUrls[provider.type] ?? 'https://generativelanguage.googleapis.com/v1beta/openai');
        final cleanBase = rawBase.replaceAll(RegExp(r'/+$'), '');
        postUrl = '$cleanBase/chat/completions';
        requestHeaders = {
          'Authorization': 'Bearer $apiKey',
          'Content-Type': 'application/json',
        };
        requestBody = {
          'model': cleanModel,
          'messages': [
            {'role': 'system', 'content': systemPrompt},
            {'role': 'user', 'content': text},
          ],
          'temperature': temperature ?? (profile?.defaultTemperature ?? 0.3),
          'max_tokens': maxTokens ?? 4096,
        };
      } else {
        postUrl =
            'https://generativelanguage.googleapis.com/v1beta/models/$cleanModel:generateContent?key=$apiKey';
        requestHeaders = {
          'Content-Type': 'application/json',
        };
        requestBody = {
          if (systemPrompt.isNotEmpty)
            'systemInstruction': {
              'parts': [
                {'text': systemPrompt}
              ]
            },
          'contents': [
            {
              'parts': [
                {'text': text}
              ]
            }
          ],
          'generationConfig': {
            'temperature': temperature ?? (profile?.defaultTemperature ?? 0.3),
            'maxOutputTokens': maxTokens ?? 4096,
          }
        };
      }

      for (int attempt = 1; attempt <= maxRetries; attempt++) {
        final dio = Dio(
          BaseOptions(
            connectTimeout: const Duration(seconds: 30),
            receiveTimeout: const Duration(minutes: 2),
            sendTimeout: const Duration(seconds: 30),
            headers: requestHeaders,
          ),
        );
        try {
          final response = await dio.post(
            postUrl,
            data: requestBody,
          );
          final data = ResponseParser.asMap(response.data);
          if (data == null) throw Exception('Empty response from Google API');
          return ResponseParser.extractContent(data);
        } on DioException catch (e) {
          final statusCode = e.response?.statusCode;
          if ((statusCode == 429 || (statusCode != null && statusCode >= 500)) &&
              attempt < maxRetries) {
            _logger.w('Google API error $statusCode encountered. Retrying in ${delay.inSeconds}s (Attempt $attempt/$maxRetries)...');
            await Future.delayed(delay);
            delay *= 2;
            continue;
          }
          final errorMsg = ResponseParser.extractErrorMessage(e.response?.data) ?? e.message ?? 'Google API error';
          _logger.e('Google translate error: $errorMsg');
          throw AppFailure.translation(message: errorMsg);
        } finally {
          dio.close();
        }
      }
    }

    for (int attempt = 1; attempt <= maxRetries; attempt++) {
      final client = _buildClient(provider);
      try {
        final response = await client.post<Map<String, dynamic>>(
          _chatEndpoint(provider),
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

        final data = ResponseParser.asMap(response.data);
        if (data == null) throw Exception('Empty response');

        // Safely extract content from choices
        final content = ResponseParser.extractContent(data);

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
    return kDefaultBaseUrls[type] ?? '';
  }

  ApiClient _buildClient(AiProvider provider) {
    final baseUrl = _resolveBaseUrl(provider);
    // Normalize baseUrl: remove trailing slashes
    final normalizedBaseUrl = baseUrl.replaceAll(RegExp(r'/+$'), '');
    _logger.d('Resolved Base URL: $normalizedBaseUrl');

    final client = ApiClient(baseUrl: normalizedBaseUrl);
    if (provider.apiKey.isNotEmpty) {
      client.setAuthToken(provider.apiKey);
    }

    // Add OpenRouter-specific headers
    if (provider.type == ProviderType.openrouter ||
        (provider.type == ProviderType.custom &&
            normalizedBaseUrl.contains('openrouter.ai'))) {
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

  /// Returns the chat completions endpoint for this provider type.
  String _chatEndpoint(AiProvider provider) {
    switch (provider.type) {
      case ProviderType.gemini:
        return '/chat/completions';
      case ProviderType.claude:
        return '/messages';
      case ProviderType.googleAI:
        // Google AI Studio uses OpenAI-compatible endpoint
        return '/chat/completions';
      case ProviderType.googleFree:
        return '/chat/completions';
      default:
        // OpenAI, OpenRouter, DeepSeek, Custom, etc.
        return '/chat/completions';
    }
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
}
