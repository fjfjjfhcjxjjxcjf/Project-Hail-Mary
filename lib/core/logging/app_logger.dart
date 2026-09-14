import 'dart:io';

import 'package:logger/logger.dart';
import 'package:path_provider/path_provider.dart';

/// Professional logging service with file export.
class AppLogger {
  late final Logger _logger;
  final List<String> _logBuffer = [];
  final int _maxBufferSize = 1000;

  AppLogger() {
    _logger = Logger(
      printer: PrettyPrinter(methodCount: 3),
      level: Level.debug,
    );
  }

  void info(String message) {
    _logger.i(message);
    _buffer('INFO', message);
  }

  void warning(String message) {
    _logger.w(message);
    _buffer('WARN', message);
  }

  void error(String message, [dynamic error, StackTrace? stackTrace]) {
    _logger.e(message, error: error, stackTrace: stackTrace);
    _buffer('ERROR', '$message ${error ?? ''}');
  }

  void debug(String message) {
    _logger.d(message);
    _buffer('DEBUG', message);
  }

  void _buffer(String level, String message) {
    final timestamp = DateTime.now().toIso8601String();
    _logBuffer.add('[$timestamp] [$level] $message');
    if (_logBuffer.length > _maxBufferSize) {
      _logBuffer.removeAt(0);
    }
  }

  /// Export logs to file.
  Future<String> exportLogs() async {
    final dir = await getApplicationDocumentsDirectory();
    final file = File('${dir.path}/doclingo_logs.txt');
    await file.writeAsString(_logBuffer.join('\n'));
    return file.path;
  }

  List<String> get recentLogs => List.unmodifiable(_logBuffer);
  void clearBuffer() => _logBuffer.clear();
}
