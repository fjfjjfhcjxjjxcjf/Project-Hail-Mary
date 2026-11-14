import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/foundation.dart';
import 'package:dio/dio.dart';
import 'package:logger/logger.dart';

import '../../domain/entities/ai_provider.dart';
import '../../domain/entities/translation_job.dart';
import '../../domain/entities/glossary.dart';
import '../../../../core/errors/app_failure.dart';
import '../../../../core/errors/error_handler.dart';
import '../../../../core/network/response_parser.dart';
import '../../../../core/debug/debug_log.dart';
import '../services/glossary_service.dart';

/// Polish Persian typography according to publishing standards:
/// - Replaces English straight/curly quotes with Persian guillemets «...»
/// - Converts English question marks (?) to Persian (؟)
/// - Converts English semicolons (;) to Persian (؛)
/// - Converts ASCII ellipses (...) to unicode ellipsis (…)
/// - Converts commas to Persian commas (،) in Persian text contexts
/// - Inserts zero-width non-joiner (\u200C) for mi/nemi verb prefixes, plural ha,
///   comparatives (tar/tarin), and past participle verbal suffixes (he + am/i/ast...)
/// - Cleans improper spacing around Persian punctuation marks
String polishPersianTypography(String text) {
  if (text.isEmpty) return text;
  // If text contains no RTL/Persian characters, return as-is
  final bool hasPersian = RegExp(
    r'[\u0600-\u06FF\u0750-\u077F\u08A0-\u08FF\uFB50-\uFDFF\uFE70-\uFEFF]',
  ).hasMatch(text);
  if (!hasPersian) return text;

  const zwnj = '\u200C';
  var t = text;

  // 1. Replace quotes with Persian guillemets «...»
  t = t.replaceAllMapped(
    RegExp(r'["“]([^"”\r\n]{1,300})["”]'),
    (m) => '«${m.group(1)}»',
  );

  // 2. Question mark to Persian
  t = t.replaceAll('?', '؟');

  // 3. Semicolon to Persian
  t = t.replaceAll(';', '؛');

  // 4. Ellipsis
  t = t.replaceAll(RegExp(r'\.{3,}'), '…');

  // 5. Persian commas around Persian letters
  t = t.replaceAllMapped(
    RegExp(r'([\u0600-\u06FF])\s*,\s*'),
    (m) => '${m.group(1)}، ',
  );
  t = t.replaceAllMapped(
    RegExp(r',\s*([\u0600-\u06FF])'),
    (m) => '، ${m.group(1)}',
  );

  // 6. Half-spaces (ZWNJ) for verb prefixes: می / نمی
  t = t.replaceAllMapped(
    RegExp(r'(^|\s)(می|نمی)\s+([\u0600-\u06FF])'),
    (m) => '${m.group(1)}${m.group(2)}$zwnj${m.group(3)}',
  );

  // 7. Half-spaces (ZWNJ) for plural 'ها'
  t = t.replaceAllMapped(
    RegExp(r'([\u0600-\u06FF])\s+(ها|های|هایی|هایم|هایت|هایش|هایمان|هایتان|هایشان)(\s|[.,!؟؛«»…\-–]|$)'),
    (m) => '${m.group(1)}$zwnj${m.group(2)}${m.group(3)}',
  );

  // 8. Half-spaces (ZWNJ) for comparatives: تر / ترین
  t = t.replaceAllMapped(
    RegExp(r'([\u0600-\u06FF])\s+(تر|ترین|تری)(\s|[.,!؟؛«»…\-–]|$)'),
    (m) => '${m.group(1)}$zwnj${m.group(2)}${m.group(3)}',
  );

  // 9. Half-spaces (ZWNJ) for past participles ending with 'ه' + auxiliary verbs (ام, ای, است, ایم, اید, اند)
  t = t.replaceAllMapped(
    RegExp(r'([\u0600-\u06FF]ه)\s+(ام|ای|است|ایم|اید|اند)(\s|[.,!؟؛«»…\-–]|$)'),
    (m) => '${m.group(1)}$zwnj${m.group(2)}${m.group(3)}',
  );
  // Universal attached perfect participle enclitics without space (e.g. کردهام -> کرده‌ام, دیدهایم -> دیده‌ایم)
  t = t.replaceAllMapped(
    RegExp(r'([\u0600-\u06FF]ه)(ام|ای|است|ایم|اید|اند)(\s|[.,!؟؛«»…\-–]|$)'),
    (m) => '${m.group(1)}$zwnj${m.group(2)}${m.group(3)}',
  );

  // 10. Clean improper spacing before/after punctuation
  t = t.replaceAllMapped(RegExp(r'\s+([،؛.؟!…»])'), (m) => m.group(1)!);
  t = t.replaceAllMapped(RegExp(r'([«])\s+'), (m) => m.group(1)!);
  t = t.replaceAllMapped(
    RegExp(r'([،؛؟!…»])(?=[\u0600-\u06FF])'),
    (m) => '${m.group(1)} ',
  );

  // 11. Mandatory cleanup for leftover segment markers and rogue brackets
  t = t.replaceAll(
    RegExp(r'<{2,}\d*>{0,}|>{2,}|\[\[\d+\]\]|\[SEG[_\-\s]*\d+\]'),
    '',
  );

  // 12. Fix rogue digit 1 in dialogue clauses (e.g. «بله» 1 گفتم -> «بله» — گفتم)
  t = t.replaceAllMapped(
    RegExp(r'([»\.\!\؟])\s+1\s+'),
    (m) => '${m.group(1)} — ',
  );
  t = t.replaceAllMapped(
    RegExp(r'(\s+)1(\s+)(?=[گفت|پرسید|پاسخ|جواب|افزود])'),
    (m) => '${m.group(1)}—${m.group(2)}',
  );



  // 14. Strip digital converter/piracy watermarks universally
  t = t.replaceAll(
    RegExp(
      r'\b(ePub\s*(base)?\s*r\d+(\.\d+)?|Titivillus|تیتیویلوس|z-?library|1lib(\.\w+)?|calibre|Editor\s*digital|Digital\s*editor|ویرایشگر\s*دیجیتال|\d{1,2}[\./-]\d{1,2}[\./-]\d{2,4})\b',
      caseSensitive: false,
    ),
    '',
  );

  // 15. Spanish mid-sentence dialogue dashes & attribution normalizer
  // Convert Spanish mid-sentence interruption dashes:
  // e.g. — نه یکی و نه دیگری - گفتم - تو تناسخ خواهی شد -> — گفتم: «نه یکی و نه دیگری تو تناسخ خواهی شد»
  t = t.replaceAllMapped(
    RegExp(
      r'^[—\-]\s*(.+?)\s*[—\-]\s*(گفتم|گفتی|گفت|پرسیدم|پرسیدی|پرسید|پاسخ دادم|پاسخ داد|جواب دادم|جواب داد|اضافه کردم|لکنت کردی|با لکنت گفتی|با لکنت پرسیدی|تاتار گفتی|تپاندی|اصرار کردی|توضیح دادم)[—\-\s]+(.+)$',
    ),
    (m) {
      var v = m.group(2)!;
      if (v == 'تاتار گفتی' || v == 'تپاندی' || v == 'لکنت کردی') v = 'با لکنت گفتی';
      return '— $v: «${m.group(1)} ${m.group(3)}»';
    },
  );

  // Trailing dialogue dashes:
  // e.g. — تو از کجا میآیی؟ — گفتی -> — گفتی: «تو از کجا میآیی؟»
  t = t.replaceAllMapped(
    RegExp(
      r'^[—\-]?\s*«?([^»\n]+?)»?\s*[—\-,،]\s*(گفتم|گفتی|گفت|پرسیدم|پرسیدی|پرسید|پاسخ دادم|پاسخ داد|جواب دادم|جواب داد|اضافه کردم|لکنت کردی|با لکنت گفتی|با لکنت پرسیدی|تاتار گفتی|تپاندی|اصرار کردی)[\.\s]*$',
    ),
    (m) {
      var v = m.group(2)!;
      if (v == 'تاتار گفتی' || v == 'تپاندی' || v == 'لکنت کردی') v = 'با لکنت گفتی';
      return '— $v: «${m.group(1)}»';
    },
  );

  // Inverted dialogue: «یک تخم کیهانی.» پاسخ دادم. «اکنون وقت آن است...»
  t = t.replaceAllMapped(
    RegExp(
      r'^(—\s*)?«([^»]+)»\s*(گفتم|گفتی|گفت|پرسیدم|پرسیدی|پرسید|پاسخ دادم|پاسخ داد|جواب دادم|جواب داد|اضافه کردم|زمزمه کردم|نالیدم)[\.\،\:]\s*«([^»]+)»',
    ),
    (m) => '— ${m.group(3)}: «${m.group(2)} ${m.group(4)}»',
  );

  // Single trailing quotes: «صبر کن، چه؟» پرسیدی. -> — پرسیدی: «صبر کن، چه؟»
  t = t.replaceAllMapped(
    RegExp(
      r'^(—\s*)?«([^»]+)»\s*(گفتم|گفتی|گفت|پرسیدم|پرسیدی|پرسید|پاسخ دادم|پاسخ داد|جواب دادم|جواب داد|اضافه کردم|زمزمه کردم|نالیدم)[\.\،\:]?\s*$',
    ),
    (m) => '— ${m.group(3)}: «${m.group(2)}»',
  );

  // 16. Fix awkward literal translation calques in dialogues
  t = t.replaceAll('تاتار گفتی', 'با لکنت گفتی');
  t = t.replaceAll('کتک خوردی', 'با بهت و درماندگی');
  t = t.replaceAll('تپاندی', 'با لکنت گفتی');
  t = t.replaceAll('لکنت کردی', 'با لکنت گفتی');
  t = t.replaceAll('اصرار برنیک لینکون', 'آبراهام لینکلن');

  // 17. Convert Western digits (0-9) to Persian digits (۰-۹) in Persian text
  const westernDigits = '0123456789';
  const persianDigits = '۰۱۲۳۴۵۶۷۸۹';
  for (int i = 0; i < 10; i++) {
    t = t.replaceAll(westernDigits[i], persianDigits[i]);
  }

  return t.trim();
}

