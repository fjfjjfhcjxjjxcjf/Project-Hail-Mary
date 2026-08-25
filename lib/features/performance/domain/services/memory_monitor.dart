import 'package:logger/logger.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Service for monitoring app memory usage
class MemoryMonitor {
  final Logger _logger = Logger(printer: PrettyPrinter(methodCount: 0));
  
  static const int _warningThresholdMB = 200;
  static const int _criticalThresholdMB = 400;
  
  int _lastCheckedUsageMB = 0;
  DateTime? _lastCheckTime;

  /// Get current memory usage in MB
  int getMemoryUsageMB() {
    // Use debugGetAllocations to estimate memory usage
    // This is a simplified approach - in production, use system info
    try {
      // Try to get memory info from system
      // This is a placeholder - actual implementation would need platform channels
      return _lastCheckedUsageMB;
    } catch (e) {
      _logger.e('Error getting memory usage: $e');
      return 0;
    }
  }

  /// Check memory usage and log warnings
  Map<String, dynamic> checkMemory() {
    final usageMB = getMemoryUsageMB();
    final now = DateTime.now();
    
    _lastCheckedUsageMB = usageMB;
    _lastCheckTime = now;
    
    _logger.d('Memory usage: ${usageMB}MB');
    
    if (usageMB > _criticalThresholdMB) {
      _logger.w('CRITICAL: Memory usage is high: ${usageMB}MB');
      return {
        'status': 'critical',
        'usageMB': usageMB,
        'thresholdMB': _criticalThresholdMB,
        'message': 'Memory usage is critically high. Consider clearing caches.',
      };
    } else if (usageMB > _warningThresholdMB) {
      _logger.w('WARNING: Memory usage is high: ${usageMB}MB');
      return {
        'status': 'warning',
        'usageMB': usageMB,
        'thresholdMB': _warningThresholdMB,
        'message': 'Memory usage is elevated. Monitor for issues.',
      };
    }
    
    return {
      'status': 'normal',
      'usageMB': usageMB,
      'thresholdMB': _warningThresholdMB,
    };
  }

  /// Get last checked memory usage
  int getLastCheckedUsageMB() => _lastCheckedUsageMB;

  /// Get last check time
  DateTime? getLastCheckTime() => _lastCheckTime;

  /// Force garbage collection (best effort)
  void forceGC() {
    _logger.i('Requesting garbage collection');
    // Dart doesn't expose GC control directly, but we can trigger it
    // by creating and disposing of temporary objects
    for (int i = 0; i < 100; i++) {
      final buffer = List<int>.filled(1024, i % 256);
    }
  }

  /// Get memory stats for debugging
  Map<String, dynamic> getMemoryStats() {
    return {
      'lastCheckedMB': _lastCheckedUsageMB,
      'lastCheckTime': _lastCheckTime?.toIso8601String(),
    };
  }
}

/// Provider for memory monitor
final memoryMonitorProvider = Provider<MemoryMonitor>((ref) {
  return MemoryMonitor();
});

/// Provider for memory usage
final memoryUsageProvider = Provider<int>((ref) {
  final monitor = ref.watch(memoryMonitorProvider);
  return monitor.getLastCheckedUsageMB();
});

/// Provider for memory status (normal/warning/critical)
final memoryStatusProvider = Provider<String>((ref) {
  final monitor = ref.watch(memoryMonitorProvider);
  final stats = monitor.checkMemory();
  return stats['status'] as String;
});
