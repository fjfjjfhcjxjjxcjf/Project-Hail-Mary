import 'dart:async';

/// Smart router managing Primary (translation) and Secondary (backup + analysis)
/// AI endpoints with automatic failover on rate-limits, timeouts, or 5xx errors.
class SmartAiRouter {
  final Future<String> Function(String prompt) callPrimary;
  final Future<String> Function(String prompt)? callSecondary;
  final Duration timeout;

  const SmartAiRouter({
    required this.callPrimary,
    this.callSecondary,
    this.timeout = const Duration(seconds: 60),
  });

  static bool shouldFailover(Object error) {
    final msg = error.toString().toLowerCase();
    return msg.contains('429') ||
        msg.contains('rate limit') ||
        msg.contains('quota') ||
        msg.contains('resource_exhausted') ||
        msg.contains('500') ||
        msg.contains('502') ||
        msg.contains('503') ||
        msg.contains('504') ||
        msg.contains('timeout') ||
        msg.contains('timed out') ||
        msg.contains('socketexception');
  }

  Future<String> runTranslation(String prompt) async {
    try {
      return await callPrimary(prompt).timeout(timeout);
    } catch (e) {
      if (callSecondary != null && shouldFailover(e)) {
        return await callSecondary!(prompt).timeout(timeout);
      }
      rethrow;
    }
  }

  Future<String> runAnalysis(String prompt) async {
    if (callSecondary != null) {
      try {
        return await callSecondary!(prompt).timeout(timeout);
      } catch (_) {
        // Fallback to Primary if Secondary fails
      }
    }
    return await callPrimary(prompt).timeout(timeout);
  }
}