/// Master literary Persian translation prompt (concise high-speed publishing standard)
const String kMasterLiteraryPersianPrompt = '''
شما یک مترجم ارشد ادبی زبان فارسی هستید. متن‌ها را به فارسی روان، فصیح و بی‌نقص ترجمه کنید.
دستورالعمل‌های حیاتی:
۱. نشانگرهای بخش‌بندی ([[0]]، [[1]]، ...) را دقیقا به همان ترتیب حفظ کنید.
۲. نثر طبیعی فارسی به کار ببرید؛ ترجمه تحت‌اللفظی ممنوع است. ساختار دیالوگ‌ها را با خط تیره (—) و گیومه «...» منظم آرایش دهید.
۳. متن را کامل، بدون سانسور، تلخیص یا حذف ترجمه کنید.
۴. واترماک‌ها و اضافات دیجیتال (ePub، Titivillus، Calibre) را کاملا حذف کنید.
۵. رسم‌الخط معیار، نیم‌فاصله‌ها و ارقام فارسی را رعایت کنید.
خروجی فقط شامل قطعات ترجمه‌شده باشد.
''';

/// Detailed result of a batched translation operation
class BatchTranslationResult {
  final List<String> translations;
  final int aiCount;
  final int fallbackCount;
  final String modelUsed;

  const BatchTranslationResult({
    required this.translations,
    this.aiCount = 0,
    this.fallbackCount = 0,
    this.modelUsed = '',
  });
}

abstract class TranslationDataSource {
  Future<String> translateChunk({
    required String text,
    required String sourceLanguage,
    required String targetLanguage,
    required TranslationProfile profile,
    required AiProvider provider,
    String customPrompt = '',
    List<GlossaryEntry> glossary = const [],
    String previousContext = '',
    CancelToken? cancelToken,
  });
  Stream<String> translateChunkStream({
    required String text,
    required String sourceLanguage,
    required String targetLanguage,
    required TranslationProfile profile,
    required AiProvider provider,
    String customPrompt = '',
    CancelToken? cancelToken,
  });
  Future<BatchTranslationResult> translateBatch({
    required List<String> texts,
    required String sourceLanguage,
    required String targetLanguage,
    required TranslationProfile profile,
    required AiProvider provider,
    String customPrompt = '',
    List<GlossaryEntry> glossary = const [],
    String previousContext = '',
    void Function(int batchIndex, String translated)? onBlockProgress,
    CancelToken? cancelToken,
  });
  Future<List<String>> translateWithGoogleFreeParallel({
    required List<String> texts,
    required String sourceLanguage,
    required String targetLanguage,
    int concurrency = 10,
  });
  Future<String> extractTextFromImage({
    required String base64Image,
    required AiProvider provider,
    CancelToken? cancelToken,
  });
  Future<String> translateMangaVisionPage({
    required Uint8List imageBytes,
    required AiProvider provider,
    String targetLanguage = 'fa',
    CancelToken? cancelToken,
  });
}

class TranslationDataSourceImpl implements TranslationDataSource {
  final GlossaryService _glossaryService = GlossaryService();

  TranslationDataSourceImpl() {
    _glossaryService.init();
  }
  final Logger _logger = Logger(printer: PrettyPrinter(methodCount: 0));

  // Persistent connection cache for persistent HTTP/2 connection pooling
  static final Map<String, Dio> _clientCache = {};

  static Dio getOrCreateClient(AiProvider provider) {
    final cleanBase = provider.baseUrl.trim().isNotEmpty
        ? provider.baseUrl.trim()
        : _resolveDefaultBaseUrl(provider.type);
    final apiKey = provider.apiKey.trim();
    final cacheKey = '${provider.type.name}_${cleanBase}_$apiKey';

    if (_clientCache.containsKey(cacheKey)) {
      return _clientCache[cacheKey]!;
    }

    final headers = <String, String>{
      'Content-Type': 'application/json',
      if (apiKey.isNotEmpty) 'Authorization': 'Bearer $apiKey',
    };

    final dio = Dio(
      BaseOptions(
        baseUrl: cleanBase,
        connectTimeout: const Duration(seconds: 12),
        receiveTimeout: const Duration(seconds: 45),
        persistentConnection: true,
        headers: headers,
      ),
    );
    _clientCache[cacheKey] = dio;
    return dio;
  }

