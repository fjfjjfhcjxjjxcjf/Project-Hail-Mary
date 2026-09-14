import 'dart:async';

import 'package:logger/logger.dart';
import 'package:hive/hive.dart';

/// Auto-save service that periodically saves project state.
class AutoSaveService {
  final Logger _logger = Logger(printer: PrettyPrinter(methodCount: 0));
  Timer? _timer;
  final Box _box;
  bool _isDirty = false;

  AutoSaveService(this._box);

  /// Start auto-saving every [interval].
  void start({Duration interval = const Duration(seconds: 30)}) {
    _timer?.cancel();
    _timer = Timer.periodic(interval, (_) => _save());
    _logger.i('Auto-save started (interval: ${interval.inSeconds}s)');
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
  }

  /// Mark current state as needing save.
  void markDirty() => _isDirty = true;

  /// Save a key-value pair immediately.
  Future<void> saveNow(String key, dynamic value) async {
    try {
      await _box.put(key, value);
      _isDirty = false;
      _logger.d('Auto-saved: $key');
    } catch (e) {
      _logger.e('Auto-save failed: $e');
    }
  }

  Future<void> _save() async {
    if (!_isDirty) return;
    try {
      await _box.put('lastSaveTime', DateTime.now().toIso8601String());
      _isDirty = false;
      _logger.d('Auto-save completed');
    } catch (e) {
      _logger.e('Auto-save timer failed: $e');
    }
  }

  /// Get last save time.
  DateTime? get lastSaveTime {
    final ts = _box.get('lastSaveTime');
    return ts != null ? DateTime.tryParse(ts.toString()) : null;
  }

  void dispose() => stop();
}
