import 'dart:async';

import 'package:logger/logger.dart';

import '../entities/ai_provider.dart';

/// Tracks provider health status and availability.
class ProviderHealthService {
  final Logger _logger = Logger(printer: PrettyPrinter(methodCount: 0));

  final Map<String, ProviderHealth> _health = {};

  /// Get health status for a provider.
  ProviderHealth getHealth(String providerId) {
    return _health[providerId] ?? ProviderHealth.unknown();
  }

  /// Record a successful request.
  void recordSuccess(String providerId) {
    final current = getHealth(providerId);
    _health[providerId] = ProviderHealth(
      isHealthy: true,
      lastSuccess: DateTime.now(),
      lastError: current.lastError,
      consecutiveFailures: 0,
      avgResponseTime: _calculateNewAvg(current.avgResponseTime, 1.0),
    );
    _logger.d('Provider $providerId marked healthy');
  }

  /// Record a failed request.
  void recordFailure(String providerId, String error) {
    final current = getHealth(providerId);
    final failures = current.consecutiveFailures + 1;
    _health[providerId] = ProviderHealth(
      isHealthy: failures < 3, // Mark unhealthy after 3 consecutive failures
      lastSuccess: current.lastSuccess,
      lastError: error,
      consecutiveFailures: failures,
      avgResponseTime: current.avgResponseTime,
    );
    _logger.w('Provider $providerId failure #$failures: $error');
  }

  /// Check if provider is available for use.
  bool isAvailable(String providerId) {
    final health = getHealth(providerId);
    return health.isHealthy;
  }

  /// Get all unhealthy provider IDs.
  List<String> getUnhealthyProviders() {
    return _health.entries
        .where((e) => !e.value.isHealthy)
        .map((e) => e.key)
        .toList();
  }

  /// Reset health for a provider.
  void reset(String providerId) {
    _health.remove(providerId);
  }

  /// Reset all provider health.
  void resetAll() {
    _health.clear();
  }

  double _calculateNewAvg(double? current, double newValue) {
    if (current == null) return newValue;
    return (current + newValue) / 2;
  }
}

/// Health status for a single provider.
class ProviderHealth {
  final bool isHealthy;
  final DateTime? lastSuccess;
  final String? lastError;
  final int consecutiveFailures;
  final double? avgResponseTime;

  const ProviderHealth({
    required this.isHealthy,
    this.lastSuccess,
    this.lastError,
    this.consecutiveFailures = 0,
    this.avgResponseTime,
  });

  factory ProviderHealth.unknown() {
    return const ProviderHealth(isHealthy: true);
  }
}