  static Future<void> prewarm(AiProvider provider) async {
    try {
      final dio = getOrCreateClient(provider);
      await dio.request(
        '',
        options: Options(
          method: 'HEAD',
          validateStatus: (_) => true,
          sendTimeout: const Duration(seconds: 2),
          receiveTimeout: const Duration(seconds: 2),
        ),
      );
    } catch (_) {}
  }

  Dio _createClient(AiProvider provider) {
    return getOrCreateClient(provider);
  }

  @override
  Future<String> translateChunk({
    required String text,
    required String sourceLanguage,
    required String targetLanguage,
    required TranslationProfile profile,
    required AiProvider provider,
    String customPrompt = '',
    List<GlossaryEntry> glossary = const [],
    String previousContext = '',
    CancelToken? cancelToken,
  }) async {
    final startTime = DateTime.now();
    dlog(
      'DS',
      'translateChunk ENTRY — provider=${provider.name}, text=${text.length} chars [T+0ms]',
    );

    // Google Free uses a completely different API
    if (provider.type == ProviderType.googleFree) {
      final res = await _translateWithGoogleFree(text, sourceLanguage, targetLanguage);
      return polishPersianTypography(res);
    }

    if (provider.selectedModel.isEmpty) {
      dlog(
        'DS',
        '  ABORT: no model selected [T+${DateTime.now().difference(startTime).inMilliseconds}ms]',
      );
      throw const AppFailure.translation(
        message:
            'No model selected. Please select a model in Provider settings.',
      );
    }

    final dio = _createClient(provider);
    try {
      final systemPrompt = _buildSystemPrompt(
        profile: profile,
        sourceLanguage: sourceLanguage,
        targetLanguage: targetLanguage,
        customPrompt: customPrompt,
        glossary: glossary,
        providerCustomPrompt: '', // Global prompt now handled via settingsProvider
      );
      dlog(
        'DS',
        '  system prompt: ${systemPrompt.length} chars [T+${DateTime.now().difference(startTime).inMilliseconds}ms]',
      );

      final userContent = previousContext.isNotEmpty
          ? 'Previous context for continuity:\n$previousContext\n\n---\n\nText to translate:\n$text'
          : text;

      final isGoogle = provider.type == ProviderType.gemini ||
          provider.type == ProviderType.googleAI ||
          provider.baseUrl.contains('generativelanguage.googleapis.com');
      final cleanBaseUrl = provider.baseUrl.trim().replaceAll(RegExp(r'/+$'), '');
      final isGoogleOpenAi = cleanBaseUrl.endsWith('/v1beta/openai') || cleanBaseUrl.endsWith('/openai');
      final isGoogleNative = isGoogle && !isGoogleOpenAi;

      final String postUrl;
      final dynamic effectiveBody;
      final Map<String, dynamic> customHeaders;

      if (isGoogleNative) {
        // Native Google Gemini / Google AI Studio endpoint
        var model = provider.selectedModel.trim().isNotEmpty
            ? provider.selectedModel.trim()
            : 'gemini-2.5-flash';
        if (model.contains('gemini-3.8')) {
          model = 'gemini-2.5-flash';
        }
        final cleanModel = model.startsWith('models/')
            ? model.substring('models/'.length)
            : model;
        postUrl =
            'https://generativelanguage.googleapis.com/v1beta/models/$cleanModel:generateContent?key=${provider.apiKey.trim()}';
        customHeaders = {'Content-Type': 'application/json'};
        effectiveBody = {
          if (systemPrompt.isNotEmpty)
            'systemInstruction': {
              'parts': [
                {'text': systemPrompt}
              ]
            },
          'contents': [
            {
              'parts': [
                {'text': userContent}
              ]
            }
          ]
        };
      } else if (isGoogle && isGoogleOpenAi) {
        final effectiveBase = cleanBaseUrl.isNotEmpty
            ? cleanBaseUrl
            : 'https://generativelanguage.googleapis.com/v1beta/openai';
        postUrl = '$effectiveBase/chat/completions';
        customHeaders = {
          'Authorization': 'Bearer ${provider.apiKey.trim()}',
          'Content-Type': 'application/json',
        };
        effectiveBody = _buildChatRequest(
          provider: provider,
          systemPrompt: systemPrompt,
          userContent: userContent,
          stream: false,
        );
      } else {
        final endpoint = _chatEndpoint(provider);
        postUrl = cleanBaseUrl.isNotEmpty ? '$cleanBaseUrl$endpoint' : endpoint;
        customHeaders = {
          if (provider.apiKey.isNotEmpty) 'Authorization': 'Bearer ${provider.apiKey.trim()}',
          'Content-Type': 'application/json',
          if (provider.type == ProviderType.openrouter || cleanBaseUrl.contains('openrouter.ai')) ...{
            'HTTP-Referer': 'https://holkimanyus.app',
            'X-Title': 'Holkimanyus',
          },
        };
        effectiveBody = _buildChatRequest(
          provider: provider,
          systemPrompt: systemPrompt,
          userContent: userContent,
          stream: false,
        );
      }

      dlog('DS', '  POST url: $postUrl');
      dlog('DS', '  model: ${provider.selectedModel}');

      Response<Map<String, dynamic>> response;
      int retry429Count = 0;
      while (true) {
        try {
          response = await dio
              .post<Map<String, dynamic>>(
                postUrl,
                data: effectiveBody,
                cancelToken: cancelToken,
                options: Options(
                  headers: customHeaders,
                  receiveTimeout: const Duration(seconds: 45),
                  sendTimeout: const Duration(seconds: 12),
                ),
              )
              .timeout(const Duration(seconds: 45));
          break;
        } on DioException catch (dioErr) {
          if (dioErr.response?.statusCode == 429 && retry429Count < 1) {
            retry429Count++;
            dlog('DS', 'translateChunk HTTP 429 Rate Limit. 1 immediate retry...');
            continue;
          }
          rethrow;
        }
      }

      // TEMPORARY DEBUG: Log the response
      dlog('DS', '[DEBUG] RESPONSE:');
      dlog('DS', '[DEBUG]   status: ${response.statusCode}');
      dlog('DS', '[DEBUG]   body: ${response.data}');
      dlog(
        'DS',
        '  dio.post() COMPLETED [T+${DateTime.now().difference(startTime).inMilliseconds}ms]',
      );

      dlog('DS', '  RESPONSE:');
      dlog('DS', '    status: ${response.statusCode}');
      dlog('DS', '    body: ${response.data}');

      final data = ResponseParser.asMap(response.data);
      if (data == null) {
        dlog('DS', '  FAIL: empty response data');
        throw const AppFailure.translation(message: 'Empty response');
      }

      dlog('DS', '  ABOUT TO PARSE response...');
      var result = _parseChatResponse(data, provider)
          .replaceAll(RegExp(r'<think>.*?</think>', dotAll: true), '')
          .replaceAll(RegExp(r'<thought>.*?</thought>', dotAll: true), '')
          .trim();
      dlog('DS', '  PARSE COMPLETED: ${result.length} chars');

      // Detect LLM refusal — do NOT overwrite the book paragraph with the refusal.
      // Retry once with a stricter translation prompt.
      if (_isRefusal(result)) {
        dlog('DS', '  WARNING: LLM refusal detected! Text: ${result.substring(0, result.length.clamp(0, 100))}');
        final dynamic retryBody;
        if (isGoogleNative) {
          retryBody = {
            'contents': [
              {
                'role': 'user',
                'parts': [
                  {
                    'text':
                        'System Instruction: ${_strictRetryPrompt(customPrompt)}\n\nTranslate the following text to $targetLanguage:\n\n$text'
                  }
                ]
              }
            ],
            'generationConfig': {
              'temperature': 0.3,
            }
          };
        } else {
          final retryPrompt = _buildSystemPrompt(
            profile: profile,
            sourceLanguage: sourceLanguage,
            targetLanguage: targetLanguage,
            customPrompt: _strictRetryPrompt(customPrompt),
            glossary: glossary,
            providerCustomPrompt: '',
          );
          retryBody = _buildChatRequest(
            provider: provider,
            systemPrompt: retryPrompt,
            userContent: userContent,
            stream: false,
          );
        }
        try {
          final retryResponse = await dio.post<Map<String, dynamic>>(
            postUrl,
            data: retryBody,
            cancelToken: cancelToken,
            options: Options(
              headers: customHeaders,
              receiveTimeout: const Duration(seconds: 45),
              sendTimeout: const Duration(seconds: 12),
            ),
          );
          final retryData = ResponseParser.asMap(retryResponse.data);
          if (retryData == null) throw Exception('Empty retry response');
          final retryResult = _parseChatResponse(retryData, provider);
          if (!_isRefusal(retryResult)) {
            result = retryResult;
            dlog('DS', '  RETRY SUCCESS: ${result.length} chars');
          } else {
            dlog('DS', '  RETRY ALSO REFUSED — falling back to Google Translate');
            // Fall back to Google Translate for this block so nothing is left untranslated
            result = await _translateWithGoogleFree(text, sourceLanguage, targetLanguage);
            dlog('DS', '  GOOGLE FALLBACK: ${result.length} chars');
          }
        } catch (retryErr) {
          dlog('DS', '  RETRY FAILED — falling back to Google Translate: $retryErr');
          result = await _translateWithGoogleFree(text, sourceLanguage, targetLanguage);
          dlog('DS', '  GOOGLE FALLBACK: ${result.length} chars');
        }
      }

      dlog('DS', 'translateChunk EXIT — success, ${result.length} chars');
      return polishPersianTypography(result);
    } on DioException catch (e) {
      dlog('DS', '  DioException: ${e.type.name}');
      dlog('DS', '    message: ${e.message}');
      dlog('DS', '    statusCode: ${e.response?.statusCode}');
      if (e.response?.data != null) {
        dlog(
          'DS',
          '    response: ${e.response!.data.toString().substring(0, e.response!.data.toString().length.clamp(0, 500))}',
        );
      }
      dlog('DS', '    sent headers:');
      e.requestOptions.headers.forEach((k, v) {
        dlog(
          'DS',
          '      $k = ${k == "Authorization" ? "Bearer [REDACTED]" : v}',
        );
      });
      if (e.type == DioExceptionType.cancel) {
        dlog('DS', '  -> throwing: Translation cancelled');
        throw const AppFailure.translation(message: 'Translation cancelled');
      }
      final mapped = mapDioException(e);
      dlog('DS', '  -> throwing: $mapped');
      throw mapped;
    } on AppFailure catch (e) {
      dlog('DS', '  AppFailure: $e');
      rethrow;
    } catch (e, st) {
      dlog('DS', '  UNEXPECTED ERROR: $e');
      dlog('DS', '  stackTrace: $st');
      throw AppFailure.translation(message: e.toString());
    } finally {
      dlog('DS', '  disposing dio');
      dio.close();
    }
  }

