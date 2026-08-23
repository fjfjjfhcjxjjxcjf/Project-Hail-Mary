import 'package:flutter_test/flutter_test';
import 'package:project_hail_mary/features/performance/domain/services/memory_monitor.dart';

void main() {
  group('MemoryMonitor', () {
    final monitor = MemoryMonitor();

    test('gets memory usage', () {
      final usage = monitor.getMemoryUsageMB();
      expect(usage, isA<int>());
      expect(usage >= 0, true);
    });

    test('checks memory and returns status', () {
      final stats = monitor.checkMemory();
      expect(stats['status'], anyOf('normal', 'warning', 'critical'));
      expect(stats['usageMB'], isA<int>());
    });

    test('gets last checked usage', () {
      monitor.checkMemory();
      final lastUsage = monitor.getLastCheckedUsageMB();
      expect(lastUsage, isA<int>());
    });

    test('gets last check time', () {
      monitor.checkMemory();
      final time = monitor.getLastCheckTime();
      expect(time, isNotNull);
    });

    test('gets memory stats', () {
      final stats = monitor.getMemoryStats();
      expect(stats['report'], isA<String>());
      expect(stats['lastCheckedMB'], isA<int>());
    });

    test('force GC does not throw', () {
      expect(() => monitor.forceGC(), returnsNormally);
    });
  });
}
