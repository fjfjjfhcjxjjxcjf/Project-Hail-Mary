import 'package:logger/logger.dart';

/// Provider diagnostics data.
class ProviderDiagnostics {
  final String providerName;
  final int totalRequests;
  final int successfulRequests;
  final int failedRequests;
  final double averageLatencyMs;
  final double averageSpeedCharsPerSec;
  final DateTime? lastSuccessfulRequest;
  final double estimatedCostPer1kChars;
  final String currentModel;

  const ProviderDiagnostics({
    required this.providerName,
    this.totalRequests = 0,
    this.successfulRequests = 0,
    this.failedRequests = 0,
    this.averageLatencyMs = 0,
    this.averageSpeedCharsPerSec = 0,
    this.lastSuccessfulRequest,
    this.estimatedCostPer1kChars = 0,
    this.currentModel = '',
  });

  double get successRate =>
      totalRequests > 0 ? successfulRequests / totalRequests : 0;
  double get failureRate =>
      totalRequests > 0 ? failedRequests / totalRequests : 0;
}

/// Provider Diagnostics Service.
/// Tracks and displays provider performance metrics.
class ProviderDiagnosticsService {
  // Logger available for debugging
  final Map<String, _ProviderMetrics> _metrics = {};

  /// Record a successful request.
  void recordSuccess(String providerName, int latencyMs, int charsProcessed) {
    _metrics.putIfAbsent(providerName, () => _ProviderMetrics());
    final m = _metrics[providerName]!;
    m.totalRequests++;
    m.successfulRequests++;
    m.totalLatencyMs += latencyMs;
    m.totalChars += charsProcessed;
    m.lastSuccess = DateTime.now();
  }

  /// Record a failed request.
  void recordFailure(String providerName) {
    _metrics.putIfAbsent(providerName, () => _ProviderMetrics());
    final m = _metrics[providerName]!;
    m.totalRequests++;
    m.failedRequests++;
  }

  /// Get diagnostics for a provider.
  ProviderDiagnostics getDiagnostics(String providerName) {
    final m = _metrics[providerName];
    if (m == null) {
      return ProviderDiagnostics(providerName: providerName);
    }

    return ProviderDiagnostics(
      providerName: providerName,
      totalRequests: m.totalRequests,
      successfulRequests: m.successfulRequests,
      failedRequests: m.failedRequests,
      averageLatencyMs: m.successfulRequests > 0
          ? m.totalLatencyMs / m.successfulRequests
          : 0,
      averageSpeedCharsPerSec: m.totalLatencyMs > 0
          ? (m.totalChars / m.totalLatencyMs * 1000)
          : 0,
      lastSuccessfulRequest: m.lastSuccess,
    );
  }

  /// Get all provider diagnostics.
  List<ProviderDiagnostics> getAllDiagnostics() {
    return _metrics.keys.map(getDiagnostics).toList();
  }

  /// Generate formatted diagnostics report.
  String generateReport() {
    final buffer = StringBuffer();
    buffer.writeln('=== Provider Diagnostics ===');

    for (final entry in _metrics.entries) {
      final diag = getDiagnostics(entry.key);
      buffer.writeln('\n${diag.providerName}:');
      buffer.writeln(
        '  Requests: ${diag.totalRequests} (${diag.successfulRequests} ok, ${diag.failedRequests} failed)',
      );
      buffer.writeln(
        '  Success rate: ${(diag.successRate * 100).toStringAsFixed(1)}%',
      );
      buffer.writeln(
        '  Avg latency: ${diag.averageLatencyMs.toStringAsFixed(0)}ms',
      );
      buffer.writeln(
        '  Speed: ${diag.averageSpeedCharsPerSec.toStringAsFixed(0)} chars/s',
      );
    }

    return buffer.toString();
  }
}

class _ProviderMetrics {
  int totalRequests = 0;
  int successfulRequests = 0;
  int failedRequests = 0;
  int totalLatencyMs = 0;
  int totalChars = 0;
  DateTime? lastSuccess;
}
