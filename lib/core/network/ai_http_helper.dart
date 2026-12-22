import 'package:dio/dio.dart';

import '../../features/translation/domain/entities/ai_provider.dart';
import 'response_parser.dart';

/// Shared provider base URLs matching ProviderManagementScreen and ProviderDataSource.
const Map<ProviderType, String> kSharedProviderBaseUrls = {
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

/// Fast non-reasoning free models on OpenRouter used when openrouter/free stalls or fails.
const List<String> kOpenRouterFastFallbackModels = [
  'google/gemma-3-27b-it:free',
  'meta-llama/llama-3.3-70b-instruct:free',
  'deepseek/deepseek-chat-v3-0324:free',
];

/// Unified HTTP helper shared between ProviderDataSource (Test Key) and
/// TranslationDataSource (Document/Batch Translation) so endpoint resolution,
/// headers, client configuration, timeouts, and payloads behave identically.
class AiHttpHelper {
  AiHttpHelper._();

  static String normalizeBaseUrl(AiProvider provider) {
    final raw = provider.baseUrl.trim();
    var resolved = raw.isNotEmpty
        ? raw
        : (kSharedProviderBaseUrls[provider.type] ?? 'https://openrouter.ai/api/v1');

    // Strip trailing slashes and accidentally pasted endpoint suffixes.
    resolved = resolved.replaceAll(RegExp(r'/+$'), '');
    for (final suffix in ['/chat/completions', '/completions', '/messages', '/models']) {
      if (resolved.toLowerCase().endsWith(suffix)) {
        resolved = resolved.substring(0, resolved.length - suffix.length);
        resolved = resolved.replaceAll(RegExp(r'/+$'), '');
      }
    }

    // Collapse accidental duplicate /v1/v1 segments in path.
    resolved = resolved.replaceAll(RegExp(r'/v1/v1(?=/|$)'), '/v1');
    return resolved;
  }

  static bool isGoogleEndpoint(AiProvider provider, String cleanBaseUrl) {
    final explicitCustomHost =
        cleanBaseUrl.isNotEmpty && !cleanBaseUrl.contains('generativelanguage.googleapis.com');
    if (explicitCustomHost &&
        provider.type != ProviderType.gemini &&
        provider.type != ProviderType.googleAI) {
      return false;
    }
    if (cleanBaseUrl.contains('generativelanguage.googleapis.com')) {
      return true;
    }
    return cleanBaseUrl.isEmpty &&
        (provider.type == ProviderType.gemini || provider.type == ProviderType.googleAI);
  }

  static bool isGoogleNative(AiProvider provider, String cleanBaseUrl) {
    if (cleanBaseUrl.isNotEmpty && !cleanBaseUrl.contains('generativelanguage.googleapis.com')) {
      return false;
    }
    final isGoogle = provider.type == ProviderType.gemini ||
        provider.type == ProviderType.googleAI ||
        cleanBaseUrl.contains('generativelanguage.googleapis.com');
    if (!isGoogle) return false;
    final effective = cleanBaseUrl.isNotEmpty
        ? cleanBaseUrl
        : (kSharedProviderBaseUrls[provider.type] ?? '');
    return !effective.endsWith('/v1beta/openai') && !effective.endsWith('/openai');
  }

  static String chatEndpointPath(AiProvider provider) {
    switch (provider.type) {
      case ProviderType.claude:
        return '/messages';
      default:
        return '/chat/completions';
    }
  }

  static String resolvePostUrl(AiProvider provider) {
    final cleanBase = normalizeBaseUrl(provider);
    if (isGoogleNative(provider, cleanBase)) {
      var model = provider.selectedModel.trim().isNotEmpty
          ? provider.selectedModel.trim()
          : 'gemini-2.5-flash';
      if (model.contains('gemini-3.8')) {
        model = 'gemini-2.5-flash';
      }
      final cleanModel = model.startsWith('models/')
          ? model.substring('models/'.length)
          : model;
      return 'https://generativelanguage.googleapis.com/v1beta/models/$cleanModel:generateContent?key=${provider.apiKey.trim()}';
    }
    final endpoint = chatEndpointPath(provider);
    return cleanBase.isNotEmpty ? '$cleanBase$endpoint' : endpoint;
  }

  static Map<String, String> buildHeaders(AiProvider provider) {
    final cleanBase = normalizeBaseUrl(provider);
    final apiKey = provider.apiKey.trim();
    final isNativeGoogle = isGoogleNative(provider, cleanBase);
    final isOpenRouter = provider.type == ProviderType.openrouter ||
        cleanBase.contains('openrouter.ai');

    final headers = <String, String>{
      'Content-Type': 'application/json',
    };
    if (!isNativeGoogle && apiKey.isNotEmpty) {
      headers['Authorization'] = 'Bearer $apiKey';
    }
    if (!isNativeGoogle && isOpenRouter) {
      headers['HTTP-Referer'] = 'https://holkimanyus.app';
      headers['X-Title'] = 'Holkimanyus';
    }
    return headers;
  }

  static Map<String, dynamic> buildChatPayload({
    required AiProvider provider,
    required String systemPrompt,
    required String userContent,
    required bool stream,
    double temperature = 0.25,
  }) {
    final cleanBase = normalizeBaseUrl(provider);
    if (isGoogleNative(provider, cleanBase)) {
      return {
        if (systemPrompt.trim().isNotEmpty)
          'systemInstruction': {
            'parts': [
              {'text': systemPrompt},
            ],
          },
        'contents': [
          {
            'parts': [
              {'text': userContent},
            ],
          },
        ],
        'generationConfig': {
          'temperature': temperature,
          'thinkingConfig': {'thinkingBudget': 0},
        },
      };
    }

    if (provider.type == ProviderType.claude) {
      return {
        'model': provider.selectedModel.trim(),
        'max_tokens': 4096,
        'system': systemPrompt,
        'messages': [
          {'role': 'user', 'content': userContent},
        ],
        'stream': stream,
      };
    }

    var effectiveModel = provider.selectedModel.trim();
    if (effectiveModel.isEmpty && isGoogleEndpoint(provider, cleanBase)) {
      effectiveModel = 'gemini-2.5-flash';
    } else if (effectiveModel.contains('gemini-3.8')) {
      effectiveModel = 'gemini-2.5-flash';
    }

    return {
      'model': effectiveModel,
      'messages': [
        if (systemPrompt.trim().isNotEmpty)
          {'role': 'system', 'content': systemPrompt},
        {'role': 'user', 'content': userContent},
      ],
      'temperature': temperature,
      'stream': stream,
    };
  }

  /// Creates a clean Dio instance matching testConnection()'s working TLS/HTTP stack
  /// with tight per-attempt timeouts so stalls are surfaced immediately.
  static Dio createDio(
    AiProvider provider, {
    Duration connectTimeout = const Duration(seconds: 10),
    Duration sendTimeout = const Duration(seconds: 10),
    Duration receiveTimeout = const Duration(seconds: 20),
  }) {
    final cleanBase = normalizeBaseUrl(provider);
    final headers = buildHeaders(provider);
    final dio = Dio(
      BaseOptions(
        baseUrl: cleanBase,
        connectTimeout: connectTimeout,
        sendTimeout: sendTimeout,
        receiveTimeout: receiveTimeout,
        headers: headers,
      ),
    );
    // Guarantee Authorization header is never dropped on redirects/merges.
    final auth = headers['Authorization'];
    if (auth != null && auth.isNotEmpty) {
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            options.headers.putIfAbsent('Authorization', () => auth);
            handler.next(options);
          },
        ),
      );
    }
    return dio;
  }

  /// Compact host/path description for live debug console (no API key query params).
  static String describePostTarget(String postUrl) {
    final uri = Uri.tryParse(postUrl);
    if (uri == null || uri.host.isEmpty) return postUrl;
    return '${uri.host}${uri.path}';
  }

  /// Extracts a concise single-line HTTP/server/timeout error message for debug logs.
  static String formatErrorSummary(Object error) {
    if (error is DioException) {
      if (error.type == DioExceptionType.cancel) {
        return 'Cancelled';
      }
      final code = error.response?.statusCode;
      final serverMsg = ResponseParser.extractErrorMessage(error.response?.data);
      final rawText = serverMsg ?? error.message ?? error.type.name;
      final clean = rawText.replaceAll(RegExp(r'\s+'), ' ').trim();
      final clipped = clean.length > 140 ? '${clean.substring(0, 140)}...' : clean;
      if (code != null) {
        return 'HTTP $code -> $clipped';
      }
      return '${error.type.name} -> $clipped';
    }
    final clean = error.toString().replaceAll(RegExp(r'\s+'), ' ').trim();
    return clean.length > 140 ? '${clean.substring(0, 140)}...' : clean;
  }
}