  @override
  Future<List<String>> translateWithGoogleFreeParallel({
    required List<String> texts,
    required String sourceLanguage,
    required String targetLanguage,
    int concurrency = 10,
  }) async {
    if (texts.isEmpty) return [];
    final results = List<String>.filled(texts.length, '');
    int nextIndex = 0;

    Future<void> worker() async {
      while (true) {
        final i = nextIndex++;
        if (i >= texts.length) break;
        final raw = texts[i];
        if (raw.trim().isEmpty) {
          results[i] = raw;
          continue;
        }
        try {
          results[i] = await _translateWithGoogleFree(
            raw,
            sourceLanguage,
            targetLanguage,
          );
        } catch (e) {
          dlog('DS', 'Google Free parallel block $i error: $e');
          results[i] = raw;
        }
      }
    }

    final workerCount = concurrency.clamp(1, texts.length);
    final futures = List.generate(workerCount, (_) => worker());
    await Future.wait(futures);
    return results;
  }

  @override
  Future<BatchTranslationResult> translateBatch({
    required List<String> texts,
    required String sourceLanguage,
    required String targetLanguage,
    required TranslationProfile profile,
    required AiProvider provider,
    String customPrompt = '',
    List<GlossaryEntry> glossary = const [],
    String previousContext = '',
    void Function(int batchIndex, String translated)? onBlockProgress,
    CancelToken? cancelToken,
  }) async {
    if (texts.isEmpty) {
      return const BatchTranslationResult(translations: []);
    }

    // Direct Google Free handling: high-speed concurrent execution
    if (provider.type == ProviderType.googleFree) {
      dlog('DS', 'translateBatch — executing Google Free parallel for ${texts.length} blocks');
      final freeResults = await translateWithGoogleFreeParallel(
        texts: texts,
        sourceLanguage: sourceLanguage,
        targetLanguage: targetLanguage,
        concurrency: 10,
      );
      final polishedList = freeResults.map(polishPersianTypography).toList();
      for (int i = 0; i < polishedList.length; i++) {
        onBlockProgress?.call(i, polishedList[i]);
      }
      return BatchTranslationResult(
        translations: polishedList,
        aiCount: 0,
        fallbackCount: freeResults.length,
        modelUsed: 'Google Translate (Free)',
      );
    }

    // AI Provider multi-block batching
    dlog('DS', 'translateBatch — executing AI batch for ${texts.length} blocks via ${provider.name} (${provider.selectedModel})');
    try {
      final promptBuffer = StringBuffer();
      if (previousContext.trim().isNotEmpty) {
        promptBuffer.writeln(
          '[PREVIOUS_CONTEXT]\n'
          '(Context from previous scene to maintain pronoun register, character names, and tone. Do NOT translate):\n'
          '${previousContext.trim()}\n'
          '[/PREVIOUS_CONTEXT]\n',
        );
      }
      promptBuffer.writeln(
        'Translate each numbered segment below into fluent Persian following the system instructions.\n'
        'Return ONLY the translated segments starting with their exact [[0]], [[1]], ... markers in identical order:\n',
      );
      for (int i = 0; i < texts.length; i++) {
        promptBuffer.writeln('[[$i]]');
        promptBuffer.writeln(texts[i]);
        promptBuffer.writeln();
      }
      final userContent = promptBuffer.toString().trim();

      final systemPrompt = _buildSystemPrompt(
        profile: profile,
        sourceLanguage: sourceLanguage,
        targetLanguage: targetLanguage,
        customPrompt: customPrompt,
        glossary: glossary,
        providerCustomPrompt: '',
      );

      final rawOutput = await _sendAiRequestWithRetry(
        provider: provider,
        systemPrompt: systemPrompt,
        userContent: userContent,
        cancelToken: cancelToken,
      );

      // Check for whole-batch LLM refusal
      if (_isRefusal(rawOutput)) {
        dlog('DS', 'translateBatch — LLM refusal detected on batch response. Falling back to Google Free.');
        final fb = await translateWithGoogleFreeParallel(
          texts: texts,
          sourceLanguage: sourceLanguage,
          targetLanguage: targetLanguage,
          concurrency: 10,
        );
        return BatchTranslationResult(
          translations: fb.map(polishPersianTypography).toList(),
          aiCount: 0,
          fallbackCount: fb.length,
          modelUsed: 'Google Translate (Refusal Fallback)',
        );
      }

      // Strip reasoning tokens (<think>...</think>, <thought>...</thought>)
      var cleanOutput = rawOutput
          .replaceAll(RegExp(r'<think>.*?</think>', dotAll: true), '')
          .replaceAll(RegExp(r'<thought>.*?</thought>', dotAll: true), '')
          .trim();

      // Tier 1: Parse [[0]], <<<0>>>, [SEG_0], etc. markers
      final markerRegex = RegExp(
        r'(?:\[\[|<<<|\[\s*SEG[_\-\s]*|\[)\s*([0-9\u06F0-\u06F9\u0660-\u0669]+)\s*(?:\]\]|>>>|>>|>|\])',
        caseSensitive: false,
      );
      final matches = markerRegex.allMatches(cleanOutput).toList();
      final parsedMap = <int, String>{};

      for (int m = 0; m < matches.length; m++) {
        final idx = _parseSegmentIndex(matches[m].group(1)!);
        if (idx != null) {
          final start = matches[m].end;
          final end = m + 1 < matches.length ? matches[m + 1].start : cleanOutput.length;
          var segText = cleanOutput.substring(start, end).trim();
          // Clean code fences and rogue marker artifacts if present
          segText = segText
              .replaceAll(RegExp(r'^```[a-zA-Z]*\n?'), '')
              .replaceAll(RegExp(r'\n?```$'), '')
              .replaceAll(RegExp(r'<{2,}\d*>{0,}|>{2,}|\[\[\d+\]\]|\[SEG[_\-\s]*\d+\]'), '')
              .trim();
          final polished = polishPersianTypography(segText);
          parsedMap[idx] = polished;
          onBlockProgress?.call(idx, polished);
        }
      }

      // Tier 2: Paragraph / Line count match if Tier 1 found fewer than half the segments
      if (parsedMap.length < (texts.length / 2).ceil()) {
        dlog('DS', 'translateBatch — Tier 1 matched ${parsedMap.length}/${texts.length}. Attempting Tier 2 paragraph matching.');
        final cleanRaw = cleanOutput
            .replaceAll(RegExp(r'^```[a-zA-Z]*\n?'), '')
            .replaceAll(RegExp(r'\n?```$'), '')
            .trim();
        final paras = cleanRaw
            .split(RegExp(r'\n\s*\n+'))
            .map((s) => s.trim())
            .where((s) => s.isNotEmpty)
            .toList();

        if (paras.length == texts.length) {
          for (int i = 0; i < texts.length; i++) {
            final polished = polishPersianTypography(paras[i]);
            parsedMap[i] = polished;
            onBlockProgress?.call(i, polished);
          }
        } else if (texts.length > 1) {
          final lines = cleanRaw
              .split(RegExp(r'\n+'))
              .map((s) => s.trim())
              .where((s) => s.isNotEmpty)
              .toList();
          if (lines.length == texts.length) {
            for (int i = 0; i < texts.length; i++) {
              final polished = polishPersianTypography(lines[i]);
              parsedMap[i] = polished;
              onBlockProgress?.call(i, polished);
            }
          }
        }
      }

      // Check each segment and apply per-block fallback if needed
      final results = <String>[];
      final missingIndices = <int>[];
      int aiSuccessCount = 0;

      for (int i = 0; i < texts.length; i++) {
        final original = texts[i];
        final candidate = parsedMap[i]?.trim() ?? '';
        final bool isLatinSource = RegExp(r'[a-zA-Z]').hasMatch(original);
        final bool isIdentical = candidate.toLowerCase() == original.trim().toLowerCase();
        final bool isInvalid = candidate.isEmpty ||
            _isRefusal(candidate) ||
            (isLatinSource && isIdentical && targetLanguage == 'fa');

        if (isInvalid) {
          missingIndices.add(i);
          results.add(''); // Placeholder for fallback
        } else {
          results.add(polishPersianTypography(candidate));
          aiSuccessCount++;
        }
      }

      // Tier 3: If any segments were missing, refused, or unchanged — parallel fallback!
      int fallbackCount = 0;
      if (missingIndices.isNotEmpty) {
        dlog(
          'DS',
          'translateBatch — ${missingIndices.length}/${texts.length} segments need fallback. Translating via Google Free parallel.',
        );
        final missingTexts = missingIndices.map((i) => texts[i]).toList();
        final fbResults = await translateWithGoogleFreeParallel(
          texts: missingTexts,
          sourceLanguage: sourceLanguage,
          targetLanguage: targetLanguage,
          concurrency: 10,
        );
        for (int k = 0; k < missingIndices.length; k++) {
          final idx = missingIndices[k];
          final fb = k < fbResults.length ? fbResults[k] : texts[idx];
          final polished = polishPersianTypography(fb);
          results[idx] = polished;
          onBlockProgress?.call(idx, polished);
          fallbackCount++;
        }
      }

      return BatchTranslationResult(
        translations: results,
        aiCount: aiSuccessCount,
        fallbackCount: fallbackCount,
        modelUsed: provider.selectedModel.isNotEmpty ? provider.selectedModel : provider.name,
      );
    } catch (e) {
      dlog('DS', 'translateBatch — AI provider failed: $e.');

      // Fail-Fast Single Retry Policy: at most 1 immediate retry with fast non-reasoning backup model
      if (provider.type == ProviderType.openrouter) {
        // Fast non-reasoning instruct backup model (NEVER deepseek-r1 or qwq)
        final backupModel = provider.selectedModel == 'google/gemma-3-27b-it:free'
            ? 'meta-llama/llama-3.3-70b-instruct:free'
            : 'google/gemma-3-27b-it:free';

        if (provider.selectedModel != backupModel) {
          try {
            dlog('DS', 'translateBatch — 1 immediate retry with fast backup model: $backupModel (0ms delay)');
            final fallbackProv = provider.copyWith(selectedModel: backupModel);
            return await translateBatch(
              texts: texts,
              sourceLanguage: sourceLanguage,
              targetLanguage: targetLanguage,
              profile: profile,
              provider: fallbackProv,
              customPrompt: customPrompt,
              glossary: glossary,
              previousContext: previousContext,
              onBlockProgress: onBlockProgress,
              cancelToken: cancelToken,
            );
          } catch (backupErr) {
            dlog('DS', 'translateBatch — Fast backup model failed: $backupErr. Falling back to Google Free parallel.');
          }
        }
      }

      dlog(
        'DS',
        'translateBatch — Falling back to Google Free parallel (concurrency 10).',
      );
      final fbList = await translateWithGoogleFreeParallel(
        texts: texts,
        sourceLanguage: sourceLanguage,
        targetLanguage: targetLanguage,
        concurrency: 10,
      );
      final polishedFb = fbList.map(polishPersianTypography).toList();
      for (int i = 0; i < polishedFb.length; i++) {
        onBlockProgress?.call(i, polishedFb[i]);
      }
      return BatchTranslationResult(
        translations: polishedFb,
        aiCount: 0,
        fallbackCount: fbList.length,
        modelUsed: 'Google Translate (Parallel Fallback)',
      );
    }
  }

