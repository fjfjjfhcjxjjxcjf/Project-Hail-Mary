import 'dart:io';
import '../domain/entities/document_content.dart';
import '../domain/entities/document_parser.dart';
import '../data/file_type_detector.dart';
import '../data/parser_registry.dart';

/// Processes documents similar to Calibre: extracts text, images, and metadata.
/// Separates content into translatable text and non-text elements.
class DocumentProcessor {
  /// Process a document file and extract structured content.
  static Future<DocumentProcessingResult> processDocument(String filePath) async {
    final stopwatch = Stopwatch()..start();
    
    try {
      // Detect file type
      final detection = FileTypeDetector.detect(filePath);
      if (detection == null) {
        return DocumentProcessingResult.error(
          error: ImportError(
            type: ImportErrorType.unsupportedFormat,
            message: 'Unsupported file format',
            details: 'Could not detect file type for: $filePath',
          ),
        );
      }

      // Get appropriate parser
      final parser = ParserRegistry.getParser(detection.detectedFormat);
      if (parser == null) {
        return DocumentProcessingResult.error(
          error: ImportError(
            type: ImportErrorType.unsupportedFormat,
            message: 'No parser available for ${detection.detectedFormat}',
          ),
        );
      }

      // Parse the document
      final parseResult = await parser.parse(filePath);
      if (!parseResult.isSuccess) {
        return DocumentProcessingResult.error(error: parseResult.error!);
      }

      final document = parseResult.content!;
      
      // Process the document content
      final processedContent = _processContent(document);
      
      stopwatch.stop();
      
      return DocumentProcessingResult.success(
        originalDocument: document,
        processedContent: processedContent,
        metadata: ProcessedMetadata(
          fileName: File(filePath).uri.pathSegments.last,
          fileSize: File(filePath).lengthSync(),
          detectedFormat: detection.detectedFormat,
          detectionConfidence: detection.confidence.name,
          parserUsed: parser.name,
          processingTimeMs: stopwatch.elapsedMilliseconds,
          pageCount: document.pages.length,
          totalTextLength: processedContent.extractedText.length,
          imageCount: processedContent.images.length,
          hasTables: processedContent.tables.isNotEmpty,
        ),
      );
    } catch (e) {
      stopwatch.stop();
      return DocumentProcessingResult.error(
        error: ImportError(
          type: ImportErrorType.parseFailed,
          message: 'Failed to process document',
          details: e.toString(),
        ),
      );
    }
  }

  /// Process document content into structured format.
  static ProcessedContent _processContent(DocumentContent document) {
    final extractedText = StringBuffer();
    final images = <DocumentImage>[];
    final tables = <DataTable>[];
    final footnotes = <String>[];
    final references = <String>[];

    for (final page in document.pages) {
      // Extract text from page
      if (page.text.isNotEmpty) {
        extractedText.writeln(page.text);
        extractedText.writeln(); // Add spacing between pages
      }

      // Extract images
      images.addAll(page.images);

      // Extract tables (if available in page)
      // TODO: Parse tables from page content if supported
    }

    // Extract metadata
    if (document.metadata.title != null) {
      footnotes.add('Title: ${document.metadata.title}');
    }
    if (document.metadata.author != null) {
      footnotes.add('Author: ${document.metadata.author}');
    }

    return ProcessedContent(
      extractedText: extractedText.toString().trim(),
      images: images,
      tables: tables,
      footnotes: footnotes,
      references: references,
      readingDirection: document.readingDirection,
    );
  }
}

/// Result of document processing.
class DocumentProcessingResult {
  final bool isSuccess;
  final DocumentContent? originalDocument;
  final ProcessedContent? processedContent;
  final ProcessedMetadata? metadata;
  final ImportError? error;

  const DocumentProcessingResult._({
    required this.isSuccess,
    this.originalDocument,
    this.processedContent,
    this.metadata,
    this.error,
  });

  factory DocumentProcessingResult.success({
    required DocumentContent originalDocument,
    required ProcessedContent processedContent,
    required ProcessedMetadata metadata,
  }) {
    return DocumentProcessingResult._(
      isSuccess: true,
      originalDocument: originalDocument,
      processedContent: processedContent,
      metadata: metadata,
    );
  }

  factory DocumentProcessingResult.error({
    required ImportError error,
  }) {
    return DocumentProcessingResult._(
      isSuccess: false,
      error: error,
    );
  }
}

/// Processed content ready for translation.
class ProcessedContent {
  final String extractedText;
  final List<DocumentImage> images;
  final List<DataTable> tables;
  final List<String> footnotes;
  final List<String> references;
  final DocumentReadingDirection readingDirection;

  const ProcessedContent({
    required this.extractedText,
    required this.images,
    required this.tables,
    required this.footnotes,
    required this.references,
    required this.readingDirection,
  });
}

/// Metadata about the processing operation.
class ProcessedMetadata {
  final String fileName;
  final int fileSize;
  final String detectedFormat;
  final String detectionConfidence;
  final String parserUsed;
  final int processingTimeMs;
  final int pageCount;
  final int totalTextLength;
  final int imageCount;
  final bool hasTables;

  const ProcessedMetadata({
    required this.fileName,
    required this.fileSize,
    required this.detectedFormat,
    required this.detectionConfidence,
    required this.parserUsed,
    required this.processingTimeMs,
    required this.pageCount,
    required this.totalTextLength,
    required this.imageCount,
    required this.hasTables,
  });
}

/// Table data extracted from document.
class DataTable {
  final List<List<String>> rows;
  final int rowCount;
  final int columnCount;

  const DataTable({
    required this.rows,
    required this.rowCount,
    required this.columnCount,
  });
}
