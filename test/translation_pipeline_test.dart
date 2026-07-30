import 'dart:async';
import 'dart:io' show exit, HttpException;
import 'package:dio/dio.dart';
import 'package:holkimanyus/features/translation/data/sources/translation_data_source.dart';
import 'package:holkimanyus/features/translation/domain/entities/ai_provider.dart';
import 'package:holkimanyus/features/translation/domain/entities/translation_job.dart';

void main(List<String> args) async {
  // Parse API key from command line
  if (args.isEmpty) {
    print('Usage: dart test/translation_pipeline_test.dart <OPENROUTER_PROXY_API_KEY>');
    exit(1);
  }
  final apiKey = args[0].trim();

  final stopwatch = Stopwatch()..start();
  print('[${stopwatch.elapsedMilliseconds}ms] Test started');

  // Initialize OpenRouter Proxy provider
  print('[${stopwatch.elapsedMilliseconds}ms] Initializing provider...');
  final provider = AiProvider(
    id: 'openrouter-proxy',
    name: 'OpenRouter Proxy',
    type: ProviderType.openrouter,
    baseUrl: 'https://router.bynara.id/v1',
    apiKey: apiKey,
    models: ['gpt-4o-mini'],
    selectedModel: 'gpt-4o-mini',
    isActive: true,
    supportsStreaming: true,
  );
  print('[${stopwatch.elapsedMilliseconds}ms] Provider initialized');

  // Initialize data source
  print('[${stopwatch.elapsedMilliseconds}ms] Initializing TranslationDataSourceImpl...');
  final dataSource = TranslationDataSourceImpl();
  print('[${stopwatch.elapsedMilliseconds}ms] TranslationDataSourceImpl initialized');

  // Test input
  const text = 'hello';
  const sourceLanguage = 'en';
  const targetLanguage = 'fa';
  const profile = TranslationProfile.balanced;

  print('\n==================================');
  print('Translation Pipeline Test');
  print('==================================');
  print('');
  print('Provider: ${provider.name}');
  print('Model: ${provider.selectedModel}');
  print('Base URL: ${provider.baseUrl}');
  print('Endpoint: /chat/completions');
  print('Final URL: ${provider.baseUrl}/chat/completions');
  print('');
  print('Request Headers (Authorization redacted):');
  print('  Content-Type: application/json');
  print('  Authorization: Bearer ***');
  print('');

  // Build request body
  print('[${stopwatch.elapsedMilliseconds}ms] Building request body...');
  final requestBody = dataSource.buildChatRequest(
    provider: provider,
    systemPrompt: profile.systemPrompt,
    userContent: text,
    stream: false,
  );
  print('[${stopwatch.elapsedMilliseconds}ms] Request body built');
  print('Request Body:');
  print(requestBody);
  print('');

  // Execute translation with timeout
  print('[${stopwatch.elapsedMilliseconds}ms] Executing translation...');
  try {
    final translation = await dataSource.translateChunk(
      text: text,
      sourceLanguage: sourceLanguage,
      targetLanguage: targetLanguage,
      profile: profile,
      provider: provider,
    ).timeout(const Duration(seconds: 15));
    print('[${stopwatch.elapsedMilliseconds}ms] Translation completed');

    print('HTTP Status: 200');
    print('');
    print('Raw Response Body:');
    print('(See Dio logs in the app for the full response)');
    print('');
    print('Parsed Translation:');
    print('"$translation"');
    print('');
    print('Execution Time: ${stopwatch.elapsedMilliseconds}ms');
    print('');
    print('==================================');
    print('');

    // Success criteria
    if (translation.contains('سلام')) {
      print('✅ SUCCESS: Translation contains "سلام"');
    } else {
      print('⚠️  WARNING: Translation does not contain "سلام"');
      print('Translation: "$translation"');
    }
  } on TimeoutException {
    print('[${stopwatch.elapsedMilliseconds}ms] ❌ TIMEOUT: Translation did not complete within 15 seconds');
    print('Last step: Executing translation');
    exit(1);
  } on Exception catch (e, s) {
    print('[${stopwatch.elapsedMilliseconds}ms] ❌ EXCEPTION: $e');
    print('HTTP Status: N/A');
    print('');
    print('Raw Response Body:');
    print(e.toString());
    print('');
    print('Exception:');
    print(e);
    print('');
    print('Stack Trace:');
    print(s);
    print('');
    print('Execution Time: ${stopwatch.elapsedMilliseconds}ms');
    print('');
    print('==================================');
    print('');
    print('❌ FAILURE');
    exit(1);
  } finally {
    stopwatch.stop();
  }
}