import 'package:dio/dio.dart';
import 'package:logger/logger.dart';
import '../../domain/entities/ai_provider.dart';
import '../../../../core/errors/error_handler.dart';
import '../../../../core/network/api_client.dart';
import '../../domain/services/ai_provider_interface.dart';

abstract class ProviderDataSource {
  Future<List<String>> fetchModels(AiProvider provider);
  Future<bool> validateApiKey(AiProvider provider);
  Future<TestConnectionResult> testConnection(AiProvider provider);
}



class ProviderDataSourceImpl implements ProviderDataSource, AIProviderInterface {
  final Logger _logger = Logger(printer: PrettyPrinter(methodCount: 0));

  @override
  Future<List<String>> fetchModels(AiProvider provider) async {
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
      if (provider.type == ProviderType.ollama || provider.type == ProviderType.lmStudio) {
        final models = data['models'] as List? ?? [];
        return models.map((m) => m['name'] as String).toList();
      }

      if (provider.type == ProviderType.gemini) {
        final models = data['models'] as List? ?? [];
        return models.map((m) => (m['name'] as String).replaceAll('models/', '')).toList();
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
      final client = _buildClient(provider);
      final response = await client.get<Map<String, dynamic>>('/models');
      stopwatch.stop();

      final statusCode = response.statusCode ?? 0;
      final success = statusCode >= 200 && statusCode < 300;

      return TestConnectionResult(
        success: success,
        statusCode: statusCode,
        errorMessage: success ? '' : response.data?['error']?['message'] ?? 'Unknown error',
        responseTime: stopwatch.elapsedMilliseconds,
        providerType: provider.type.name,
      );
    } on DioException catch (e) {
      stopwatch.stop();
      return TestConnectionResult(
        success: false,
        statusCode: e.response?.statusCode ?? 0,
        errorMessage: e.response?.data?['error']?['message'] ?? e.message ?? 'Network error',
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
    String? glossaryId,
    double? temperature,
    int? maxTokens,
  }) async {
    final client = _buildClient(provider);
    try {
      final response = await client.post<Map<String, dynamic>>('/chat/completions', data: {
        'model': provider.selectedModel,
        'messages': [
          {
            'role': 'system',
            'content': 'Translate from $sourceLang to $targetLang. Preserve formatting and tone.',
          },
          {
            'role': 'user',
            'content': text,
          },
        ],
        'temperature': temperature ?? 0.7,
        'max_tokens': maxTokens ?? 4096,
      });

      final data = response.data;
      if (data == null) throw Exception('Empty response');

      final choices = data['choices'] as List? ?? [];
      if (choices.isEmpty) throw Exception('No choices in response');

      final message = choices[0]['message'];
      if (message is! Map) throw Exception('Invalid message format');

      final content = message['content'] as String? ?? '';
      return content;
    } on DioException catch (e) {
      _logger.e('Translate error: ${e.message}');
      throw mapDioException(e);
    } finally {
      client.dispose();
    }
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
    if (provider.type == ProviderType.openrouter || (provider.type == ProviderType.custom && baseUrl.contains('openrouter.ai'))) {
      client.setHeaders({
        'HTTP-Referer': 'https://doclingo.app',
        'X-Title': 'DocLingo',
      });
      _logger.d('Added OpenRouter headers');
    }

    _logger.d('Final Base URL: ${client.dio.options.baseUrl}');
    _logger.d('Headers: ${client.dio.options.headers}');
    return client;
  }
}