import '../entities/ai_provider.dart';

abstract class AIProviderInterface {
  Future<String> translate({
    required String text,
    required String sourceLang,
    required String targetLang,
    required AiProvider provider,
    String? glossaryId,
    double? temperature,
    int? maxTokens,
  });

  Future<String> stream({
    required String prompt,
    required AiProvider provider,
    String? systemPrompt,
    double? temperature,
    int? maxTokens,
  });

  Future<TestConnectionResult> testConnection(AiProvider provider);

  Future<List<String>> availableModels(AiProvider provider);

  String defaultEndpoint(ProviderType type);
}

class TestConnectionResult {
  final bool success;
  final int statusCode;
  final String errorMessage;
  final int responseTime;
  final String providerType;
  final String sampleText;
  final String modelUsed;

  TestConnectionResult({
    required this.success,
    required this.statusCode,
    required this.errorMessage,
    required this.responseTime,
    required this.providerType,
    this.sampleText = '',
    this.modelUsed = '',
  });
}
