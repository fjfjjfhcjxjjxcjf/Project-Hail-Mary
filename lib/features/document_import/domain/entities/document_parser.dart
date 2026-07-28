import '../entities/document_content.dart';

/// Typed import error types — no generic exceptions to UI.
enum ImportErrorType {
  unsupportedFormat,
  corruptedFile,
  passwordProtected,
  fileNotFound,
  fileEmpty,
  parseFailed,
  outOfMemory,
  ocrRequired,
  permissionDenied,
  cancelled,
  unknown,
}

/// Structured error returned by parsers instead of throwing exceptions.
class ImportError {
  final ImportErrorType type;
  final String message;
  final String? details;
  final String? filePath;
  final String? parserName;

  const ImportError({
    required this.type,
    required this.message,
    this.details,
    this.filePath,
    this.parserName,
  });

  @override
  String toString() => 'ImportError(${type.name}): $message';
}

/// Warning generated during parsing — not fatal.
class ImportWarning {
  final String message;
  final String? details;

  const ImportWarning(this.message, {this.details});
}

/// Result of a document import operation.
/// Always contains either content or error + warnings.
class ParserResult {
  final DocumentContent? content;
  final ImportError? error;
  final List<ImportWarning> warnings;
  final String parserName;
  final Duration elapsedTime;

  const ParserResult.success({
    required this.content,
    this.warnings = const [],
    required this.parserName,
    required this.elapsedTime,
  }) : error = null;

  const ParserResult.failure({
    required this.error,
    this.warnings = const [],
    required this.parserName,
    required this.elapsedTime,
  }) : content = null;

  bool get isSuccess => content != null;
  bool get isError => error != null;
  bool get hasWarnings => warnings.isNotEmpty;
}