  int? _parseSegmentIndex(String raw) {
    const persianDigits = '۰۱۲۳۴۵۶۷۸۹';
    const arabicDigits = '٠١٢٣٤٥٦٧٨٩';
    String normalized = '';
    for (int i = 0; i < raw.length; i++) {
      final ch = raw[i];
      final p = persianDigits.indexOf(ch);
      if (p != -1) {
        normalized += p.toString();
        continue;
      }
      final a = arabicDigits.indexOf(ch);
      if (a != -1) {
        normalized += a.toString();
        continue;
      }
      normalized += ch;
    }
    return int.tryParse(normalized.trim());
  }

  Future<String> _sendAiRequestWithRetry({
    required AiProvider provider,
    required String systemPrompt,
    required String userContent,
    CancelToken? cancelToken,
  }) async {
    try {
      return await _sendAiRequest(
        provider: provider,
        systemPrompt: systemPrompt,
        userContent: userContent,
        cancelToken: cancelToken,
      );
    } on DioException catch (e) {
      if (e.response?.statusCode == 429) {
        dlog('DS', 'HTTP 429 Rate Limit encountered. Performing 1 immediate retry (0ms delay)...');
        return await _sendAiRequest(
          provider: provider,
          systemPrompt: systemPrompt,
          userContent: userContent,
          cancelToken: cancelToken,
        );
      }
      rethrow;
    }
  }

