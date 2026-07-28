import 'dart:io';
import 'package:syncfusion_flutter_pdf/pdf.dart';
import '../entities/document_content.dart';
import '../entities/document_parser.dart';

/// Parser for PDF files using Syncfusion Flutter PDF.
/// Extracts text from each page while preserving page structure.
class PdfParser extends DocumentParser {
  @override
  String get name => 'PDF Parser';

  @override
  List<String> get supportedExtensions => ['pdf'];

  @override
  Future<ImportResult> parse(String filePath) async {
    try {
      final file = File(filePath);
      if (!await file.exists()) {
        return const ImportResult.failure(ImportError(
          type: ImportErrorType.fileNotFound,
          message: 'File not found',
        ));
      }

      final fileSize = await file.length();
      if (fileSize == 0) {
        return const ImportResult.failure(ImportError(
          type: ImportErrorType.fileEmpty,
          message: 'File is empty',
        ));
      }

      // Read file bytes
      final bytes = await file.readAsBytes();

      // Validate PDF header
      if (!_isPdfFile(bytes)) {
        return const ImportResult.failure(ImportError(
          type: ImportErrorType.fileCorrupted,
          message: 'Not a valid PDF file',
          details: 'File does not start with %PDF header',
          filePath: filePath,
        ));
      }

      // Open and extract text from PDF
      final PdfDocument document;
      try {
        document = PdfDocument(inputBytes: bytes);
      } catch (e) {
        return ImportResult.failure(ImportError(
          type: ImportErrorType.fileCorrupted,
          message: 'Failed to open PDF: $e',
          filePath: filePath,
        ));
      }

      final pages = <DocumentPageContent>[];
      final allText = StringBuffer();
      int totalPages = 0;

      try {
        totalPages = document.pages.count;

        for (int i = 0; i < totalPages; i++) {
          final page = document.pages[i];
          final extractor = PdfTextExtractor(document);
          final pageText = extractor.extractText(
            startPageIndex: i,
            endPageIndex: i,
          );

          if (pageText.trim().isNotEmpty) {
            pages.add(DocumentPageContent(
              pageNumber: i + 1,
              text: pageText.trim(),
            ));
            allText.write(pageText.trim());
            allText.write('\n\n');
          }
        }
      } finally {
        document.dispose();
      }

      final fullText = allText.toString().trim();
      if (fullText.isEmpty) {
        return const ImportResult.failure(ImportError(
          type: ImportErrorType.fileEmpty,
          message: 'PDF contains no extractable text',
          details: 'The PDF may be a scanned image. Try OCR instead.',
          filePath: filePath,
        ));
      }

      // Extract metadata
      final metadata = <String, String>{
        'parser': name,
        'totalPages': totalPages.toString(),
        'pagesWithText': pages.length.toString(),
        'fileSize': _formatFileSize(fileSize),
      };

      return ImportResult.success(DocumentContent(
        extractedText: fullText,
        pages: pages,
        metadata: metadata,
        fileName: filePath.split('/').last,
        fileExtension: 'pdf',
      ));
    } on FileSystemException catch (e) {
      return ImportResult.failure(ImportError(
        type: ImportErrorType.parsingFailed,
        message: 'Failed to read file: ${e.message}',
        details: e.osError?.message,
        filePath: filePath,
      ));
    } catch (e) {
      return ImportResult.failure(ImportError(
        type: ImportErrorType.parsingFailed,
        message: 'PDF parsing failed: $e',
        filePath: filePath,
      ));
    }
  }

  /// Check if bytes start with PDF magic number.
  bool _isPdfFile(List<int> bytes) {
    if (bytes.length < 5) return false;
    // PDF files start with %PDF
    return bytes[0] == 0x25 && // %
        bytes[1] == 0x50 && // P
        bytes[2] == 0x44 && // D
        bytes[3] == 0x46; // F
  }

  String _formatFileSize(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
}
