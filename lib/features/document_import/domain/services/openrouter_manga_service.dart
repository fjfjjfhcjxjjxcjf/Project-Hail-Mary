import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';

import '../../../../core/network/response_parser.dart';

/// Professional Manga Vision Service powered by OpenRouter (Gemini / Claude Vision)
/// Extracts all text regions, precise bounding boxes, and accurate translations in one go.
class OpenRouterMangaService {
  static const String _baseUrl =
      'https://openrouter.ai/api/v1/chat/completions';

  static Future<List<MangaTextRegion>> analyzeMangaPage(
    String imagePath,
  ) async {
    final apiKey = Platform.environment['OPENROUTER_API_KEY'] ?? '';
    if (apiKey.isEmpty) {
      throw Exception('OpenRouter API key is missing.');
    }

    final bytes = await File(imagePath).readAsBytes();
    final base64Image = base64Encode(bytes);

    final dio = Dio();
    try {
      final response = await dio.post(
        _baseUrl,
        options: Options(
          headers: {
            'Authorization': 'Bearer $apiKey',
            'HTTP-Referer': 'https://holkimanyus.app',
            'X-Title': 'Holkimanyus Manga Translator',
            'Content-Type': 'application/json',
          },
        ),
        data: {
          'model': 'google/gemini-2.5-flash', // Fast and excellent vision model
          'messages': [
            {
              'role': 'user',
              'content': [
                {
                  'type': 'text',
                  'text': '''You are an expert manga translator and layout analyzer. 
Analyze this manga page image and return a JSON array of ALL text regions (speech bubbles, captions, sound effects).
For each region provide:
- "text_persian": exact original text detected.
- "text_english": high quality natural English translation.
- "box": bounding box coordinates as [ymin, xmin, ymax, xmax] normalized from 0 to 1000.
- "is_slanted": true if the text is vertical or slanted.

Return ONLY valid JSON array with no extra text or markdown formatting.''',
                },
                {
                  'type': 'image_url',
                  'image_url': {'url': 'data:image/jpeg;base64,$base64Image'},
                },
              ],
            },
          ],
        },
      );

      final content = ResponseParser.extractContent(
        ResponseParser.asMap(response.data) ?? {},
      );
      // Parse JSON from response
      // Clean up markdown code blocks if present
      String cleanedJson = content
          .replaceAll('```json', '')
          .replaceAll('```', '')
          .trim();
      final List<dynamic> decoded = jsonDecode(cleanedJson);

      return decoded
          .map((item) => MangaTextRegion.fromJson(item, imagePath))
          .toList();
    } catch (e) {
      print('OpenRouter Vision Error: $e');
      return [];
    }
  }
}

class MangaTextRegion {
  final String persianText;
  final String englishText;
  final List<int> box; // [ymin, xmin, ymax, xmax] (0-1000)
  final bool isSlanted;
  final int pixelX1, pixelY1, pixelX2, pixelY2;

  MangaTextRegion({
    required this.persianText,
    required this.englishText,
    required this.box,
    required this.isSlanted,
    required this.pixelX1,
    required this.pixelY1,
    required this.pixelX2,
    required this.pixelY2,
  });

  factory MangaTextRegion.fromJson(
    Map<String, dynamic> json,
    String imagePath,
  ) {
    final boxList = List<int>.from(json['box'] ?? [0, 0, 0, 0]);
    // We will compute pixels dynamically once image dimensions are known
    return MangaTextRegion(
      persianText: json['text_persian'] ?? '',
      englishText: json['text_english'] ?? '',
      box: boxList,
      isSlanted: json['is_slanted'] ?? false,
      pixelX1: 0,
      pixelY1: 0,
      pixelX2: 0,
      pixelY2: 0,
    );
  }
}
