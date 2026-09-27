import 'dart:async';
import 'dart:io';

import '../entities/document_content.dart';
import '../entities/document_parser.dart';
import '../../data/file_type_detector.dart';
import '../../data/parser_registry.dart';
import '../../data/parsers/txt_parser.dart';
import '../../data/parsers/pdf_parser.dart';
import '../../data/parsers/epub_parser.dart';
import '../../data/parsers/docx_parser.dart';
import '../../data/parsers/cbz_importer.dart';

typedef ImportProgressCallback = void Function(ImportProgress progress);

class ImportProgress {
  final int currentPage, totalPages;
  final String statusMessage;
  const ImportProgress({
    required this.currentPage,
    required this.totalPages,
    required this.statusMessage,
  });
}

class DocumentImportPipeline {
  final ParserRegistry _registry = ParserRegistry();
  CancellationToken? _activeToken;

  DocumentImportPipeline() {
    _registry.register(TxtParser());
    _registry.register(PdfParser());
    _registry.register(EpubParser());
    _registry.register(DocxParser());
    _registry.register(CbzImporter()); // Replaces ComicParser with robust CBZ importer
  }

  Stream<ParserResult> importDocumentStream(
    String filePath, {
    ImportProgressCallback? onProgress,
    CancellationToken? token,
  }) async* {
    _activeToken = token;
    final stopwatch = Stopwatch()..start();
    if (filePath.isEmpty || !(await File(filePath).exists())) {
      stopwatch.stop();
      yield ParserResult.failure(
        error: const ImportError(
          type: ImportErrorType.fileNotFound,
          message: 'Invalid file',
        ),
        parserName: 'pipeline',
        elapsedTime: stopwatch.elapsed,
      );
      return;
    }

    final detection = await _registry.detectFileType(filePath);
    final parser = _registry.findParser(detection.detectedFormat);
    if (parser == null) {
      stopwatch.stop();
      yield ParserResult.failure(
        error: ImportError(
          type: ImportErrorType.unsupportedFormat,
          message: 'No parser',
        ),
        parserName: 'pipeline',
        elapsedTime: stopwatch.elapsed,
      );
      return;
    }

    try {
      final result = await parser.parse(filePath);
      stopwatch.stop();
      if (_activeToken?.isCancelled == true) {
        yield ParserResult.failure(
          error: const ImportError(
            type: ImportErrorType.cancelled,
            message: 'Cancelled',
          ),
          parserName: parser.name,
          elapsedTime: stopwatch.elapsed,
        );
      } else {
        yield result;
      }
    } catch (e) {
      stopwatch.stop();
      yield ParserResult.failure(
        error: ImportError(
          type: ImportErrorType.parseFailed,
          message: 'Parse failed: $e',
        ),
        parserName: parser.name,
        elapsedTime: stopwatch.elapsed,
      );
    }
  }

  void cancelActiveImport() => _activeToken?.cancel();
}

class CancellationToken {
  bool _cancelled = false;
  bool get isCancelled => _cancelled;
  void cancel() => _cancelled = true;
}
