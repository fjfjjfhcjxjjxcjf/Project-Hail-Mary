import 'dart:io';
import '../entities/document_content.dart';
import '../entities/document_parser.dart';
import '../data/parsers/txt_parser.dart';
import '../data/parsers/pdf_parser.dart';

/// Central pipeline that routes files to the correct parser.
/// This is the ONLY entry point for file import in the app.
class DocumentImportPipeline {
  final List<DocumentParser> _parsers = [];
  final List<String> _imageExtensions = [
    'png', 'jpg', 'jpeg', 'webp', 'bmp', 'tiff', 'gif',
  ];

  DocumentImportPipeline() {
    // Register built-in parsers
    _parsers.add(TxtParser());
    _parsers.add(PdfParser());
    // Future: _parsers.add(EpubParser());
    // Future: _parsers.add(DocxParser());
    // Future: _parsers.add(CbzParser());
  }

  /// Register a custom parser (for plugins or future formats).
  void registerParser(DocumentParser parser) {
    _parsers.add(parser);
  }

  /// All supported file extensions across all registered parsers.
  List<String> get supportedExtensions {
    return _parsers.expand((p) => p.supportedExtensions).toList();
  }

  /// Extensions treated as images (handled by OCR pipeline, not parsers).
  List<String> get imageExtensions => List.unmodifiable(_imageExtensions);

  /// Whether a file extension is supported (by any parser or as an image).
  bool isSupported(String extension) {
    final ext = extension.toLowerCase();
    return supportedExtensions.contains(ext) || _imageExtensions.contains(ext);
  }

  /// Whether a file extension is an image type.
  bool isImage(String extension) {
    return _imageExtensions.contains(extension.toLowerCase());
  }

  /// Import a document file. Routes to the correct parser based on extension.
  /// Returns an [ImportResult] with either content or a structured error.
  Future<ImportResult> importDocument(String filePath) async {
    if (filePath.isEmpty) {
      return const ImportResult.failure(ImportError(
        type: ImportErrorType.fileNotFound,
        message: 'No file path provided',
      ));
    }

    final ext = filePath.split('.').last.toLowerCase();

    // Find a parser that handles this extension
    DocumentParser? parser;
    for (final p in _parsers) {
      if (p.supportedExtensions.contains(ext)) {
        parser = p;
        break;
      }
    }

    if (parser == null) {
      return ImportResult.failure(ImportError(
        type: ImportErrorType.fileUnsupported,
        message: 'Unsupported file format: .$ext',
        details: 'Supported: ${supportedExtensions.join(", ")}',
        filePath: filePath,
      ));
    }

    try {
      return await parser.parse(filePath);
    } catch (e) {
      return ImportResult.failure(ImportError(
        type: ImportErrorType.parsingFailed,
        message: '${parser.name} failed: $e',
        filePath: filePath,
      ));
    }
  }
}
