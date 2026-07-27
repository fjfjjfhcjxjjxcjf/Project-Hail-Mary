import 'package:logger/logger.dart';

import 'app_error.dart';

/// Central error handling and logging service.
///
/// Classifies raw exceptions into typed [AppError] instances, logs them
/// via [Logger], and maintains an in-memory error log for debugging or
/// diagnostic UI.
class ErrorHandler {
  final Logger _logger = Logger(printer: PrettyPrinter(methodCount: 2));
  final List<AppError> _errorLog = [];

  /// Handle an error from any source.
  ///
  /// Accepts an [error] of any type, classifies it into an [AppError],
  /// logs it, and appends it to the internal error log. Returns the
  /// resulting [AppError] for further handling by the caller.
  AppError handleError(dynamic error, [StackTrace? stackTrace]) {
    AppError appError;

    if (error is AppError) {
      appError = error;
    } else if (error is Exception) {
      appError = _classifyException(error);
    } else {
      appError = AppError(
        type: ErrorType.unknown,
        message: error.toString(),
        originalError: error,
        stackTrace: stackTrace,
      );
    }

    _errorLog.add(appError);
    _logger.e(
      'Error: ${appError.type.name} - ${appError.message}',
      error: appError.originalError,
      stackTrace: stackTrace,
    );

    return appError;
  }

  /// Attempt to classify an [Exception] into a typed [AppError] by
  /// inspecting its string representation for known keywords.
  AppError _classifyException(Exception error) {
    final msg = error.toString().toLowerCase();

    if (msg.contains('socket') ||
        msg.contains('timeout') ||
        msg.contains('connection')) {
      return AppError(
        type: ErrorType.network,
        message: msg,
        originalError: error,
      );
    }
    if (msg.contains('permission') || msg.contains('denied')) {
      return AppError(
        type: ErrorType.permission,
        message: msg,
        originalError: error,
      );
    }
    if (msg.contains('format') || msg.contains('parse') || msg.contains('json')) {
      return AppError(
        type: ErrorType.parsing,
        message: msg,
        originalError: error,
      );
    }
    if (msg.contains('file') ||
        msg.contains('directory') ||
        msg.contains('path')) {
      return AppError(
        type: ErrorType.file,
        message: msg,
        originalError: error,
      );
    }

    return AppError(
      type: ErrorType.unknown,
      message: msg,
      originalError: error,
    );
  }

  /// Get a read-only snapshot of recent errors.
  List<AppError> get recentErrors => List.unmodifiable(_errorLog);

  /// Number of errors currently in the log.
  int get errorCount => _errorLog.length;

  /// Clear the error log.
  void clearLog() => _errorLog.clear();
}