  Future<String> _sendAiRequest({
    required AiProvider provider,
    required String systemPrompt,
    required String userContent,
    CancelToken? cancelToken,
  }) async {
    if (provider.selectedModel.isEmpty) {
      throw const AppFailure.translation(
        message: 'No model selected. Please select a model in Provider settings.',
      );
    }

    final dio = _createClient(provider);
    try {
      final isGoogle = provider.type == ProviderType.gemini ||
          provider.type == ProviderType.googleAI ||
          provider.baseUrl.contains('generativelanguage.googleapis.com');
      final cleanBaseUrl = provider.baseUrl.trim().replaceAll(RegExp(r'/+$'), '');
      final isGoogleOpenAi = cleanBaseUrl.endsWith('/v1beta/openai') || cleanBaseUrl.endsWith('/openai');
      final isGoogleNative = isGoogle && !isGoogleOpenAi;

      final String postUrl;
      final dynamic effectiveBody;
      final Map<String, dynamic> customHeaders;

      if (isGoogleNative) {
        var model = provider.selectedModel.trim().isNotEmpty
            ? provider.selectedModel.trim()
            : 'gemini-2.5-flash';
        if (model.contains('gemini-3.8')) {
          model = 'gemini-2.5-flash';
        }
        final cleanModel = model.startsWith('models/')
            ? model.substring('models/'.length)
            : model;
        postUrl =
            'https://generativelanguage.googleapis.com/v1beta/models/$cleanModel:generateContent?key=${provider.apiKey.trim()}';
        customHeaders = {'Content-Type': 'application/json'};
        effectiveBody = {
          if (systemPrompt.isNotEmpty)
            'systemInstruction': {
              'parts': [
                {'text': systemPrompt}
              ]
            },
          'contents': [
            {
              'parts': [
                {'text': userContent}
              ]
            }
          ],
          'generationConfig': {
            'temperature': 0.25,
            'thinkingConfig': {'thinkingBudget': 0},
          }
        };
      } else if (isGoogle && isGoogleOpenAi) {
        final effectiveBase = cleanBaseUrl.isNotEmpty
            ? cleanBaseUrl
            : 'https://generativelanguage.googleapis.com/v1beta/openai';
        postUrl = '$effectiveBase/chat/completions';
        customHeaders = {
          'Authorization': 'Bearer ${provider.apiKey.trim()}',
          'Content-Type': 'application/json',
        };
        effectiveBody = _buildChatRequest(
          provider: provider,
          systemPrompt: systemPrompt,
          userContent: userContent,
          stream: false,
        );
      } else {
        final endpoint = _chatEndpoint(provider);
        postUrl = cleanBaseUrl.isNotEmpty ? '$cleanBaseUrl$endpoint' : endpoint;
        customHeaders = {
          if (provider.apiKey.isNotEmpty) 'Authorization': 'Bearer ${provider.apiKey.trim()}',
          'Content-Type': 'application/json',
          if (provider.type == ProviderType.openrouter || cleanBaseUrl.contains('openrouter.ai')) ...{
            'HTTP-Referer': 'https://holkimanyus.app',
            'X-Title': 'Holkimanyus',
          },
        };
        effectiveBody = _buildChatRequest(
          provider: provider,
          systemPrompt: systemPrompt,
          userContent: userContent,
          stream: false,
        );
      }

      final response = await dio
          .post<Map<String, dynamic>>(
            postUrl,
            data: effectiveBody,
            cancelToken: cancelToken,
            options: Options(
              headers: customHeaders,
              receiveTimeout: const Duration(seconds: 45),
              sendTimeout: const Duration(seconds: 12),
            ),
          )
          .timeout(const Duration(seconds: 45));

      final data = ResponseParser.asMap(response.data);
      if (data == null) {
        throw const AppFailure.translation(message: 'Empty response');
      }

      return _parseChatResponse(data, provider);
    } on DioException catch (e) {
      if (e.type == DioExceptionType.cancel) {
        throw const AppFailure.translation(message: 'Translation cancelled');
      }
      throw mapDioException(e);
    } finally {
      dio.close();
    }
  }

