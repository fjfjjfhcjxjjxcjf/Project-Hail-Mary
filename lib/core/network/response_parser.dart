import 'dart:convert';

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

  /// Safely extract the `choices[0].message.content` from an OpenAI-style
  /// response. Handles:
  /// - `content` is `String` → returns it directly.
  /// - `content` is `List` (multimodal blocks) → joins `text` fields.
  /// - `choices` is null/empty/missing → throws with a helpful message.
  static String extractContent(Map<String, dynamic> body) {
    final choices = body['choices'];
    if (choices is! List || choices.isEmpty) {
      throw Exception('No choices in response. Keys: ${body.keys.toList()}');
    }

    final firstChoice = choices[0];
    if (firstChoice is! Map) {
      throw Exception('Invalid choice format: $firstChoice');
    }

    final message = firstChoice['message'] ?? firstChoice['delta'];
    if (message is! Map) {
      // Some providers (e.g. Claude) use 'content' at top level
      final content = body['content'];
      if (content is String) return content;
      if (content is List) return _joinMultimodalContent(content);
      throw Exception('Invalid message format in response');
    }

    final content = message['content'];
    if (content == null) return '';
    if (content is String) return content;
    if (content is List) return _joinMultimodalContent(content);
    return content.toString();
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
    if (map == null) return null;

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
