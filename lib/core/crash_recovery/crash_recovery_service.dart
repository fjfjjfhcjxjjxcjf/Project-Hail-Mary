import 'package:logger/logger.dart';
import 'package:hive/hive.dart';

/// Crash Recovery Service - saves session state for recovery after crashes.
class CrashRecoveryService {
  final Logger _logger = Logger(printer: PrettyPrinter(methodCount: 0));
  final Box _box;

  CrashRecoveryService(this._box);

  /// Save current session state for recovery.
  Future<void> saveSession({
    required String projectId,
    required int currentPage,
    required Map<String, dynamic> state,
  }) async {
    try {
      await _box.put('crash_recovery', {
        'projectId': projectId,
        'currentPage': currentPage,
        'state': state,
        'timestamp': DateTime.now().toIso8601String(),
      });
    } catch (e) {
      _logger.e('Crash recovery save failed: $e');
    }
  }

  /// Check if there's a session to recover.
  bool get hasRecoverableSession => _box.get('crash_recovery') != null;

  /// Get recoverable session data.
  Map<String, dynamic>? getRecoverableSession() {
    final data = _box.get('crash_recovery');
    if (data == null) return null;
    return Map<String, dynamic>.from(data);
  }

  /// Clear recovery data after successful recovery.
  Future<void> clearRecovery() async {
    await _box.delete('crash_recovery');
  }
}
