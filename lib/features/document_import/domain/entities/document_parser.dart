import '../entities/document_content.dart';

/// Error types for document import failures.
enum ImportErrorType {
  fileNotFound,
  fileCorrupted,
  fileUnsupported,
  fileEmpty,
  parsingFailed,
  permissionDenied,
  unknown,
}

/// Structured error returned by parsers instead of throwing exceptions.
class ImportError {
  final ImportErrorType type;
  final String message;
  final String? details;
  final String? filePath;

  const ImportError({
    required this.type,
    required this.message,
    this.details,
    this.filePath,
  });

  @override
  String toString() => 'ImportError(${type.name}): $message';
}

/// Result of a document import operation — either content or error.
class ImportResult {
  final DocumentContent? content;
  final ImportError? error;

  const ImportResult.success(this.content)
      : error = null;

  const ImportResult.failure(this.error)
      : content = null;

  bool get isSuccess => content != null;
  bool get isError => error != null;
}

/// Interface that every document parser must implement.
abstract class DocumentParser {
  /// Human-readable name of this parser (e.g., 'PDF Parser').
  String get name;

  /// File extensions this parser handles (e.g., ['pdf']).
  List<String> get supportedExtensions;

  /// Parse a file at [filePath] and return extracted content.
  Future<ImportResult> parse(String filePath);
}
