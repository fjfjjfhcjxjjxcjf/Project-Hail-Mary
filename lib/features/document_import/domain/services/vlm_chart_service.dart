import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../../../translation/domain/entities/ai_provider.dart';
import '../../../../core/network/response_parser.dart';

/// VLM (Vision-Language Model) service for describing charts and diagrams.
/// Uses AI providers with vision capabilities to extract content from images.
class VlmChartService {
  final Dio _dio = Dio();

  /// Describe a chart/image using VLM.
  /// Returns a text description of the chart content.
  Future<String> describeChart({
    required Uint8List imageBytes,
    required AiProvider provider,
    String mimeType = 'image/png',
  }) async {
    try {
      final base64Image = base64Encode(imageBytes);

      final prompt =
          '''Analyze this chart/diagram/image and extract ALL text content:
1. Title/heading if visible
2. Axis labels (X and Y)
3. Legend entries
4. Data values/numbers
5. Any annotations or notes

Return the extracted content as structured text, preserving the relationships between elements. If it's a graph, describe the trends. If it's a diagram, describe the components and their connections.''';

      final requestBody = {
        'model': provider.selectedModel,
        'messages': [
          {
            'role': 'user',
            'content': [
              {'type': 'text', 'text': prompt},
              {
                'type': 'image_url',
                'image_url': {'url': 'data:$mimeType;base64,$base64Image'},
              },
            ],
          },
        ],
        'max_tokens': 1000,
        'temperature': 0.3,
      };

      final response = await _dio.post(
        '${provider.baseUrl}/chat/completions',
        data: requestBody,
        options: Options(
          headers: {
            'Content-Type': 'application/json',
            if (provider.apiKey.isNotEmpty)
              'Authorization': 'Bearer ${provider.apiKey}',
          },
        ),
      );

      if (response.statusCode == 200) {
        final data = response.data;
        return data['choices'][0]['message']['content'] ??
            'Unable to describe chart';
      }
    } catch (e) {
      return 'Chart description failed: $e';
    }

    return 'Unable to describe chart';
  }

  /// Extract text from a formula image using VLM.
  Future<String> extractFormula({
    required Uint8List imageBytes,
    required AiProvider provider,
    String mimeType = 'image/png',
  }) async {
    try {
      final base64Image = base64Encode(imageBytes);

      final prompt = '''Extract the mathematical formula from this image.
Return it in LaTeX notation.
If there are multiple formulas, return each on a separate line.
Preserve all symbols, subscripts, superscripts, and special characters.''';

      final requestBody = {
        'model': provider.selectedModel,
        'messages': [
          {
            'role': 'user',
            'content': [
              {'type': 'text', 'text': prompt},
              {
                'type': 'image_url',
                'image_url': {'url': 'data:$mimeType;base64,$base64Image'},
              },
            ],
          },
        ],
        'max_tokens': 500,
        'temperature': 0.1,
      };

      final response = await _dio.post(
        '${provider.baseUrl}/chat/completions',
        data: requestBody,
        options: Options(
          headers: {
            'Content-Type': 'application/json',
            if (provider.apiKey.isNotEmpty)
              'Authorization': 'Bearer ${provider.apiKey}',
          },
        ),
      );

      if (response.statusCode == 200) {
        final map = ResponseParser.asMap(response.data);
        if (map != null) {
          return ResponseParser.extractContent(map);
        }
        return '';
      }
    } catch (e) {
      debugPrint('[VlmChartService] describeChart failed: $e');
    }
    return '';
  }

  void dispose() {
    _dio.close();
  }
}
