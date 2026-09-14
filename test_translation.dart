import 'dart:convert';
import 'dart:io';

void main(List<String> args) async {
  // Parse API key from command line
  if (args.isEmpty) {
    print('Usage: dart test_translation.dart <OPENROUTER_PROXY_API_KEY>');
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

  print('==================================');
  print('Translation Pipeline Test');
  print('==================================');
  print('');
  print('Provider: OpenRouter Proxy');
  print('Model: $model');
  print('Base URL: $baseUrl');
  print('Endpoint: $endpoint');
  print('Final URL: $fullUrl');
  print('');
  print('Request Headers (Authorization redacted):');
  print('  Content-Type: application/json');
  print('  Authorization: Bearer ***');
  print('');
  print('Request Body:');
  print(const JsonEncoder.withIndent('  ').convert(requestBody));
  print('');

  // Execute request
  final stopwatch = Stopwatch()..start();
  try {
    final client = HttpClient();
    final request = await client.postUrl(Uri.parse(fullUrl))
      ..headers.set('Content-Type', 'application/json')
      ..headers.set('Authorization', 'Bearer $apiKey')
      ..write(jsonEncode(requestBody));

    final response = await request.close();
    final responseBody = await response.transform(utf8.decoder).join();

    stopwatch.stop();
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
  } catch (e, s) {
    stopwatch.stop();
    print('HTTP Status: N/A (Exception)');
    print('');
    print('Raw Response Body:');
    print('N/A');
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
  }
}
