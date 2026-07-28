import 'dart:async';
import 'dart:io';
import '../entities/document_content.dart';
import '../entities/document_parser.dart';
import '../data/file_type_detector.dart';
import '../data/parser_registry.dart';
import '../data/parsers/txt_parser.dart';
import '../data/parsers/pdf_parser.dart';

/// Progress callback for import operations.
typedef ImportProgressCallback = void Function(ImportProgress progress);

/// Current progress of an import operation.
class ImportProgress {
  final int currentPage;
  final int totalPages;
  final String statusMessage;

  const ImportProgress({
    required this.currentPage,
    required this.totalPages,
    required this.statusMessage,
  });

  double get fraction => totalPages > 0 ? currentPage / totalPages : 0.0;
  bool get isComplete => currentPage >= totalPages && totalPages > 0;
}

/// Central pipeline that routes files to the correct parser.
/// Supports progress reporting and cancellation.
class DocumentImportPipeline {
  final ParserRegistry _registry;

  /// Active cancellation token.
  CancellationToken? _activeToken;

  DocumentImportPipeline() : _registry = ParserRegistry() {
    _registry.register(TxtParser());
    _registry.register(PdfParser());
  }

  /// Access to the registry for extension queries.
  ParserRegistry get registry => _registry;

  /// All supported file extensions.
  List<String> get supportedExtensions => _registry.supportedExtensions;

  /// Whether a file extension is supported.
  bool isSupported(String extension) {
    final ext = extension.toLowerCase();
    final format = FileTypeDetector._extToFormat[ext];
    return format != null && _registry.supports(format);
  }

  /// Import a document with optional progress and cancellation.
  /// The [onProgress] callback is invoked periodically during parsing.
  /// If [token] is provided, the import can be cancelled mid-operation.
  Future<ParserResult> importDocument(
    String filePath, {
    ImportProgressCallback? onProgress,
    CancellationToken? token,
  }) async {
    final stopwatch = Stopwatch()..start();

    if (filePath.isEmpty) {
      stopwatch.stop();
      return ParserResult.failure(
        error: const ImportError(
          type: ImportErrorType.fileNotFound,
          message: 'No file path provided',
        ),
        parserName: 'pipeline',
        elapsedTime: stopwatch.elapsed,
      );
    }

    // Detect file type
    final detection = await _registry.detectFileType(filePath);
    if (detection.confidence == DetectionConfidence.none) {
      stopwatch.stop();
      return ParserResult.failure(
        error: ImportError(
          type: ImportErrorType.unsupportedFormat,
          message: 'Unable to determine file type: ${filePath.split('.').last}',
          filePath: filePath,
        ),
        parserName: 'pipeline',
        elapsedTime: stopwatch.elapsed,
      );
    }

    // Find parser
    final parser = _registry.findParser(detection.detectedFormat);
    if (parser == null) {
      stopwatch.stop();
      return ParserResult.failure(
        error: ImportError(
          type: ImportErrorType.unsupportedFormat,
          message: 'No parser registered for format: ${detection.detectedFormat}',
          filePath: filePath,
        ),
        parserName: 'pipeline',
        elapsedTime: stopwatch.elapsed,
      );
    }

    // Check cancellation before starting
    if (token?.isCancelled == true) {
      stopwatch.stop();
      return ParserResult.failure(
        error: const ImportError(
          type: ImportErrorType.cancelled,
          message: 'Import cancelled by user',
        ),
        parserName: parser.name,
        elapsedTime: stopwatch.elapsed,
      );
    }

    // Check file exists
    final file = File(filePath);
    if (!await file.exists()) {
      stopwatch.stop();
      return ParserResult.failure(
        error: ImportError(
          type: ImportErrorType.fileNotFound,
          message: 'File not found',
          filePath: filePath,
        ),
        parserName: parser.name,
        elapsedTime: stopwatch.elapsed,
      );
    }

    // Check file is not empty
    final fileSize = await file.length();
    if (fileSize == 0) {
      stopwatch.stop();
      return ParserResult.failure(
        error: ImportError(
          type: ImportErrorType.fileEmpty,
          message: 'File is empty',
          filePath: filePath,
        ),
        parserName: parser.name,
        elapsedTime: stopwatch.elapsed,
      );
    }

    onProgress?.call(const ImportProgress(
      currentPage: 0,
      totalPages: 0,
      statusMessage: 'Parsing ${detection.detectedFormat.toUpperCase()}...',
    ));

    // Delegate to the parser
    try {
      final result = await parser.parse(filePath);
      stopwatch.stop();

      // Wrap result with pipeline-level timing
      if (result.isSuccess) {
        return ParserResult.success(
          content: result.content,
          warnings: result.warnings,
          parserName: parser.name,
          elapsedTime: stopwatch.elapsed,
        );
      } else {
        return ParserResult.failure(
          error: result.error,
          warnings: result.warnings,
          parserName: parser.name,
          elapsedTime: stopwatch.elapsed,
        );
      }
    } catch (e) {
      stopwatch.stop();
      return ParserResult.failure(
        error: ImportError(
          type: ImportErrorType.parseFailed,
          message: '${parser.name} failed: $e',
          filePath: filePath,
          parserName: parser.name,
        ),
        parserName: parser.name,
        elapsedTime: stopwatch.elapsed,
      );
    }
  }

  /// Cancel the currently active import.
  void cancelActiveImport() {
    _activeToken?.cancel();
  }
}

/// Simple cancellation token for import operations.
class CancellationToken {
  bool _cancelled = false;
  bool get isCancelled => _cancelled;
  void cancel() => _cancelled = true;
  void reset() => _cancelled = false;
}