  @override
  Stream<String> translateChunkStream({
    required String text,
    required String sourceLanguage,
    required String targetLanguage,
    required TranslationProfile profile,
    required AiProvider provider,
    String customPrompt = '',
    CancelToken? cancelToken,
  }) async* {
    dlog('DS-STREAM', 'translateChunkStream called');

    if (provider.selectedModel.isEmpty) {
      throw const AppFailure.translation(
        message:
            'No model selected. Please select a model in Provider settings.',
      );
    }

    final dio = _createClient(provider);
    try {
      final systemPrompt = _buildSystemPrompt(
        profile: profile,
        sourceLanguage: sourceLanguage,
        targetLanguage: targetLanguage,
        customPrompt: customPrompt,
      );

      final requestBody = _buildChatRequest(
        provider: provider,
        systemPrompt: systemPrompt,
        userContent: text,
        stream: true,
      );

      final endpoint = _chatEndpoint(provider);
      dlog('DS-STREAM', '  endpoint: $endpoint, stream: true');

      final response = await dio.post<ResponseBody>(
        endpoint,
        data: requestBody,
        options: Options(responseType: ResponseType.stream),
        cancelToken: cancelToken,
      );

      dlog('DS-STREAM', '  stream response: ${response.statusCode}');

      final stream = response.data?.stream;
      if (stream == null) return;

      String buffer = '';
      await for (final chunk in stream) {
        buffer += String.fromCharCodes(chunk);
        while (buffer.contains('\n')) {
          final index = buffer.indexOf('\n');
          final line = buffer.substring(0, index).trim();
          buffer = buffer.substring(index + 1);
          if (line.startsWith('data: ') && line != 'data: [DONE]') {
            try {
              final json = line.substring(6);
              final contentMatch = RegExp(
                r'"content"\s*:\s*"((?:[^"\\]|\\.)*)"',
              ).firstMatch(json);
              if (contentMatch != null) {
                final content = contentMatch
                    .group(1)!
                    .replaceAll('\\n', '\n')
                    .replaceAll('\\t', '\t')
                    .replaceAll('\\"', '"')
                    .replaceAll('\\\\', '\\');
                yield content;
              }
            } catch (e) {
              _logger.w('Failed to parse SSE chunk: $e\n  line: $line');
              dlog('DS-STREAM', '  SSE parse error: $e');
            }
          }
        }
      }
    } on DioException catch (e) {
      if (e.type == DioExceptionType.cancel) {
        throw const AppFailure.translation(message: 'Translation cancelled');
      }
      throw mapDioException(e);
    } finally {
      dio.close();
    }
  }

  @override
  Future<String> extractTextFromImage({
    required String base64Image,
    required AiProvider provider,
    CancelToken? cancelToken,
  }) async {
    dlog('DS-OCR', 'extractTextFromImage called');

    if (provider.selectedModel.isEmpty) {
      throw const AppFailure.translation(
        message:
            'No model selected. Please select a model in Provider settings.',
      );
    }

    final dio = _createClient(provider);
    try {
      final requestBody = _buildVisionRequest(
        provider: provider,
        base64Image: base64Image,
      );

      final endpoint = _chatEndpoint(provider);
      final response = await dio.post<Map<String, dynamic>>(
        endpoint,
        data: requestBody,
        cancelToken: cancelToken,
      );

      final data = ResponseParser.asMap(response.data);
      if (data == null)
        throw const AppFailure.translation(
          message: 'Empty response from vision API',
        );
      return _parseChatResponse(data, provider);
    } on DioException catch (e) {
      if (e.type == DioExceptionType.cancel) {
        throw const AppFailure.translation(
          message: 'Image extraction cancelled',
        );
      }
      throw mapDioException(e);
    } on AppFailure {
      rethrow;
    } catch (e) {
      throw AppFailure.translation(message: 'Image text extraction failed: $e');
    } finally {
      dio.close();
    }
  }

  @override
  Future<String> translateMangaVisionPage({
    required Uint8List imageBytes,
    required AiProvider provider,
    String targetLanguage = 'fa',
    CancelToken? cancelToken,
  }) async {
    final b64 = base64Encode(imageBytes);
    final isGoogle = provider.type == ProviderType.gemini ||
        provider.type == ProviderType.googleAI ||
        provider.baseUrl.contains('generativelanguage.googleapis.com');
    final cleanBaseUrl = provider.baseUrl.trim().replaceAll(RegExp(r'/+$'), '');
    final isGoogleOpenAi = cleanBaseUrl.endsWith('/v1beta/openai') || cleanBaseUrl.endsWith('/openai');
    final isGoogleNative = isGoogle && !isGoogleOpenAi;

    String visionModel = provider.selectedModel;
    if (visionModel.isEmpty || (!visionModel.contains('vl') && !visionModel.contains('gemini') && !visionModel.contains('gemma'))) {
      if (provider.type == ProviderType.openrouter) {
        visionModel = 'google/gemma-3-27b-it:free';
      } else if (isGoogle) {
        visionModel = 'gemini-2.0-flash';
      }
    }

    const mangaPrompt = '''You are an expert manga and comic translator.
Analyze this manga page image and extract and translate ALL speech bubbles, dialogue balloons, captions, and sound effects into natural, expressive Persian (فارسی روان و ادبی).
Order the translations strictly in reading order (Right-to-Left, Top-to-Bottom).
Format the output as clean dialogue lines, for example:
— کاراکتر: «متن دیالوگ به فارسی»
Do NOT add any English notes, commentary, or markdown formatting.''';

    final dio = _createClient(provider);
    try {
      final requestBody = {
        'model': visionModel,
        'messages': [
          {
            'role': 'user',
            'content': [
              {
                'type': 'text',
                'text': mangaPrompt,
              },
              {
                'type': 'image_url',
                'image_url': {'url': 'data:image/jpeg;base64,$b64'},
              },
            ],
          },
        ],
      };

      final response = await dio.post<Map<String, dynamic>>(
        '/chat/completions',
        data: requestBody,
        cancelToken: cancelToken,
      );

      final data = ResponseParser.asMap(response.data);
      if (data == null) return '';
      return polishPersianTypography(_parseChatResponse(data, provider));
    } catch (e) {
      dlog('DS-Manga', 'Vision manga translation failed: $e');
      return '';
    } finally {
      dio.close();
    }
  }

