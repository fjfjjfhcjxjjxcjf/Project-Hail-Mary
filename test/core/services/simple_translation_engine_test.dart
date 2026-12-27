import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:dio/dio.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:holkimanyus/core/network/response_parser.dart';
import 'package:holkimanyus/core/services/export_storage_helper.dart';
import 'package:holkimanyus/core/services/persian_typography_engine.dart';
import 'package:holkimanyus/core/services/simple_translation_engine.dart';
import 'package:holkimanyus/features/document_import/domain/services/layout_exporter.dart';
import 'package:holkimanyus/features/manga_translation/data/manga_cleaner_service.dart';
import 'package:holkimanyus/features/manga_translation/data/manga_memory_service.dart';
import 'package:holkimanyus/features/manga_translation/data/manga_typesetter_service.dart';
import 'package:holkimanyus/features/manga_translation/data/manga_vision_service.dart';
import 'package:holkimanyus/features/manga_translation/domain/models/manga_models.dart';
import 'package:image/image.dart' as img;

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

    test('uses 4,200-char batches, 800ms pacing, quote-inclusive prompt, temp 0.2, stream false, and detects 429', () {
      expect(SimpleAiClient.defaultBatchMaxChars, 4200);
      expect(SimpleAiClient.defaultBatchMaxParagraphs, 25);
      expect(SimpleAiClient.defaultTemperature, 0.2);
      expect(SimpleAiClient.interBatchDelay, const Duration(milliseconds: 800));
      expect(SimpleAiClient.rateLimitBackoffSeconds, [8, 15, 25]);
      expect(
        SimpleAiClient.buildDefaultSystemPrompt(
          targetLang: 'fa',
          targetName: 'Persian',
        ),
        SimpleAiClient.defaultMinimalPersianSystemPrompt,
      );
      expect(
        SimpleAiClient.defaultMinimalPersianSystemPrompt,
        contains('Persian grammar'),
      );
      expect(
        SimpleAiClient.defaultMinimalPersianSystemPrompt,
        contains('em-dashes'),
      );
      expect(
        SimpleAiClient.defaultMinimalPersianSystemPrompt,
        contains('ONLY emit [[FOOTNOTE:'),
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

      final faPrompt = MangaVisionService.buildVisionPrompt(
        ReadingDirection.mangaRtl,
      );
      expect(faPrompt, contains('IGNORE'));
      expect(faPrompt, contains('VANDERBILT'));
      expect(faPrompt, contains('500 yen'));
      expect(faPrompt, contains('title'));
      expect(faPrompt, contains('ک'));
      expect(faPrompt, contains('ی'));

      expect(TextRegionType.fromString('title'), TextRegionType.title);
      expect(TextRegionType.fromString('credits'), TextRegionType.title);
      expect(TextRegionType.fromString('sfx'), TextRegionType.sfx);
      expect(TextRegionType.fromString('coin_object'), TextRegionType.floating);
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

  group('PDF Sanitizer & De-hyphenation (v2.1.0)', () {
    test('dehyphenateText joins broken hyphenated words across newlines', () {
      expect(
        dehyphenateText('The compre-\nhension of\nmeaning-\n  fulness'),
        'The comprehension of\nmeaningfulness',
      );
    });

    test('cleanPdfText replaces exotic spaces and stray Greek Ά while preserving ZWNJ', () {
      const input = 'کتاب\u00A0\u200F«می\u200Cرود»\u0386بخش\u200B۱\u202Aتست\u2066';
      final cleaned = LayoutExporter.cleanPdfText(input);
      expect(cleaned.contains('\u0386'), isFalse);
      expect(cleaned.contains('\u00A0'), isFalse);
      expect(cleaned.contains('\u200F'), isFalse);
      expect(cleaned.contains('\u202A'), isFalse);
      expect(cleaned.contains('\u2066'), isFalse);
      expect(cleaned, contains('می\u200Cرود'));
      expect(cleaned, contains('بخش ۱'));
    });
  });

  group('MangaCleanerService v2.1.5 +65% flood-fill & full balloonMask painting', () {
    test('flood-fills bubbles, paints full hole-closed mask including 1px edge words, and preserves ink border', () {
      final canvas = img.Image(width: 240, height: 240);
      img.fill(canvas, color: img.ColorRgb8(255, 255, 255));

      // Top light bubble with dark border at x=20..220, y=15..105 + a 2px hairline gap at (120, 15..17)
      img.drawRect(canvas, x1: 20, y1: 15, x2: 220, y2: 105, color: img.ColorRgb8(0, 0, 0), thickness: 3);
      img.fillRect(canvas, x1: 120, y1: 15, x2: 121, y2: 17, color: img.ColorRgb8(255, 255, 255));
      // Interior protruding stroke crossing top of tight box_2d
      img.fillRect(canvas, x1: 48, y1: 32, x2: 190, y2: 38, color: img.ColorRgb8(0, 0, 0));
      // Orphan Persian phrases sitting inside the same balloon outside tight box_2d
      img.fillRect(canvas, x1: 30, y1: 55, x2: 37, y2: 68, color: img.ColorRgb8(0, 0, 0));
      img.fillRect(canvas, x1: 95, y1: 93, x2: 145, y2: 98, color: img.ColorRgb8(0, 0, 0));
      // Edge word blob sitting 1-2px inside inner border (must be cleared by full balloonMask paint)
      img.fillRect(canvas, x1: 60, y1: 19, x2: 72, y2: 22, color: img.ColorRgb8(0, 0, 0));
      // Subtle faint gray smudge inside interior (|242 - 255| = 13 > 10, must be wiped by Pass 2)
      img.fillRect(canvas, x1: 112, y1: 68, x2: 118, y2: 74, color: img.ColorRgb8(242, 242, 242));

      // Bottom inverted black bubble at x=20..220, y=130..220 with white stroke
      img.fillRect(canvas, x1: 20, y1: 130, x2: 220, y2: 220, color: img.ColorRgb8(15, 15, 15));
      img.fillRect(canvas, x1: 55, y1: 168, x2: 185, y2: 175, color: img.ColorRgb8(255, 255, 255));

      final regions = [
        MangaTextRegion(
          id: 'light_b',
          order: 1,
          ymin: 100,
          xmin: 210,
          ymax: 380,
          xmax: 820,
          type: TextRegionType.bubble,
          originalText: 'سلام باشد',
          translatedText: 'Hi',
        ),
        MangaTextRegion(
          id: 'dark_b',
          order: 2,
          ymin: 620,
          xmin: 180,
          ymax: 850,
          xmax: 820,
          type: TextRegionType.bubble,
          originalText: 'بوم',
          translatedText: 'BOOM',
        ),
      ];

      final res = MangaCleanerService.cleanEnclosedBubblesForTest(
        Uint8List.fromList(img.encodePng(canvas)),
        regions,
      );
      expect(res.darkRegionIds.contains('dark_b'), isTrue);
      expect(res.darkRegionIds.contains('light_b'), isFalse);

      final out = img.decodePng(res.bytes)!;
      // Core, orphan strokes, 1-2px edge blob & subtle faint gray smudge must all be spotless bgColor
      expect(out.getPixel(110, 35).r, greaterThan(220));
      expect(out.getPixel(33, 60).r, greaterThan(220));
      expect(out.getPixel(120, 95).r, greaterThan(220));
      expect(out.getPixel(65, 19).r, greaterThan(250));
      expect(out.getPixel(65, 18).r, greaterThan(250));
      expect(out.getPixel(115, 70).r, greaterThan(250));
      // Outer black border of light bubble must stay intact
      expect(out.getPixel(20, 50).r, lessThan(30));
      // Inverted black bubble white stroke must be filled black while outer white page stays white
      expect(out.getPixel(120, 171).r, lessThan(40));
      expect(out.getPixel(10, 171).r, greaterThan(220));
    });

    test('reaches 100% of closed bubble interior when Vision box_2d only covers ~60% of text (+65% cap)', () {
      final canvas = img.Image(width: 260, height: 260);
      img.fill(canvas, color: img.ColorRgb8(255, 255, 255));
      // Closed bubble spanning x=25..220, y=25..220 (fits inside +65% of tight box_2d)
      img.drawRect(canvas, x1: 25, y1: 25, x2: 220, y2: 220, color: img.ColorRgb8(0, 0, 0), thickness: 3);
      // Core text inside tight box_2d
      img.fillRect(canvas, x1: 65, y1: 65, x2: 150, y2: 115, color: img.ColorRgb8(0, 0, 0));
      // Leftover bottom word (outside +35% cap=192, well inside +65% cap=224)
      img.fillRect(canvas, x1: 90, y1: 196, x2: 150, y2: 210, color: img.ColorRgb8(0, 0, 0));
      // Leftover right-edge word (outside +35% cap=192, well inside +65% cap=224)
      img.fillRect(canvas, x1: 196, y1: 80, x2: 212, y2: 110, color: img.ColorRgb8(0, 0, 0));
      // Edge word 2px from top inner border (must be painted by direct full balloonMask paint)
      img.fillRect(canvas, x1: 85, y1: 29, x2: 115, y2: 33, color: img.ColorRgb8(0, 0, 0));

      final res = MangaCleanerService.cleanEnclosedBubblesForTest(
        Uint8List.fromList(img.encodePng(canvas)),
        [
          MangaTextRegion(
            id: 'half_boxed',
            order: 1,
            // Tight box covering only upper-left portion (px: 52..156 x 52..156)
            ymin: 200,
            xmin: 200,
            ymax: 600,
            xmax: 600,
            type: TextRegionType.bubble,
            originalText: 'text',
            translatedText: 'text',
          ),
        ],
      );
      final out = img.decodePng(res.bytes)!;
      // Leftover words outside tight box_2d (and outside old +35% cap) + edge word must all be cleared
      expect(out.getPixel(120, 203).r, greaterThan(250));
      expect(out.getPixel(204, 95).r, greaterThan(250));
      expect(out.getPixel(100, 31).r, greaterThan(250));
      // Outer bubble border stays intact
      expect(out.getPixel(25, 120).r, lessThan(30));
      expect(out.getPixel(220, 120).r, lessThan(30));
    });

    test('floating/artwork text skips bubble fill and respects +65% bounds', () {
      final canvas = img.Image(width: 200, height: 200);
      // Off-white open background + colored artwork patch outside +65% cap
      img.fill(canvas, color: img.ColorRgb8(245, 245, 245));
      img.fillRect(canvas, x1: 10, y1: 10, x2: 25, y2: 25, color: img.ColorRgb8(40, 120, 200));

      final res = MangaCleanerService.cleanEnclosedBubblesForTest(
        Uint8List.fromList(img.encodePng(canvas)),
        [
          MangaTextRegion(
            id: 'open_b',
            order: 1,
            ymin: 350,
            xmin: 350,
            ymax: 650,
            xmax: 650,
            type: TextRegionType.bubble,
            originalText: 'test',
            translatedText: 'test',
          ),
        ],
      );
      final out = img.decodePng(res.bytes)!;
      // Artwork outside +65% cap must remain completely untouched
      expect(out.getPixel(15, 15).b, greaterThan(180));
    });

    test('cleans jagged/burst balloon with spiky crevices & narrow choke points (اوف style)', () {
      final canvas = img.Image(width: 240, height: 240);
      img.fill(canvas, color: img.ColorRgb8(255, 255, 255));

      // Draw a watertight 3px sawtooth burst border across x=30..210, y=30..210
      for (int i = 0; i < 9; i++) {
        final xStart = 30 + i * 20;
        final xEnd = xStart + 20;
        final topY = (i % 2 == 0) ? 30 : 46;
        final botY = (i % 2 == 0) ? 208 : 192;
        img.fillRect(canvas, x1: xStart, y1: topY, x2: xEnd + 2, y2: topY + 2, color: img.ColorRgb8(0, 0, 0));
        img.fillRect(canvas, x1: xStart, y1: botY, x2: xEnd + 2, y2: botY + 2, color: img.ColorRgb8(0, 0, 0));
        if (i > 0) {
          img.fillRect(canvas, x1: xStart, y1: 30, x2: xStart + 2, y2: 48, color: img.ColorRgb8(0, 0, 0));
          img.fillRect(canvas, x1: xStart, y1: 192, x2: xStart + 2, y2: 210, color: img.ColorRgb8(0, 0, 0));
        }

        final yStart = 30 + i * 20;
        final yEnd = yStart + 20;
        final leftX = (i % 2 == 0) ? 30 : 46;
        final rightX = (i % 2 == 0) ? 208 : 192;
        img.fillRect(canvas, x1: leftX, y1: yStart, x2: leftX + 2, y2: yEnd + 2, color: img.ColorRgb8(0, 0, 0));
        img.fillRect(canvas, x1: rightX, y1: yStart, x2: rightX + 2, y2: yEnd + 2, color: img.ColorRgb8(0, 0, 0));
        if (i > 0) {
          img.fillRect(canvas, x1: 30, y1: yStart, x2: 48, y2: yStart + 2, color: img.ColorRgb8(0, 0, 0));
          img.fillRect(canvas, x1: 192, y1: yStart, x2: 210, y2: yStart + 2, color: img.ColorRgb8(0, 0, 0));
        }
      }

      // Text near center AND tucked inside top/bottom jagged spike crevices
      img.fillRect(canvas, x1: 88, y1: 108, x2: 152, y2: 124, color: img.ColorRgb8(0, 0, 0));
      img.fillRect(canvas, x1: 115, y1: 35, x2: 125, y2: 44, color: img.ColorRgb8(0, 0, 0));
      img.fillRect(canvas, x1: 115, y1: 195, x2: 125, y2: 204, color: img.ColorRgb8(0, 0, 0));

      final res = MangaCleanerService.cleanEnclosedBubblesForTest(
        Uint8List.fromList(img.encodePng(canvas)),
        [
          MangaTextRegion(
            id: 'jagged_whew',
            order: 1,
            ymin: 250,
            xmin: 250,
            ymax: 750,
            xmax: 750,
            type: TextRegionType.bubble,
            isShout: true,
            originalText: 'اوف...',
            translatedText: 'Whew...',
          ),
        ],
      );
      final out = img.decodePng(res.bytes)!;
      expect(out.getPixel(120, 115).r, greaterThan(250));
      expect(out.getPixel(120, 39).r, greaterThan(250));
      expect(out.getPixel(120, 199).r, greaterThan(250));
      // Jagged outer spike border remains preserved
      expect(out.getPixel(120, 31).r, lessThan(40));
    });

    test('strictly skips flood-fill for sfx and floating regions', () {
      final canvas = img.Image(width: 160, height: 160);
      img.fill(canvas, color: img.ColorRgb8(255, 255, 255));
      // Draw closed artwork/SFX box so only type exclusion keeps it untouched
      img.drawRect(canvas, x1: 20, y1: 20, x2: 140, y2: 140, color: img.ColorRgb8(0, 0, 0), thickness: 3);
      img.fillRect(canvas, x1: 55, y1: 60, x2: 105, y2: 100, color: img.ColorRgb8(0, 0, 0));

      final res = MangaCleanerService.cleanEnclosedBubblesForTest(
        Uint8List.fromList(img.encodePng(canvas)),
        [
          MangaTextRegion(
            id: 'sfx_r',
            order: 1,
            ymin: 200,
            xmin: 200,
            ymax: 800,
            xmax: 800,
            type: TextRegionType.sfx,
            originalText: 'ドッ',
            translatedText: 'BAM',
          ),
          MangaTextRegion(
            id: 'float_r',
            order: 2,
            ymin: 200,
            xmin: 200,
            ymax: 800,
            xmax: 800,
            type: TextRegionType.floating,
            originalText: 'آه',
            translatedText: 'Ah',
          ),
        ],
      );
      final out = img.decodePng(res.bytes)!;
      expect(out.getPixel(80, 80).r, lessThan(30));
    });

    test('area-leak clamp aborts leaking jagged flood-fill and falls back to closed wall mask', () {
      final canvas = img.Image(width: 240, height: 240);
      img.fill(canvas, color: img.ColorRgb8(255, 255, 255));

      // Sawtooth jagged bubble across x=50..190, y=50..190
      for (int i = 0; i < 7; i++) {
        final xStart = 50 + i * 20;
        final xEnd = xStart + 20;
        final topY = (i % 2 == 0) ? 50 : 64;
        final botY = (i % 2 == 0) ? 188 : 174;
        img.fillRect(canvas, x1: xStart, y1: topY, x2: xEnd + 2, y2: topY + 2, color: img.ColorRgb8(0, 0, 0));
        img.fillRect(canvas, x1: xStart, y1: botY, x2: xEnd + 2, y2: botY + 2, color: img.ColorRgb8(0, 0, 0));
        if (i > 0) {
          img.fillRect(canvas, x1: xStart, y1: 50, x2: xStart + 2, y2: 66, color: img.ColorRgb8(0, 0, 0));
          img.fillRect(canvas, x1: xStart, y1: 174, x2: xStart + 2, y2: 190, color: img.ColorRgb8(0, 0, 0));
        }

        final yStart = 50 + i * 20;
        final yEnd = yStart + 20;
        final leftX = (i % 2 == 0) ? 50 : 64;
        final rightX = (i % 2 == 0) ? 188 : 174;
        img.fillRect(canvas, x1: leftX, y1: yStart, x2: leftX + 2, y2: yEnd + 2, color: img.ColorRgb8(0, 0, 0));
        img.fillRect(canvas, x1: rightX, y1: yStart, x2: rightX + 2, y2: yEnd + 2, color: img.ColorRgb8(0, 0, 0));
        if (i > 0) {
          img.fillRect(canvas, x1: 50, y1: yStart, x2: 66, y2: yStart + 2, color: img.ColorRgb8(0, 0, 0));
          img.fillRect(canvas, x1: 174, y1: yStart, x2: 190, y2: yStart + 2, color: img.ColorRgb8(0, 0, 0));
        }
      }

      // Punch a 2px gap in the top jagged border at x=100..101, y=50..52
      img.fillRect(canvas, x1: 100, y1: 50, x2: 101, y2: 52, color: img.ColorRgb8(255, 255, 255));
      // Interior text inside bubble
      img.fillRect(canvas, x1: 110, y1: 110, x2: 130, y2: 130, color: img.ColorRgb8(0, 0, 0));
      // Exterior artwork/SFX inside +65% search window (10..230) outside bubble
      img.fillRect(canvas, x1: 15, y1: 15, x2: 28, y2: 28, color: img.ColorRgb8(20, 60, 220));

      final res = MangaCleanerService.cleanEnclosedBubblesForTest(
        Uint8List.fromList(img.encodePng(canvas)),
        [
          MangaTextRegion(
            id: 'jagged_leak',
            order: 1,
            ymin: 300,
            xmin: 300,
            ymax: 700,
            xmax: 700,
            type: TextRegionType.bubble,
            isShout: true,
            originalText: 'آخ!',
            translatedText: 'Gah!',
          ),
        ],
      );
      final out = img.decodePng(res.bytes)!;
      // Interior text must be cleared while exterior artwork stays untouched
      expect(out.getPixel(120, 120).r, greaterThan(250));
      expect(out.getPixel(21, 21).b, greaterThan(180));
    });

    test('window-edge leak check aborts jagged raw-wall pass before area clamp triggers', () {
      final canvas = img.Image(width: 200, height: 200);
      img.fill(canvas, color: img.ColorRgb8(255, 255, 255));

      // Sawtooth jagged bubble across x=50..150, y=50..150 (box_2d bw*bh=6400 -> 3.2x=20480)
      for (int i = 0; i < 5; i++) {
        final xStart = 50 + i * 20;
        final xEnd = xStart + 20;
        final topY = (i % 2 == 0) ? 50 : 64;
        final botY = (i % 2 == 0) ? 148 : 134;
        img.fillRect(canvas, x1: xStart, y1: topY, x2: xEnd + 2, y2: topY + 2, color: img.ColorRgb8(0, 0, 0));
        img.fillRect(canvas, x1: xStart, y1: botY, x2: xEnd + 2, y2: botY + 2, color: img.ColorRgb8(0, 0, 0));
        if (i > 0) {
          img.fillRect(canvas, x1: xStart, y1: 50, x2: xStart + 2, y2: 66, color: img.ColorRgb8(0, 0, 0));
          img.fillRect(canvas, x1: xStart, y1: 134, x2: xStart + 2, y2: 150, color: img.ColorRgb8(0, 0, 0));
        }

        final yStart = 50 + i * 20;
        final yEnd = yStart + 20;
        final leftX = (i % 2 == 0) ? 50 : 64;
        final rightX = (i % 2 == 0) ? 148 : 134;
        img.fillRect(canvas, x1: leftX, y1: yStart, x2: leftX + 2, y2: yEnd + 2, color: img.ColorRgb8(0, 0, 0));
        img.fillRect(canvas, x1: rightX, y1: yStart, x2: rightX + 2, y2: yEnd + 2, color: img.ColorRgb8(0, 0, 0));
        if (i > 0) {
          img.fillRect(canvas, x1: 50, y1: yStart, x2: 66, y2: yStart + 2, color: img.ColorRgb8(0, 0, 0));
          img.fillRect(canvas, x1: 134, y1: yStart, x2: 150, y2: yStart + 2, color: img.ColorRgb8(0, 0, 0));
        }
      }

      // 2px gap at (100..101, 50..52) leading into a narrow 11px corridor up to y=8 (sy0=8)
      img.fillRect(canvas, x1: 100, y1: 50, x2: 101, y2: 52, color: img.ColorRgb8(255, 255, 255));
      img.fillRect(canvas, x1: 93, y1: 8, x2: 95, y2: 50, color: img.ColorRgb8(0, 0, 0));
      img.fillRect(canvas, x1: 107, y1: 8, x2: 109, y2: 50, color: img.ColorRgb8(0, 0, 0));
      // Small blue artwork dot inside the narrow exterior corridor
      img.fillRect(canvas, x1: 100, y1: 22, x2: 102, y2: 28, color: img.ColorRgb8(20, 60, 220));
      // Interior text inside bubble
      img.fillRect(canvas, x1: 90, y1: 90, x2: 110, y2: 110, color: img.ColorRgb8(0, 0, 0));

      final res = MangaCleanerService.cleanEnclosedBubblesForTest(
        Uint8List.fromList(img.encodePng(canvas)),
        [
          MangaTextRegion(
            id: 'jagged_edge_leak',
            order: 1,
            ymin: 300,
            xmin: 300,
            ymax: 700,
            xmax: 700,
            type: TextRegionType.bubble,
            isShout: true,
            originalText: 'آخ!',
            translatedText: 'Gah!',
          ),
        ],
      );
      final out = img.decodePng(res.bytes)!;
      // Interior text cleared while exterior blue dot in narrow corridor stays preserved
      expect(out.getPixel(100, 100).r, greaterThan(250));
      expect(out.getPixel(101, 25).b, greaterThan(180));
    });

    test('v2.2.0 feathered local backdrop erases sfx/title/floating on light, dark & screentone panels', () async {
      // 300x300 canvas with 3 zones: top white (SLAP), middle dark (FOOL NIGHT), bottom gray screentone
      final canvas = img.Image(width: 300, height: 300);
      img.fillRect(canvas, x1: 0, y1: 0, x2: 300, y2: 100, color: img.ColorRgb8(252, 252, 252));
      img.fillRect(canvas, x1: 0, y1: 100, x2: 300, y2: 200, color: img.ColorRgb8(12, 12, 12));
      img.fillRect(canvas, x1: 0, y1: 200, x2: 300, y2: 300, color: img.ColorRgb8(135, 135, 135));

      // Original English strokes inside each region's box_2d
      img.fillRect(canvas, x1: 90, y1: 35, x2: 210, y2: 65, color: img.ColorRgb8(10, 10, 10)); // black SLAP on white
      img.fillRect(canvas, x1: 75, y1: 135, x2: 225, y2: 165, color: img.ColorRgb8(250, 250, 250)); // white FOOL NIGHT on black
      img.fillRect(canvas, x1: 90, y1: 235, x2: 210, y2: 265, color: img.ColorRgb8(15, 15, 15)); // dark SFX on gray screentone

      // Distant panel art outside feather margin must stay untouched
      img.fillRect(canvas, x1: 10, y1: 10, x2: 25, y2: 25, color: img.ColorRgb8(40, 90, 210));

      final regions = [
        MangaTextRegion(
          id: 'sfx_slap',
          order: 1,
          ymin: 100,
          xmin: 267,
          ymax: 233,
          xmax: 733,
          type: TextRegionType.sfx,
          originalText: 'SLAP',
          translatedText: 'تلنگر',
        ),
        MangaTextRegion(
          id: 'title_fool_night',
          order: 2,
          ymin: 433,
          xmin: 233,
          ymax: 567,
          xmax: 767,
          type: TextRegionType.title,
          originalText: 'FOOL NIGHT',
          translatedText: 'شب احمق',
        ),
        MangaTextRegion(
          id: 'float_gray',
          order: 3,
          ymin: 767,
          xmin: 267,
          ymax: 900,
          xmax: 733,
          type: TextRegionType.floating,
          originalText: 'PINNGG',
          translatedText: 'پیننگگ',
        ),
      ];

      final cleanedBytes = await MangaCleanerService().cleanPage(
        originalBytes: Uint8List.fromList(img.encodePng(canvas)),
        regions: regions,
        enableAiInpainting: false,
        inpaintEngine: InpaintEngineType.geminiAuto,
      );
      final out = img.decodePng(cleanedBytes)!;

      // White panel SFX erased to white; dark title erased to dark & inverted flag set; gray screentone erased to ~135
      expect(out.getPixel(150, 50).r, greaterThan(240));
      expect(out.getPixel(150, 150).r, lessThan(25));
      expect(regions[1].isInvertedDarkBubble, isTrue);
      expect(out.getPixel(150, 250).r, inInclusiveRange(125, 145));
      // Feathered border pixel ~5px outside edge stays smooth/valid & distant artwork stays untouched
      expect(out.getPixel(18, 18).b, greaterThan(180));
      for (final r in regions) {
        expect(r.needsStrongOutline, isTrue);
      }
    });

    test('object-safety guard skips tiny non-dialogue circles and textured coin regions', () {
      final canvas = img.Image(width: 300, height: 300);
      img.fill(canvas, color: img.ColorRgb8(255, 255, 255));
      // Draw a tiny 10x10 textured coin/glasses detail at (145..155, 145..155)
      img.fillRect(canvas, x1: 145, y1: 145, x2: 155, y2: 155, color: img.ColorRgb8(80, 80, 80));
      img.fillRect(canvas, x1: 148, y1: 148, x2: 152, y2: 152, color: img.ColorRgb8(20, 40, 200));

      final res = MangaCleanerService.cleanEnclosedBubblesForTest(
        Uint8List.fromList(img.encodePng(canvas)),
        [
          MangaTextRegion(
            id: 'tiny_coin',
            order: 1,
            ymin: 483,
            xmin: 483,
            ymax: 517,
            xmax: 517,
            type: TextRegionType.bubble,
            originalText: '500',
            translatedText: '۵۰۰',
          ),
        ],
      );
      final out = img.decodePng(res.bytes)!;
      // Tiny coin detail must remain intact (never flood-filled)
      expect(out.getPixel(150, 150).b, greaterThan(170));
    });

    test('AI Inpaint key resolution, Gemini 404 model fallback, and 429 limit:0 local fallback stats', () async {
      expect(MangaCleanerService.geminiImageModels.first, 'gemini-3.1-flash-image');
      expect(
        MangaCleanerService.geminiImageModels,
        contains('gemini-2.5-flash-image'),
      );
      expect(
        MangaCleanerService.buildGeminiInpaintUrl('gemini-3.1-flash-image', 'AIzaTest'),
        'https://generativelanguage.googleapis.com/v1beta/models/gemini-3.1-flash-image:generateContent?key=AIzaTest',
      );
      expect(
        MangaCleanerService.resolveEffectiveInpaintKey(
          inpaintEngine: InpaintEngineType.geminiAuto,
          inpaintApiKey: '',
          visionProvider: SimpleProviderType.gemini,
          visionApiKey: 'AIzaVisionKey',
        ),
        'AIzaVisionKey',
      );
      expect(
        MangaCleanerService.resolveEffectiveInpaintKey(
          inpaintEngine: InpaintEngineType.geminiAuto,
          inpaintApiKey: '',
          visionProvider: SimpleProviderType.openrouter,
          visionApiKey: 'sk-or-v1-abc',
        ),
        isEmpty,
      );

      final canvas = img.Image(width: 240, height: 240);
      img.fill(canvas, color: img.ColorRgb8(250, 250, 250));
      img.fillRect(canvas, x1: 60, y1: 40, x2: 180, y2: 75, color: img.ColorRgb8(15, 15, 15));
      img.fillRect(canvas, x1: 60, y1: 140, x2: 180, y2: 175, color: img.ColorRgb8(15, 15, 15));
      final cleanPatch = img.Image(width: 64, height: 64);
      img.fill(cleanPatch, color: img.ColorRgb8(250, 250, 250));
      final cleanPatchB64 = base64Encode(img.encodePng(cleanPatch));

      // Case A: gemini-3.1-flash-image & preview 404 -> falls back to gemini-2.5-flash-image (200 OK)
      final urlsCaseA = <String>[];
      final serviceA = MangaCleanerService(
        dioFactory: () => Dio()
          ..httpClientAdapter = _FakeInpaintHttpAdapter((opts) {
            final url = opts.uri.toString();
            urlsCaseA.add(url);
            if (url.contains('gemini-2.5-flash-image')) {
              return ResponseBody.fromString(
                jsonEncode({
                  'candidates': [
                    {
                      'content': {
                        'parts': [
                          {
                            'inlineData': {
                              'mimeType': 'image/png',
                              'data': cleanPatchB64,
                            },
                          },
                        ],
                      },
                    },
                  ],
                }),
                200,
                headers: {
                  Headers.contentTypeHeader: [Headers.jsonContentType],
                },
              );
            }
            return ResponseBody.fromString(
              jsonEncode({'error': {'message': 'Model not found'}}),
              404,
              headers: {
                Headers.contentTypeHeader: [Headers.jsonContentType],
              },
            );
          }),
      );

      final resA = await serviceA.cleanPageWithStats(
        originalBytes: Uint8List.fromList(img.encodePng(canvas)),
        regions: [
          MangaTextRegion(
            id: 'sfx_1',
            order: 1,
            ymin: 160,
            xmin: 250,
            ymax: 320,
            xmax: 750,
            type: TextRegionType.sfx,
            originalText: 'SLAP',
            translatedText: 'تلنگر',
          ),
        ],
        enableAiInpainting: true,
        inpaintEngine: InpaintEngineType.geminiAuto,
        visionProvider: SimpleProviderType.gemini,
        visionApiKey: 'AIzaVisionKey',
      );
      expect(urlsCaseA.length, 3);
      expect(resA.stats.aiSucceeded, 1);
      expect(resA.stats.localFallback, 0);
      expect(resA.stats.modelUsed, 'gemini-2.5-flash-image');
      expect(resA.stats.lastErrorCode, isNull);

      // Case B: free-tier 429 (limit: 0) on first model + 404 on fallback keeps 429,
      // short-circuits second region on page, and falls back to feathered cleaner
      final urlsCaseB = <String>[];
      final serviceB = MangaCleanerService(
        dioFactory: () => Dio()
          ..httpClientAdapter = _FakeInpaintHttpAdapter((opts) {
            final url = opts.uri.toString();
            urlsCaseB.add(url);
            if (url.contains('gemini-3.1-flash-image:')) {
              return ResponseBody.fromString(
                jsonEncode({
                  'error': {
                    'code': 429,
                    'message': 'Quota exceeded for metric free_tier_requests, limit: 0',
                  },
                }),
                429,
                headers: {
                  Headers.contentTypeHeader: [Headers.jsonContentType],
                },
              );
            }
            return ResponseBody.fromString(
              jsonEncode({'error': {'message': 'Not found'}}),
              404,
              headers: {
                Headers.contentTypeHeader: [Headers.jsonContentType],
              },
            );
          }),
      );

      final regionB1 = MangaTextRegion(
        id: 'sfx_b1',
        order: 1,
        ymin: 160,
        xmin: 250,
        ymax: 320,
        xmax: 750,
        type: TextRegionType.sfx,
        originalText: 'SLAP',
        translatedText: 'تلنگر',
      );
      final regionB2 = MangaTextRegion(
        id: 'title_b2',
        order: 2,
        ymin: 580,
        xmin: 250,
        ymax: 730,
        xmax: 750,
        type: TextRegionType.title,
        originalText: 'FOOL NIGHT',
        translatedText: 'شب احمق',
      );

      final resB = await serviceB.cleanPageWithStats(
        originalBytes: Uint8List.fromList(img.encodePng(canvas)),
        regions: [regionB1, regionB2],
        enableAiInpainting: true,
        inpaintEngine: InpaintEngineType.geminiAuto,
        visionProvider: SimpleProviderType.gemini,
        visionApiKey: 'AIzaFreeTier',
      );
      // Region 2 skipped remote retries after region 1 hit 429 limit:0
      expect(urlsCaseB.length, MangaCleanerService.geminiImageModels.length);
      expect(resB.stats.aiSucceeded, 0);
      expect(resB.stats.localFallback, 2);
      expect(resB.stats.lastErrorCode, 429);
      expect(resB.stats.lastErrorMessage, contains('limit: 0'));
      final outB = img.decodePng(resB.bytes)!;
      expect(outB.getPixel(120, 58).r, greaterThan(235));
      expect(outB.getPixel(120, 158).r, greaterThan(235));

      // Case C: Non-Gemini provider with empty dedicated inpaint key skips API cleanly
      int caseCCalls = 0;
      final serviceC = MangaCleanerService(
        dioFactory: () => Dio()
          ..httpClientAdapter = _FakeInpaintHttpAdapter((_) {
            caseCCalls++;
            return ResponseBody.fromString('{}', 500);
          }),
      );
      final resC = await serviceC.cleanPageWithStats(
        originalBytes: Uint8List.fromList(img.encodePng(canvas)),
        regions: [regionB1],
        enableAiInpainting: true,
        inpaintEngine: InpaintEngineType.geminiAuto,
        visionProvider: SimpleProviderType.openrouter,
        visionApiKey: 'sk-or-v1-test',
      );
      expect(caseCCalls, 0);
      expect(resC.stats.skippedNoKey, isTrue);
      expect(resC.stats.localFallback, 1);
    });
  });

  group('MangaTypesetterService & MangaMemoryService (v2.1.1)', () {
    TestWidgetsFlutterBinding.ensureInitialized();

    test('allWordsFitOnSingleLine prevents mid-word splits for narrow boxes', () {
      expect(
        MangaTypesetterService.extractWholeWords('Understood! Okay?'),
        ['Understood!', 'Okay?'],
      );
      final tooWide = MangaTypesetterService.allWordsFitOnSingleLine(
        text: 'Understood!',
        maxWidth: 42.0,
        fontSize: 24.0,
        fontWeight: FontWeight.w600,
        fontStyle: FontStyle.normal,
        lineHeight: 1.25,
        fontFamily: 'NotoSans',
        fallbackFamilies: const ['Lora'],
        textDirection: ui.TextDirection.ltr,
      );
      expect(tooWide, isFalse);

      final fitsSmall = MangaTypesetterService.allWordsFitOnSingleLine(
        text: 'Understood!',
        maxWidth: 90.0,
        fontSize: 6.0,
        fontWeight: FontWeight.w600,
        fontStyle: FontStyle.normal,
        lineHeight: 1.25,
        fontFamily: 'NotoSans',
        fallbackFamilies: const ['Lora'],
        textDirection: ui.TextDirection.ltr,
      );
      expect(fitsSmall, isTrue);
    });

    test('v2.1.6 enforces 8.0pt min font, 1.15 multi-line English line height, syllable hyphenation & renders narrow bubbles', () async {
      expect(MangaTypesetterService.minReadableFontSize, 8.0);
      expect(MangaTypesetterService.multiLineEnglishLineHeight, 1.15);

      final breaks = MangaTypesetterService.englishSyllableBreakIndices('Understood');
      expect(breaks, isNotEmpty);
      expect(breaks, contains(5)); // Under-stood

      final hyphenated = MangaTypesetterService.hyphenateOversizedWords(
        text: 'Got it. Understood.',
        maxWidth: 36.0,
        fontSize: 8.0,
        fontWeight: FontWeight.w600,
        fontStyle: FontStyle.normal,
        lineHeight: 1.15,
        fontFamily: 'NotoSans',
        fallbackFamilies: const ['Lora'],
        textDirection: ui.TextDirection.ltr,
      );
      expect(hyphenated, contains('-\n'));

      final lhMulti = MangaTypesetterService.resolveLineHeight(
        text: 'You changed a lot compared to a year ago.',
        isEnglish: true,
        isShoutOrBold: false,
        maxWidth: 55.0,
        fontSize: 8.0,
        fontWeight: FontWeight.w600,
        fontStyle: FontStyle.normal,
        fontFamily: 'NotoSans',
        fallbackFamilies: const ['Lora'],
        textDirection: ui.TextDirection.ltr,
      );
      expect(lhMulti, 1.15);

      final baseCanvas = img.Image(width: 160, height: 160);
      img.fill(baseCanvas, color: img.ColorRgb8(255, 255, 255));
      final rendered = await MangaTypesetterService().renderPage(
        baseImageBytes: Uint8List.fromList(img.encodePng(baseCanvas)),
        targetLanguage: 'English',
        regions: [
          MangaTextRegion(
            id: 'narrow_en',
            order: 1,
            ymin: 200,
            xmin: 350,
            ymax: 750,
            xmax: 620,
            type: TextRegionType.bubble,
            originalText: 'فهمیدم',
            translatedText: 'Got it. Understood.',
          ),
        ],
      );
      expect(rendered, isNotEmpty);
      expect(img.decodePng(rendered), isNotNull);
    });

    test('v2.2.0 normalizes Arabic ك/ي/ة to Persian ک/ی/ه and enforces 3.5px contrasting outlines', () async {
      expect(
        MangaTypesetterService.normalizePersianCharacters('مادوكا و علي در مدرسة'),
        'مادوکا و علی در مدرسه',
      );
      expect(
        polishPersianTypography('مادوكا با كسي'),
        'مادوکا با کسی',
      );
      expect(MangaTypesetterService.minOutlineStrokeWidth, 3.5);
      expect(
        MangaTypesetterService.resolveOutlineStrokeWidth(14.0, strong: true),
        greaterThanOrEqualTo(3.5),
      );
      expect(
        MangaTypesetterService.resolveContrastingOutline(const Color(0xFF111111)),
        const Color(0xFFFFFFFF),
      );
      expect(
        MangaTypesetterService.resolveContrastingOutline(const Color(0xFFFFFFFF)),
        const Color(0xFF000000),
      );

      final canvas = img.Image(width: 220, height: 140);
      img.fill(canvas, color: img.ColorRgb8(18, 18, 18));
      final rendered = await MangaTypesetterService().renderPage(
        baseImageBytes: Uint8List.fromList(img.encodePng(canvas)),
        targetLanguage: 'Persian',
        regions: [
          MangaTextRegion(
            id: 'title_norm',
            order: 1,
            ymin: 150,
            xmin: 150,
            ymax: 850,
            xmax: 850,
            type: TextRegionType.title,
            originalText: 'MADOKA',
            translatedText: 'مادوكا در شب',
            needsStrongOutline: true,
            isInvertedDarkBubble: true,
          ),
        ],
      );
      expect(rendered, isNotEmpty);
      expect(img.decodePng(rendered), isNotNull);
    });

    test('MangaMemoryService saves page PNGs, resumes without repeating done pages, and deletes', () async {
      final tempDir = await Directory.systemTemp.createTemp('hm_manga_mem_');
      addTearDown(() async {
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      });

      final mem = MangaMemoryService(directoryProvider: () async => tempDir);
      final p0Orig = Uint8List.fromList([1, 2, 3, 4, 5]);
      final p1Orig = Uint8List.fromList([6, 7, 8, 9, 10]);
      final p0Rendered = Uint8List.fromList([11, 12, 13, 14]);
      final pages = [
        MangaPageItem(pageIndex: 0, filename: 'p01.png', originalBytes: p0Orig),
        MangaPageItem(pageIndex: 1, filename: 'p02.png', originalBytes: p1Orig),
      ];

      final chapId = MangaMemoryService.buildChapterId('Real_Ch105', 2);
      final records = await mem.initializeChapterAssets(chapId, pages);
      final cp = MangaCheckpoint(
        chapterId: chapId,
        sourceFilename: 'Real_Ch105',
        totalPages: 2,
        completedPages: 0,
        pageStates: records,
        provider: 'gemini',
        modelId: 'gemini-3.5-flash-lite',
      );
      await mem.saveCheckpoint(cp);

      // Page 0 completes; page 1 later hits 429 quota
      pages[0].status = MangaPageStatus.done;
      pages[0].renderedBytes = p0Rendered;
      await mem.saveCompletedPageAndCheckpoint(checkpoint: cp, page: pages[0]);

      cp.status = MangaCheckpointStatus.pausedQuota;
      await mem.saveCheckpoint(cp);

      final listed = await mem.listCheckpoints(resumableOnly: true);
      expect(listed.length, 1);
      expect(listed.first.completedPages, 1);
      expect(listed.first.totalPages, 2);
      expect(listed.first.status, MangaCheckpointStatus.pausedQuota);

      final restored = await mem.loadCheckpointPages(listed.first);
      expect(restored.length, 2);
      expect(restored[0].status, MangaPageStatus.done);
      expect(restored[0].renderedBytes, p0Rendered);
      expect(restored[1].status, MangaPageStatus.pending);
      expect(restored[1].originalBytes, p1Orig);

      await mem.deleteCheckpoint(chapId);
      expect(await mem.loadCheckpoint(chapId), isNull);
    });

    test('polishPersianTypography shields [[IMAGE_N]] placeholders and prompt includes instructions', () {
      final promptWithImages = SimpleAiClient.buildDefaultSystemPrompt(
        targetLang: 'fa',
        targetName: 'Persian',
        hasImagePlaceholders: true,
      );
      expect(promptWithImages, contains('[[IMAGE_0]]'));

      final polished = polishPersianTypography(
        'متن با 2 عدد قبل از تصویر\n[[IMAGE_0]]\nو توضیح شکل 1 بعدی [[IMAGE_۱۲]].',
      );
      expect(polished, contains('[[IMAGE_0]]'));
      expect(polished, contains('[[IMAGE_12]]'));
      expect(polished, contains('۲'));
      expect(polished, contains('۱'));
    });

    test('MangaCleanerService.testInpaintingConnection prioritizes custom model and surfaces 429 limit:0 cleanly', () async {
      final requestedUrls = <String>[];
      final cleaner = MangaCleanerService(
        dioFactory: () {
          final dio = Dio();
          dio.httpClientAdapter = _FakeInpaintHttpAdapter((options) {
            requestedUrls.add(options.uri.toString());
            if (options.uri.toString().contains('gemini-custom-test-model')) {
              return ResponseBody.fromString(
                jsonEncode({
                  'candidates': [
                    {
                      'content': {
                        'parts': [
                          {
                            'inlineData': {
                              'mimeType': 'image/png',
                              'data': base64Encode([137, 80, 78, 71]),
                            },
                          },
                        ],
                      },
                    },
                  ],
                }),
                200,
                headers: {
                  Headers.contentTypeHeader: ['application/json'],
                },
              );
            }
            return ResponseBody.fromString(
              jsonEncode({
                'error': {
                  'message': 'Quota exceeded for quota metric, limit: 0',
                },
              }),
              429,
              headers: {
                Headers.contentTypeHeader: ['application/json'],
              },
            );
          });
          return dio;
        },
      );

      final okMsg = await cleaner.testInpaintingConnection(
        inpaintEngine: InpaintEngineType.geminiAuto,
        inpaintApiKey: 'AIzaSyDummyKeyValueForTest',
        inpaintModelId: 'gemini-custom-test-model',
      );
      expect(okMsg, contains('gemini-custom-test-model'));
      expect(requestedUrls.first, contains('gemini-custom-test-model:generateContent'));

      await expectLater(
        () => cleaner.testInpaintingConnection(
          inpaintEngine: InpaintEngineType.geminiAuto,
          inpaintApiKey: 'AIzaSyDummyKeyValueForTest',
          inpaintModelId: 'gemini-quota-zero-model',
        ),
        throwsA(
          predicate<Object>((e) => e.toString().contains('429 limit: 0')),
        ),
      );
    });

    test('v2.4.0 cleanExportText strips AI dashes/underscores, fixes Ezafe, preserves URLs & detects >60% Latin', () {
      const sample =
          '--- \n'
          'همه ای درباره ای اندیشه ای _بزرگ_ — با كسي — گفتگو کردند ___ https://example.com/a_b\n'
          '___';
      final polished = cleanExportText(sample, isRtl: true);
      expect(polished, isNot(contains('---')));
      expect(polished, isNot(contains('___')));
      expect(polished, isNot(contains(' _بزرگ_ ')));
      expect(polished, isNot(contains(' — ')));
      expect(polished, contains('همه\u200Cی'));
      expect(polished, contains('درباره\u200Cی'));
      expect(polished, contains('اندیشه\u200Cی'));
      expect(polished, contains('کسی'));
      expect(polished, contains('https://example.com/a_b'));

      // >60% untranslated Latin detection for Persian target
      expect(
        hasExcessiveUntranslatedLatin(
          'The human spirit was left untouched in translation.',
          source: 'The human spirit was left untouched in translation.',
          targetLang: 'fa',
        ),
        isTrue,
      );
      expect(
        hasExcessiveUntranslatedLatin(
          'روح انسان در این جهان پیچیده دست‌نخورده باقی ماند.',
          source: 'The human spirit remained untouched in this complex world.',
          targetLang: 'fa',
        ),
        isFalse,
      );

      // v2.4.3 line-level English leak check (ignores (Aengus)/(Sidhe)/footnotes/URLs/code/Roman)
      const mixedPoem =
          'به سوی روشنای غروب\n'
          'Into The Twilight\n'
          'در کنار آنگوس (Aengus) و ارواح (Sidhe) ایستادیم.\n'
          'The Polar Dragon slept,\n'
          'Above its cloudy rim;\n'
          'Heaven\n'
          'IV\n'
          'توضیح [[FOOTNOTE: The Sidhe]] و کد `parseLine()` در https://example.com';
      final leaked = findUntranslatedLatinLineIndices(
        mixedPoem,
        targetLang: 'fa',
      );
      expect(leaked, [1, 3, 4, 5]);

      // Ensure joined Persian words ending in ه+ای/ه+ام (آواهای، الهام، ابهام، سهام)
      // are never wrongly split by ZWNJ while spaced 'رفته ام' / 'دیده ای' still join.
      final zwnjChecked = polishPersianTypography(
        'آواهای جاودان و الهام و ابهام و سهام، رفته ام و دیده ای',
      );
      expect(zwnjChecked, contains('آواهای'));
      expect(zwnjChecked, contains('الهام'));
      expect(zwnjChecked, contains('ابهام'));
      expect(zwnjChecked, contains('سهام'));
      expect(zwnjChecked, contains('رفته\u200Cام'));
      expect(zwnjChecked, contains('دیده\u200Cای'));

      // v2.6.0 malformed footnote artifact cleanup + overload/safety classification + numbered English leaks
      final cleanedGloss = polishPersianTypography(
        'در افسانه‌ی [[Tir na nóg :Persian یا ]] و متن [[FOOTNOTE: توضیح درست]] و [[IMAGE_0]]',
      );
      expect(cleanedGloss, isNot(contains(':Persian')));
      expect(cleanedGloss, isNot(contains('[[Tir')));
      expect(cleanedGloss, contains('[[FOOTNOTE: توضیح درست]]'));
      expect(cleanedGloss, contains('[[IMAGE_0]]'));
      expect(cleanedGloss.replaceAll('[[FOOTNOTE: توضیح درست]]', '').replaceAll('[[IMAGE_0]]', ''), isNot(contains('[[')));
      expect(cleanedGloss.replaceAll('[[FOOTNOTE: توضیح درست]]', '').replaceAll('[[IMAGE_0]]', ''), isNot(contains(']]')));

      const numberedLeaks = 'IV. Heaven\n1. God\nسلام دنیا';
      expect(findUntranslatedLatinLineIndices(numberedLeaks, targetLang: 'fa'), [0, 1]);

      expect(
        SimpleAiClient.isTransientOverloadError(const AiHttpException(503, 'Model overloaded')),
        isTrue,
      );
      expect(
        SimpleAiClient.isContentSafetyError(Exception('مدل Gemini خروجی را متوقف کرد (PROHIBITED_CONTENT).')),
        isTrue,
      );
    });
  });

  group('v1.0.0 Persian diacritics, superscript anchoring & target-language punctuation', () {
    test('polishPersianTypography strips stray vowel diacritics while preserving ZWNJ and Shadda', () {
      const noisyPersian =
          'روی گورِ خفته، بر فرازِ تپه، قلبِ سردِ سینه‌هامان مِی‌تَپید؛ '
          'آن مکانِ مقدّس و عَظیم در خَاطِرهامان ماند و سَرِ انجام بَرخاست.';
      final polished = polishPersianTypography(noisyPersian);

      // Vowel diacritics (\u064E-\u0650, \u0652, \u064B-\u064D, \u0670) removed
      expect(polished.contains(RegExp(r'[\u064B-\u0650\u0652\u0670]')), isFalse);
      // Clean intact words & essential ZWNJ / Shadda retained
      expect(polished, contains('گور خفته'));
      expect(polished, contains('فراز تپه'));
      expect(polished, contains('قلب سرد'));
      expect(polished, contains('سینه‌هامان'));
      expect(polished, contains('می‌تپید'));
      expect(polished, contains('مقدّس'));

      const zwnjCase = 'اوست که می‌خواهد کتابِ ارزشمندِ مرا بخواند.';
      final zwnjPolished = polishPersianTypography(zwnjCase);
      expect(zwnjPolished, contains('می\u200Cخواهد'));
      expect(zwnjPolished, contains('کتاب ارزشمند'));
    });

    test('polishPersianTypography and cleanExportText tighten spaces around superscript footnotes', () {
      final res = polishPersianTypography('در گورِ خاموش \u00B9 چنین نوشته شده است\u00B2 .');
      expect(res, contains('گور خاموش\u00B9'));
      expect(res, contains('است\u00B2.'));
      expect(res, isNot(contains(' \u00B9')));
      expect(res, isNot(contains('\u00B2 .')));
    });

    test('SimpleAiClient.buildDefaultSystemPrompt adapts punctuation for all target languages', () {
      final faPrompt = SimpleAiClient.buildDefaultSystemPrompt(
        targetLang: 'fa',
        targetName: 'Persian',
      );
      expect(faPrompt, contains('WITHOUT unnecessary vowel diacritics'));
      expect(faPrompt, contains('Anchor every footnote marker immediately after its word/punctuation'));

      for (final entry in [('fr', 'French'), ('de', 'German'), ('ja', 'Japanese')]) {
        final prompt = SimpleAiClient.buildDefaultSystemPrompt(
          targetLang: entry.$1,
          targetName: entry.$2,
        );
        expect(prompt, contains('natural, uncensored ${entry.$2}'));
        expect(prompt, contains('ALWAYS adapt ALL punctuation'));
        expect(prompt, contains("${entry.$2}'s natural grammar and typography"));
        expect(prompt, contains('tightly anchored immediately next to its word/punctuation'));
        expect(prompt, contains('OCR homoglyph'));
        expect(prompt, contains('100% consistent across all pages'));
        expect(prompt, isNot(contains('گورِ')));
      }
    });
  });

  group('v1.0.1 Universal Multilingual Punctuation & OCR Consistency', () {
    test('cleanExportText applies native punctuation for fa, ar, en, de, fr, es, ru, zh, ja, ko and tightens superscripts', () {
      // Arabic: preserves Arabic ك/ي/ة, uses ، ؛ ؟ «...», strips stray short vowels
      final arOut = cleanExportText(
        'قال الكاتب : "مرحبا بكم في مَكْتَبَة" ? هذه تجربة \u00B9 .',
        isRtl: true,
        targetLang: 'ar',
      );
      expect(arOut, contains('ك'));
      expect(arOut, contains('ي'));
      expect(arOut, contains('«مرحبا بكم في مكتبة»؟'));
      expect(arOut, contains('تجربة\u00B9.'));
      expect(arOut.contains(RegExp(r'[\u064B-\u0650\u0652\u0670]')), isFalse);

      // English: strips leaked Persian commas/semicolons, tightens superscripts
      final enOut = cleanExportText(
        'Hello ، world ؛ how are you ؟ "Fine" \u00B9 .',
        targetLang: 'en',
      );
      expect(enOut, 'Hello, world; how are you? "Fine"\u00B9.');

      // German: native „...“ quotes, strips leaked Arabic commas
      final deOut = cleanExportText(
        'Hallo ، Welt ! "Guten Tag" \u00B9 .',
        targetLang: 'de',
      );
      expect(deOut, 'Hallo, Welt! \u201EGuten Tag\u201C\u00B9.');

      // French: native « ... » guillemets and thin no-break space semantics without breaking 12:30 or URLs
      final frOut = cleanExportText(
        'Bonjour ، monde ! "Salut" ; ça va ? Rendez-vous à 12:30 sur https://example.com \u00B9 .',
        targetLang: 'fr',
      );
      expect(frOut, contains('Bonjour, monde\u202F!'));
      expect(frOut, contains('«\u202FSalut\u202F»\u202F;'));
      expect(frOut, contains('ça va\u202F?'));
      expect(frOut, contains('12:30'));
      expect(frOut, contains('https://example.com\u00B9.'));

      // Spanish: cleans inverted ¿/¡ spacing
      final esOut = cleanExportText(
        '¿ Hola ، amigo ? ¡ Bienvenidos !',
        targetLang: 'es',
      );
      expect(esOut, '¿Hola, amigo? ¡Bienvenidos!');

      // Russian: native «...» guillemets and keeps Russian — dash intact
      final ruOut = cleanExportText(
        'Привет ، мир ! "Тест" — хорошо \u00B9 .',
        targetLang: 'ru',
      );
      expect(ruOut, 'Привет, мир! «Тест» — хорошо\u00B9.');

      // Chinese & Japanese: full-width CJK punctuation while keeping decimals & URLs safe
      final zhOut = cleanExportText(
        '你好 , 世界 ! "再见" . 价格 3.14 元 \u00B9 .',
        targetLang: 'zh',
      );
      expect(zhOut, '你好，世界！「再见」。价格 3.14 元\u00B9。');

      final jaOut = cleanExportText(
        'こんにちは , 世界 ? "さようなら" !',
        targetLang: 'ja',
      );
      expect(jaOut, 'こんにちは、世界？「さようなら」！');

      // Korean: removes leaked Persian punctuation and normalizes bracket spaces
      final koOut = cleanExportText(
        '안녕하세요 ، 세계 ! 「 제목 」 \u00B9 .',
        targetLang: 'ko',
      );
      expect(koOut, '안녕하세요, 세계! 「제목」\u00B9.');
    });

    test('SimpleAiClient.buildDefaultSystemPrompt includes language-specific punctuation and OCR consistency rules', () {
      expect(
        SimpleAiClient.buildDefaultSystemPrompt(targetLang: 'fa', targetName: 'Persian'),
        contains('OCR homoglyph'),
      );
      expect(
        SimpleAiClient.buildDefaultSystemPrompt(targetLang: 'fr', targetName: 'French'),
        contains('French guillemets'),
      );
      expect(
        SimpleAiClient.buildDefaultSystemPrompt(targetLang: 'de', targetName: 'German'),
        contains('German quotation marks'),
      );
      expect(
        SimpleAiClient.buildDefaultSystemPrompt(targetLang: 'zh', targetName: 'Chinese'),
        contains('CJK full-width punctuation'),
      );
      expect(
        SimpleAiClient.buildDefaultSystemPrompt(targetLang: 'ar', targetName: 'Arabic'),
        contains('Arabic punctuation'),
      );
    });
  });
}

class _FakeInpaintHttpAdapter implements HttpClientAdapter {
  final ResponseBody Function(RequestOptions options) handler;

  _FakeInpaintHttpAdapter(this.handler);

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async =>
      handler(options);

  @override
  void close({bool force = false}) {}
}
