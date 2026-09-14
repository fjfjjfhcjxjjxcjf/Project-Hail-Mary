import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'dart:async';
import 'dart:developer' as developer;

/// Crash reporting service
class CrashReportingService {
  static final CrashReportingService _instance =
      CrashReportingService._internal();

  factory CrashReportingService() => _instance;

  CrashReportingService._internal();

  final List<_CrashEvent> _crashHistory = [];
  static const int _maxHistorySize = 50;

  /// Initialize crash reporting
  void init() {
    FlutterError.onError =
        (FlutterErrorDetails details, {bool forceReport = false}) {
          _handleFlutterError(details, forceReport);
        };

    PlatformDispatcher.instance.onError = (Object error, StackTrace stack) {
      _handleDartError(error, stack);
      return true;
    };
  }

  /// Handle Flutter errors
  void _handleFlutterError(FlutterErrorDetails details, bool forceReport) {
    if (kDebugMode) {
      FlutterError.dumpErrorToConsole(details);
      return;
    }

    final crashEvent = _CrashEvent(
      type: 'flutter',
      message: details.exceptionAsString(),
      stackTrace: details.stack?.toString() ?? '',
      context: details.context?.toString() ?? '',
      timestamp: DateTime.now(),
    );

    _crashHistory.add(crashEvent);
    _saveCrashToDisk(crashEvent);

    // In production, you would send this to a crash reporting service
    // For now, we log it
    _logCrash(crashEvent);
  }

  /// Handle Dart errors
  void _handleDartError(Object error, StackTrace stack) {
    if (kDebugMode) return;

    final crashEvent = _CrashEvent(
      type: 'dart',
      message: error.toString(),
      stackTrace: stack.toString(),
      timestamp: DateTime.now(),
    );

    _crashHistory.add(crashEvent);
    _saveCrashToDisk(crashEvent);
    _logCrash(crashEvent);
  }

  /// Log crash details
  void _logCrash(_CrashEvent event) {
    developer.log(
      'CRASH: ${event.type}\n${event.message}\n${event.stackTrace}',
      level: 1000, // Severe
      name: 'CrashReporting',
    );
  }

  /// Save crash to disk for later reporting
  void _saveCrashToDisk(_CrashEvent event) {
    // Implementation would save to a file
    // For now, just log
    print('Crash saved: ${event.timestamp}');
  }

  /// Get crash history
  List<_CrashEvent> getCrashHistory() {
    return List.from(_crashHistory);
  }

  /// Clear crash history
  void clearCrashHistory() {
    _crashHistory.clear();
  }

  /// Get crash count
  int get crashCount => _crashHistory.length;

  /// Check if crashes occurred since last check
  bool hasNewCrashes(int lastCheckedIndex) {
    return _crashHistory.length > lastCheckedIndex;
  }

  /// Send crash report (placeholder for future implementation)
  Future<void> sendCrashReport(_CrashEvent event) async {
    // TODO: Implement with Firebase Crashlytics or similar
    print('Sending crash report: ${event.message}');
  }

  /// Format crash report for display
  String formatCrashReport(_CrashEvent event) {
    return '''
Type: ${event.type}
Message: ${event.message}
Timestamp: ${event.timestamp.toIso8601String()}
Stack Trace:
${event.stackTrace}
''';
  }
}

/// Crash event
class _CrashEvent {
  final String type;
  final String message;
  final String stackTrace;
  final String? context;
  final DateTime timestamp;

  _CrashEvent({
    required this.type,
    required this.message,
    required this.stackTrace,
    this.context,
    required this.timestamp,
  });

  Map<String, dynamic> toJson() {
    return {
      'type': type,
      'message': message,
      'stackTrace': stackTrace,
      'context': context,
      'timestamp': timestamp.toIso8601String(),
    };
  }

  factory _CrashEvent.fromJson(Map<String, dynamic> json) {
    return _CrashEvent(
      type: json['type'] as String,
      message: json['message'] as String,
      stackTrace: json['stackTrace'] as String,
      context: json['context'] as String?,
      timestamp: DateTime.parse(json['timestamp'] as String),
    );
  }
}

/// Provider for crash reporting service
final crashReportingServiceProvider = Provider<CrashReportingService>((ref) {
  return CrashReportingService();
});
