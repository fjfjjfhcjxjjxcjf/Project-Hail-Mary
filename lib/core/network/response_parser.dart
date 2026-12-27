import 'dart:convert';
import '../services/persian_typography_engine.dart';

/// Defensive helpers for parsing API responses that may arrive as
/// `Map<String, dynamic>`, `Map<dynamic, dynamic>`, `String` (JSON), or
/// `List` (some proxies/Edge return `[ {...} ]`).
///
/// The crash `type 'String' is not a subtype of type 'int' of 'index'`
/// happens when code does `someDynamicVar['stringKey']` on a `List` or
/// `String`. These helpers always normalize to `Map<String, dynamic>?`
/// before any key access.
class ResponseParser {
  ResponseParser._();

  /// Normalize arbitrary Dio response data into a `Map<String, dynamic>?`.
  ///
  /// - If `data is Map<String, dynamic>`, returns `data`.
  /// - If `data is Map`, converts keys to String.
  /// - If `data is String`, tries `jsonDecode` and recursively unwraps.
  /// - If `data is List` and non-empty, wraps `data.first` (some OpenAI
  ///   proxies and Google AI Studio OpenAI-compat endpoints return
  ///   `[ {"choices":...} ]` or `[ {"error":...} ]` arrays!).
  /// - Returns `null` for everything else.
  static Map<String, dynamic>? asMap(dynamic data) {
    if (data == null) return null;
    if (data is Map<String, dynamic>) return data;
    if (data is Map) {
      return _deepConvertMap(data);
    }
    if (data is String) {
      final trimmed = data.trim();
      if (trimmed.isEmpty) return null;
      try {
        final decoded = jsonDecode(trimmed);
        return asMap(decoded);
      } catch (_) {
        return null; // plain-text error (HTML, "401 Unauthorized", etc.)
      }
    }
    if (data is List<int>) {
      final decodedText = decodeRawBodyText(data).trim();
      if (decodedText.isEmpty) return null;
      try {
        return asMap(jsonDecode(decodedText));
      } catch (_) {
        return null;
      }
    }
    if (data is List) {
      if (data.isNotEmpty && data.first is Map) {
        // Some proxies return JSON arrays like [{"choices":[...]}]
        return asMap(data.first);
      }
      return null;
    }
    return null;
  }

  /// Recursively convert a `Map<dynamic, dynamic>` to `Map<String, dynamic>`.
  static Map<String, dynamic> _deepConvertMap(Map raw) {
    final result = <String, dynamic>{};
    for (final entry in raw.entries) {
      result[entry.key.toString()] = _deepValue(entry.value);
    }
    return result;
  }

  static dynamic _deepValue(dynamic v) {
    if (v is Map) return _deepConvertMap(v);
    if (v is List) return v.map(_deepValue).toList();
    return v;
  }

  /// Safely extract response text from either:
  /// - `candidates[0].content.parts[0].text` (Google Gemini / Google AI Studio native format)
  /// - `choices[0].message.content` (OpenAI-compatible format)
  /// - `content` at top level (Claude / Anthropic)
  static String extractContent(Map<String, dynamic> body) {
    // 0. Some OpenAI-compatible gateways return HTTP 200 with an error object
    if (body['error'] != null) {
      final errMsg = extractErrorMessage(body);
      throw Exception(
        (errMsg != null && errMsg.isNotEmpty)
            ? errMsg
            : body['error'].toString(),
      );
    }

    // 1. Google Gemini / Google AI Studio native format: candidates[0].content.parts[0].text
    final candidates = body['candidates'];
    if (candidates is List && candidates.isNotEmpty) {
      final firstCandidate = candidates[0];
      if (firstCandidate is Map) {
        final content = firstCandidate['content'];
        if (content is Map) {
          final parts = content['parts'];
          if (parts is List && parts.isNotEmpty) {
            final textParts = <String>[];
            for (final part in parts) {
              if (part is Map && part['text'] != null) {
                textParts.add(part['text'].toString());
              } else if (part is String) {
                textParts.add(part);
              }
            }
            if (textParts.isNotEmpty) {
              return textParts.join();
            }
          }
        }
        final finishReason = firstCandidate['finishReason']?.toString();
        if (finishReason != null && finishReason.isNotEmpty && finishReason != 'STOP') {
          throw Exception('Gemini stopped generating output ($finishReason).');
        }
      }
    }
    final promptFeedback = body['promptFeedback'];
    if (promptFeedback is Map && promptFeedback['blockReason'] != null) {
      throw Exception('Request blocked by safety filter (${promptFeedback['blockReason']}).');
    }

    // 2. OpenAI-compatible format: choices[0].message.content
    final choices = body['choices'];
    if (choices is List && choices.isNotEmpty) {
      final firstChoice = choices[0];
      if (firstChoice is Map) {
        final message = firstChoice['message'] ?? firstChoice['delta'];
        if (message is Map) {
          final content = message['content'];
          if (content != null) {
            if (content is String) return content;
            if (content is List) return _joinMultimodalContent(content);
            return content.toString();
          }
        }
        final directText = firstChoice['text'] ?? firstChoice['content'];
        if (directText is String) return directText;
      }
    }

    // 3. Anthropic / Claude or top-level content
    final content = body['content'];
    if (content is String) return content;
    if (content is List) return _joinMultimodalContent(content);

    // 4. Direct top-level text
    final text = body['text'];
    if (text is String) return text;

    throw Exception('No valid choices or candidates in response. Keys: ${body.keys.toList()}');
  }

  /// Join multimodal content blocks: `[{"type":"text","text":"..."}]`.
  static String _joinMultimodalContent(List content) {
    final parts = <String>[];
    for (final item in content) {
      if (item is Map) {
        final text = item['text'];
        if (text is String) {
          parts.add(text);
        } else if (text is Map) {
          // Anthropic-style: {"text": "...", "type": "text"}
          final t = text['text'];
          if (t is String) parts.add(t);
        }
      }
    }
    return parts.join();
  }

  /// Safely extract an error message from an error response body.
  /// Returns `null` if no error message is found.
  static String? extractErrorMessage(dynamic data) {
    final map = asMap(data);
    if (map == null) {
      final raw = decodeRawBodyText(data).trim();
      return raw.isNotEmpty ? raw : null;
    }

    // Standard OpenAI-style error
    final error = map['error'];
    if (error is Map) {
      final msg = error['message'];
      if (msg is String) return msg;
      final detail = error['detail'];
      if (detail is String) return detail;
    }
    if (error is String) return error;

    // Google AI Studio / Gemini style
    final errorInfo = map['error'];
    if (errorInfo is Map) {
      final msg = errorInfo['message'];
      if (msg is String) return msg;
    }

    // Fallback: check 'message' or 'detail' at top level
    final msg = map['message'];
    if (msg is String) return msg;
    final detail = map['detail'];
    if (detail is String) return detail;

    return null;
  }
}
