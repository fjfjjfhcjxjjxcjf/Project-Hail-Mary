import 'dart:convert';
import 'dart:io';
import 'dart:async' show TimeoutException;

void main(List<String> args) async {
  // Parse API key from command line
  if (args.isEmpty) {
    print('Usage: dart network_diagnostic.dart <OPENROUTER_PROXY_API_KEY>');
    exit(1);
  }
  final apiKey = args[0].trim();

  // Configure request (exact same as app)
  final baseUrl = 'https://router.bynara.id/v1';
  final endpoint = '/chat/completions';
  final fullUrl = '$baseUrl$endpoint';
  final model = 'gpt-4o-mini';
  final systemPrompt =
      'Translate the following text from English to Persian. Only return the translation, no commentary.';
  final userText = 'hello';

  // Build request body (exact same as app)
  final requestBody = {
    'model': model,
    'messages': [
      {'role': 'system', 'content': systemPrompt},
      {'role': 'user', 'content': userText},
    ],
    'stream': false,
  };

  final stopwatch = Stopwatch()..start();
  print('[${stopwatch.elapsedMilliseconds}ms] Test started');
  print('[${stopwatch.elapsedMilliseconds}ms] Building request...');

  print('\n==================================');
  print('OpenRouter Proxy Network Diagnostic');
  print('==================================');
  print('');
  print('Provider: OpenRouter Proxy');
  print('Model: $model');
  print('Base URL: $baseUrl');
  print('Endpoint: $endpoint');
  print('Final URL: $fullUrl');
  print('');
  print('Request Headers:');
  print('  Content-Type: application/json');
  print('  Authorization: Bearer ***');
  print('');
  print('Request Body:');
  print(const JsonEncoder.withIndent('  ').convert(requestBody));
  print('');

  print('[${stopwatch.elapsedMilliseconds}ms] Sending request...');
  try {
    final client = HttpClient();
    final request = await client.postUrl(Uri.parse(fullUrl))
      ..headers.set('Content-Type', 'application/json')
      ..headers.set('Authorization', 'Bearer $apiKey')
      ..write(jsonEncode(requestBody));

    final response = await request.close().timeout(const Duration(seconds: 15));
    print('[${stopwatch.elapsedMilliseconds}ms] Response received');

    final responseBody = await response.transform(utf8.decoder).join();
    print('HTTP Status: ${response.statusCode}');
    print('');
    print('Raw Response Body:');
    print(responseBody);
    print('');

    if (response.statusCode == 200) {
      final jsonResponse = jsonDecode(responseBody);
      final translation = jsonResponse['choices'][0]['message']['content']
          ?.trim();
      print('Parsed Translation:');
      print('"$translation"');
      print('');
      print('Execution Time: ${stopwatch.elapsedMilliseconds}ms');
      print('');
      print('==================================');
      print('');

      // Success criteria
      if (translation?.contains('سلام') ?? false) {
        print('✅ SUCCESS: Translation contains "سلام"');
      } else {
        print('⚠️  WARNING: Translation does not contain "سلام"');
        print('Translation: "$translation"');
      }
    } else {
      print('❌ FAILURE: HTTP ${response.statusCode}');
      print('');
      print('==================================');
    }
  } on TimeoutException {
    print(
      '[${stopwatch.elapsedMilliseconds}ms] ❌ TIMEOUT: Request did not complete within 15 seconds',
    );
    print('Last step: Sending request');
    exit(1);
  } on Exception catch (e, s) {
    print('[${stopwatch.elapsedMilliseconds}ms] ❌ EXCEPTION: $e');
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
