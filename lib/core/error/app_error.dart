/// Central error types and structured error representation for the application.
///
/// Provides a unified error model that wraps exceptions from any layer
/// (network, OCR, translation, storage, etc.) into a typed, user-friendly
/// structure suitable for both logging and UI display.
library;

/// All app error types.
enum ErrorType {
  network,
  authentication,
  ocr,
  translation,
  file,
  parsing,
  storage,
  permission,
  unknown,
}

/// Structured app error.
///
/// Wraps any error encountered in the application with a categorized [type],
/// a developer-facing [message], and a user-facing [userMessage]. Preserves
/// the [originalError] and optional [stackTrace] for debugging.
class AppError {
  /// The category of error.
  final ErrorType type;

  /// Technical error message (for logging / debugging).
  final String message;

  /// Optional additional details about the error.
  final String? details;

  /// The original error object, if any.
  final dynamic originalError;

  /// The original stack trace, if available.
  final StackTrace? stackTrace;

  /// Whether the operation that caused this error can be retried.
  final bool canRetry;

  const AppError({
    required this.type,
    required this.message,
    this.details,
    this.originalError,
    this.stackTrace,
    this.canRetry = true,
  });

  /// User-friendly message.
  String get userMessage {
    switch (type) {
      case ErrorType.network:
        return 'Connection problem. Please check your internet and try again.';
      case ErrorType.authentication:
        return 'Authentication failed. Please check your API key.';
      case ErrorType.ocr:
        return 'Text recognition failed. The image may be too low quality.';
      case ErrorType.translation:
        return 'Translation failed. Please try again or switch provider.';
      case ErrorType.file:
        return 'File operation failed. Please check file permissions.';
      case ErrorType.parsing:
        return 'Could not read this file format.';
      case ErrorType.storage:
        return 'Storage error. Please check available space.';
      case ErrorType.permission:
        return 'Permission denied. Please grant required permissions.';
      case ErrorType.unknown:
        return 'An unexpected error occurred. Please try again.';
    }
  }

  /// Create a copy with optional field overrides.
  AppError copyWith({
    ErrorType? type,
    String? message,
    String? details,
    dynamic originalError,
    StackTrace? stackTrace,
    bool? canRetry,
  }) {
    return AppError(
      type: type ?? this.type,
      message: message ?? this.message,
      details: details ?? this.details,
      originalError: originalError ?? this.originalError,
      stackTrace: stackTrace ?? this.stackTrace,
      canRetry: canRetry ?? this.canRetry,
    );
  }

  @override
  String toString() => '[${type.name}] $message';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AppError &&
          runtimeType == other.runtimeType &&
          type == other.type &&
          message == other.message;

  @override
  int get hashCode => Object.hash(type, message);
}