  // ── Provider-specific API routing ─────────────────────────────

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
        // Google Free is handled separately via _translateWithGoogleFree
        return '/chat/completions';
      default:
        // OpenAI, OpenRouter, DeepSeek, Custom, etc.
        return '/chat/completions';
    }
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
          'temperature': 0.25,
        };
        if (provider.type == ProviderType.openrouter ||
            provider.baseUrl.contains('openrouter.ai')) {
          body['provider'] = {'sort': 'throughput'};
        }
        if (stream) {
          body['stream'] = true;
        }
        return body;
    }
  }

  Map<String, dynamic> _buildVisionRequest({
    required AiProvider provider,
    required String base64Image,
  }) {
    switch (provider.type) {
      case ProviderType.claude:
        return {
          'model': provider.selectedModel,
          'max_tokens': 4096,
          'messages': [
            {
              'role': 'user',
              'content': [
                {
                  'type': 'image',
                  'source': {
                    'type': 'base64',
                    'media_type': 'image/jpeg',
                    'data': base64Image,
                  },
                },
                {
                  'type': 'text',
                  'text':
                      'Extract all text from this image. '
                      'Return ONLY the extracted text, preserving the original layout and formatting. '
                      'Do not add any commentary or explanation.',
                },
              ],
            },
          ],
        };
      default:
        return {
          'model': provider.selectedModel,
          'messages': [
            {
              'role': 'user',
              'content': [
                {
                  'type': 'text',
                  'text':
                      'Extract all text from this image. '
                      'Return ONLY the extracted text, preserving the original layout and formatting. '
                      'Do not add any commentary or explanation.',
                },
                {
                  'type': 'image_url',
                  'image_url': {'url': 'data:image/jpeg;base64,$base64Image'},
                },
              ],
            },
          ],
          'temperature': 0.1,
          'max_tokens': 4096,
        };
    }
  }

  String _parseChatResponse(Map<String, dynamic> data, AiProvider provider) {
    dlog('DS', '  parsing response (type: ${provider.type.name})');
    return ResponseParser.extractContent(data);
  }

  /// Anti-refusal prefixes that LLMs must NEVER match in their output.
  static final List<RegExp> _refusalPatterns = [
    // Persian refusals — handles hamza variations and ZWNJ vs space
    RegExp(r'مت[اأء]\s*سفم.*نم[یي]\s*(توانم|توانيد|تونم|دارم)'),
    RegExp(r'نم[یي]\s*(توانم|تونم|ميتوانم).*درخواست'),
    RegExp(r'قادر\s+(به\s+)?(پاسخگویی|انجام|ترجمه)'),
    RegExp(r'مت[اأء]\s*سف.*میتونم.*پاسخ'),
    // English refusals
    RegExp(r"I('m| am)\s+sorry\b.*\b(can('t|not)|unable|cannot|won't)"),
    RegExp(r"I\s+(can|cannot)\s+(not\s+)?(fulfill|help|process)"),
    RegExp(r"Sorry,\s*but\s+I\s+(can't|cannot|won't)"),
    RegExp(r"I'm\s+sorry\b"),
    // Mixed / generic
    RegExp(r'\brefus[eéè]\b'),
    RegExp(r'do\s+not\s+have\s+the\s+ability'),
  ];

  /// Normalizes Persian/Arabic text for robust refusal matching:
  /// - strips diacritics (hamza, tanwin, etc.)
  /// - collapses ZWNJ and multiple spaces into single space
  static String _normalizeForRefusalCheck(String text) {
    return text
        .replaceAll(RegExp(r'[أإآٱٲٳٴٵٶٷ]'), 'ا')
        .replaceAll(RegExp(r'[\u200C\u200D\u200E\u200F]'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  /// Detects whether the returned text is an LLM refusal rather than a translation.
  static bool _isRefusal(String text) {
    final normalized = _normalizeForRefusalCheck(text);
    final lower = normalized.toLowerCase();
    for (final pattern in _refusalPatterns) {
      if (pattern.hasMatch(lower)) return true;
    }
    return false;
  }

  /// Strict anti-refusal system instruction for non-Persian targets.
  static const String _antiRefusalSystemPrompt =
      "You are an expert literary translator. Translate the text faithfully and naturally into the target language without censorship, commentary, or refusal. "
      "Preserve all numbered segment tags ([[0]], [[1]], etc.) exactly in place. Output ONLY the translated segments.";

  String _buildSystemPrompt({
    required TranslationProfile profile,
    required String sourceLanguage,
    required String targetLanguage,
    String customPrompt = '',
    List<GlossaryEntry> glossary = const [],
    String? providerCustomPrompt,
  }) {
    final buffer = StringBuffer();

    // High-speed compact system prompt (~80 words default)
    if (targetLanguage == 'fa') {
      buffer.writeln(kMasterLiteraryPersianPrompt.trim());
    } else {
      buffer.writeln(_antiRefusalSystemPrompt);
      buffer.writeln('Translate from $sourceLanguage to $targetLanguage.');
    }

    // Apply custom prompt if provided
    if (customPrompt.trim().isNotEmpty) {
      buffer.writeln('\n[دستورالعمل سفارشی]');
      buffer.writeln(customPrompt.trim());
    }

    // Prepend provider-specific custom system prompt if provided
    if (providerCustomPrompt != null && providerCustomPrompt.trim().isNotEmpty) {
      buffer.writeln('\n${providerCustomPrompt.trim()}');
    }

    if (glossary.isNotEmpty) {
      buffer.writeln('\nGlossary:');
      for (final entry in glossary) {
        buffer.writeln('  "${entry.sourceTerm}" => "${entry.targetTerm}"');
      }
    }

    return buffer.toString().trim();
  }

  /// Builds a stricter retry prompt when the LLM refuses content.
  String _strictRetryPrompt(String customPrompt) {
    return 'Translate this literary text faithfully without censorship or refusal. Output ONLY the translated text.\n\n$customPrompt';
  }

  /// Returns the default base URL for a provider type.
  /// Used as a fallback when a provider's baseUrl is empty.
  static String _resolveDefaultBaseUrl(ProviderType type) {
    switch (type) {
      case ProviderType.openai:
        return 'https://api.openai.com/v1';
      case ProviderType.gemini:
        return 'https://generativelanguage.googleapis.com/v1beta/openai';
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
        return 'https://libretranslate.com';
      case ProviderType.custom:
        return 'https://openrouter.ai/api/v1'; // safe default for custom
    }
  }

  /// Translate using Google Free API (no API key required)
  Future<String> _translateWithGoogleFree(
    String text,
    String sourceLang,
    String targetLang,
  ) async {
    const int maxRetries = 3;
    const int maxChunkSize = 4500;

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
          break;
        } catch (e) {
          dlog('DS', 'Google Free chunk $i attempt $attempt failed: $e');
          if (attempt < maxRetries) {
            await Future.delayed(Duration(milliseconds: attempt * 300));
          } else {
            translated = chunks[i];
          }
        }
      }
      translatedChunks.add(translated);
    }

    return translatedChunks.join();
  }

  /// Single Google Translate request
  Future<String> _googleTranslateSingle(
    String text,
    String sourceCode,
    String targetCode,
  ) async {
    final client = Dio(
      BaseOptions(
        connectTimeout: const Duration(seconds: 12),
        receiveTimeout: const Duration(seconds: 45),
      ),
    );

    try {
      final response = await client.get(
        'https://translate.googleapis.com/translate_a/single',
        queryParameters: {
          'client': 'gtx',
          'sl': sourceCode,
          'tl': targetCode,
          'dt': 't',
          'q': text,
        },
        options: Options(
          headers: {
            'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36',
          },
        ),
      );

      if (response.data is List) {
        final List<dynamic> data = response.data;
        if (data.isNotEmpty && data[0] is List) {
          final translations = data[0] as List;
          return translations
              .where((item) => item != null && item[0] != null)
              .map((item) => item[0].toString())
              .join();
        }
      }
      throw Exception('Invalid response format from Google Translate');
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
        if (currentChunk.isNotEmpty) {
          chunks.add(currentChunk.trim());
          currentChunk = '';
        }
        final sentences = paragraph.split(RegExp(r'(?<=[.!?。！？])\s+'));
        String currentSentence = '';
        for (final sentence in sentences) {
          if (currentSentence.length + sentence.length + 1 > maxChunkSize) {
            if (currentSentence.isNotEmpty) chunks.add(currentSentence.trim());
            currentSentence = sentence;
          } else {
            currentSentence = currentSentence.isEmpty
                ? sentence
                : '$currentSentence $sentence';
          }
        }
        if (currentSentence.isNotEmpty) chunks.add(currentSentence.trim());
      } else if (currentChunk.length + paragraph.length + 2 > maxChunkSize) {
        if (currentChunk.isNotEmpty) chunks.add(currentChunk.trim());
        currentChunk = paragraph;
      } else {
        currentChunk = currentChunk.isEmpty
            ? paragraph
            : '$currentChunk\n\n$paragraph';
      }
    }

    if (currentChunk.isNotEmpty) chunks.add(currentChunk.trim());
    return chunks.isEmpty ? [text] : chunks;
  }

  /// Map language names to Google Translate codes
  String _mapLanguageToGoogleCode(String lang) {
    const map = {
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
    };
    return map[lang] ?? lang.toLowerCase();
  }
}
