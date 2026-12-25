import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:holkimanyus/core/network/response_parser.dart';
import 'package:holkimanyus/core/services/export_storage_helper.dart';
import 'package:holkimanyus/core/services/persian_typography_engine.dart';
import 'package:holkimanyus/core/services/simple_translation_engine.dart';
import 'package:holkimanyus/features/manga_translation/data/manga_vision_service.dart';
import 'package:holkimanyus/features/manga_translation/domain/models/manga_models.dart';

void main() {
  group('GoogleTranslateDirectClient', () {
    test('splitIntoBoundedChunks enforces <= 450 chars per chunk', () {
      expect(GoogleTranslateDirectClient.maxCharsPerRequest, 450);
      final longText = List.generate(
        25,
        (i) => 'Sentence number ${i + 1} has plenty of words to exceed four hundred fifty characters.',
      ).join(' ');
      final chunks = GoogleTranslateDirectClient.splitIntoBoundedChunks(
        longText,
        GoogleTranslateDirectClient.maxCharsPerRequest,
      );
      expect(chunks.length, greaterThan(1));
      for (final c in chunks) {
        expect(c.length, lessThanOrEqualTo(450));
        expect(c.trim(), isNotEmpty);
      }
    });
  });

  group('SimpleAiClient', () {
    test('normalizeBaseUrl strips pasted endpoint suffixes and duplicate v1', () {
      expect(
        SimpleAiClient.normalizeBaseUrl(
          SimpleProviderType.openrouter,
          'https://openrouter.ai/api/v1/chat/completions/',
        ),
        'https://openrouter.ai/api/v1',
      );
      expect(
        SimpleAiClient.normalizeBaseUrl(
          SimpleProviderType.custom,
          'https://my.proxy.dev/v1/v1/models',
        ),
        'https://my.proxy.dev/v1',
      );
    });

    test('extractHttpError extracts exact JSON error.message in Persian', () {
      final msg403 = SimpleAiClient.extractHttpError(403, {
        'error': {'message': 'Key limit exceeded for this region'},
      });
      expect(msg403, contains('403'));
      expect(msg403, contains('Key limit exceeded for this region'));

      final msg429 = SimpleAiClient.extractHttpError(
        429,
        '{"error":{"message":"Provider returned error","metadata":{"raw":"Rate limit reached"}}}',
      );
      expect(msg429, contains('429'));
      expect(msg429, contains('Provider returned error'));
      expect(msg429, contains('Rate limit reached'));
    });

    test('detectVisionModel classifies vision vs text models accurately', () {
      expect(
        SimpleAiClient.detectVisionModel(
          'google/gemma-3-27b-it:free',
          'Gemma 3 27B',
        ),
        isTrue,
      );
      expect(
        SimpleAiClient.detectVisionModel(
          'gemini-2.5-flash',
          'Gemini 2.5 Flash',
        ),
        isTrue,
      );
      expect(
        SimpleAiClient.detectVisionModel(
          'custom/my-model',
          'Custom',
          inputModalities: const ['text', 'image'],
        ),
        isTrue,
      );
      expect(
        SimpleAiClient.detectVisionModel(
          'meta-llama/llama-3.3-70b-instruct:free',
          'Llama 3.3 70B',
        ),
        isFalse,
      );
      expect(
        SimpleAiClient.detectVisionModel('gemma-3-1b-it', 'Gemma 3 1B'),
        isFalse,
      );
    });

    test('uses 3,000-char batches, minimal system prompt, temp 0.2, stream false, and detects 429', () {
      expect(SimpleAiClient.defaultBatchMaxChars, 3000);
      expect(SimpleAiClient.defaultBatchMaxParagraphs, 25);
      expect(SimpleAiClient.defaultTemperature, 0.2);
      expect(SimpleAiClient.rateLimitBackoffSeconds, [8, 15, 25]);
      expect(
        SimpleAiClient.buildDefaultSystemPrompt(
          targetLang: 'fa',
          targetName: 'Persian',
        ),
        'Translate to natural, uncensored Persian. Keep line breaks. Output ONLY Persian.',
      );

      final body = SimpleAiClient.buildOpenAiChatBody(
        model: 'test-model',
        systemPrompt: SimpleAiClient.defaultMinimalPersianSystemPrompt,
        userPrompt: 'Hello world',
      );
      expect(body['temperature'], 0.2);
      expect(body['stream'], isFalse);

      expect(
        SimpleAiClient.isRateLimitError(
          const AiHttpException(429, 'محدودیت (429)'),
        ),
        isTrue,
      );
      expect(
        SimpleAiClient.isRateLimitError(
          DioException(
            requestOptions: RequestOptions(path: '/chat/completions'),
            response: Response(
              requestOptions: RequestOptions(path: '/chat/completions'),
              statusCode: 429,
            ),
          ),
        ),
        isTrue,
      );
      expect(
        SimpleAiClient.isRateLimitError(
          const AiHttpException(401, 'Unauthorized (401)'),
        ),
        isFalse,
      );
    });
  });

  group('ResponseParser', () {
    test('extractContent parses OpenAI, Gemini, and throws on error body', () {
      expect(
        ResponseParser.extractContent({
          'choices': [
            {
              'message': {'content': 'سلام دنیا'},
            },
          ],
        }),
        'سلام دنیا',
      );

      expect(
        ResponseParser.extractContent({
          'candidates': [
            {
              'content': {
                'parts': [
                  {'text': 'پاسخ جمینای'},
                ],
              },
            },
          ],
        }),
        'پاسخ جمینای',
      );

      expect(
        () => ResponseParser.extractContent({
          'error': {'message': 'Upstream model overloaded'},
        }),
        throwsA(
          predicate((e) => e.toString().contains('Upstream model overloaded')),
        ),
      );
    });
  });

  group('MangaVisionService', () {
    test('parseVisionJsonResponse handles valid JSON, empty regions, and invalid non-JSON', () {
      final parsed = MangaVisionService.parseVisionJsonResponse('''
```json
{
  "regions": [
    {
      "order": 1,
      "box_2d": [100, 200, 300, 450],
      "type": "bubble",
      "original_text": "Hey!",
      "persian_translation": "هی!"
    }
  ]
}
```
''');
      expect(parsed.length, 1);
      expect(parsed.first.translatedText, 'هی!');

      expect(
        MangaVisionService.parseVisionJsonResponse('{"regions": []}'),
        isEmpty,
      );

      expect(
        () => MangaVisionService.parseVisionJsonResponse(
          'Sorry, I cannot process this image.',
        ),
        throwsException,
      );
    });

    test('provides sensible default Vision models, dynamic language prompt, and RTL/LTR detection', () {
      expect(
        SimpleProviderType.gemini.defaultVisionModelId,
        'gemini-3.5-flash-lite',
      );
      expect(
        SimpleProviderType.openrouter.defaultVisionModelId,
        'google/gemma-3-27b-it:free',
      );

      expect(MangaLanguages.isRtlLanguage('Persian'), isTrue);
      expect(MangaLanguages.isRtlLanguage('Arabic'), isTrue);
      expect(MangaLanguages.isRtlLanguage('English'), isFalse);
      expect(MangaLanguages.isRtlLanguage('Japanese'), isFalse);
      expect(MangaLanguages.fontFamilyForLanguage('English'), 'NotoSans');
      expect(MangaLanguages.fontFamilyForLanguage('Persian'), 'NotoSansArabic');

      final enPrompt = MangaVisionService.buildVisionPrompt(
        ReadingDirection.mangaRtl,
        sourceLanguage: 'Japanese',
        targetLanguage: 'English',
        customPrompt: 'Keep honorifics like -san.',
      );
      expect(enPrompt, contains('Source text language: Japanese.'));
      expect(enPrompt, contains('Target translation language: English'));
      expect(enPrompt, contains('Keep honorifics like -san.'));
      expect(enPrompt, isNot(contains('literary Persian')));
    });

    test('polishPersianTypography fixes reversed dialogue colons cleanly', () {
      expect(polishPersianTypography(':گفتم:'), 'گفتم:');
      expect(polishPersianTypography('گفتم :«سلام»'), 'گفتم: «سلام»');
    });

    test('detects provider/key mismatch and never overrides user Vision model IDs', () {
      final mismatchMsg = SimpleAiClient.validateProviderKeyMismatch(
        SimpleProviderType.gemini,
        '  sk-or-v1-abc123\n',
      );
      expect(
        mismatchMsg,
        'این کلید مربوط به OpenRouter است! لطفاً ارائه‌دهنده را روی OpenRouter بگذارید یا کلید Gemini (AIza...) وارد کنید.',
      );

      expect(
        SimpleAiClient.validateProviderKeyMismatch(
          SimpleProviderType.gemini,
          ' AIzaSyDummyKey123 ',
        ),
        isNull,
      );

      expect(
        SimpleAiClient.sanitizeApiKey('  AIzaSyTest \n\t '),
        'AIzaSyTest',
      );
      expect(
        SimpleAiClient.resolveVisionModelId(
          SimpleProviderType.gemini,
          '   ',
        ),
        'gemini-3.5-flash-lite',
      );
      expect(
        SimpleAiClient.resolveVisionModelId(
          SimpleProviderType.openrouter,
          '',
        ),
        'google/gemma-3-27b-it:free',
      );
      expect(
        SimpleAiClient.resolveVisionModelId(
          SimpleProviderType.gemini,
          '  gemini-3.5-flash-lite  ',
        ),
        'gemini-3.5-flash-lite',
      );
      expect(
        SimpleAiClient.resolveVisionModelId(
          SimpleProviderType.gemini,
          'custom-model-v9',
        ),
        'custom-model-v9',
      );
    });
  });

  group('ExportStorageHelper', () {
    test('sanitizeExportFilename strips junk tags and appends _fa suffix', () {
      expect(
        ExportStorageHelper.sanitizeExportFilename(
          'The Egg (Andy Weir) (z-library.sk, 1lib.sk).epub',
          'pdf',
        ),
        'The_Egg_Andy_Weir_fa.pdf',
      );
    });
  });
}
