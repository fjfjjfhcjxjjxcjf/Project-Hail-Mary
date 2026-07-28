import 'dart:io';
import 'package:syncfusion_flutter_pdf/pdf.dart';
import '../../domain/entities/document_content.dart';
import '../../domain/entities/document_parser.dart';

/// Parser for PDF files using Syncfusion Flutter PDF.
class PdfParser extends DocumentParser {
  @override
  String get name => 'PDF Parser';

  @override
  List<String> get supportedExtensions => ['pdf'];

  @override
  Future<ParserResult> parse(String filePath) async {
    final sw = Stopwatch()..start();
    final warnings = <ImportWarning>[];

    try {
      final file = File(filePath);
      if (!await file.exists()) {
        sw.stop();
        return ParserResult.failure(
          error: const ImportError(
            type: ImportErrorType.fileNotFound,
            message: 'File not found',
          ),
          parserName: name,
          elapsedTime: sw.elapsed,
        );
      }

      final fileSize = await file.length();
      if (fileSize == 0) {
        sw.stop();
        return ParserResult.failure(
          error: const ImportError(
            type: ImportErrorType.fileEmpty,
            message: 'File is empty',
          ),
          parserName: name,
          elapsedTime: sw.elapsed,
        );
      }

      // Read file bytes
      final bytes = await file.readAsBytes();

      // Validate PDF header
      if (!_isPdfFile(bytes)) {
        sw.stop();
        return ParserResult.failure(
          error: const ImportError(
            type: ImportErrorType.corruptedFile,
            message: 'Not a valid PDF file',
            details: 'File does not start with %PDF header',
          ),
          parserName: name,
          elapsedTime: sw.elapsed,
        );
      }

      // Open PDF
      final PdfDocument document;
      try {
        document = PdfDocument(inputBytes: bytes);
      } catch (e) {
        sw.stop();
        // Check if password-protected
        final errorStr = e.toString().toLowerCase();
        if (errorStr.contains('password') || errorStr.contains('encrypt')) {
          return ParserResult.failure(
            error: const ImportError(
              type: ImportErrorType.passwordProtected,
              message: 'PDF is password-protected',
              details: 'Cannot parse encrypted PDFs without the password',
            ),
            parserName: name,
            elapsedTime: sw.elapsed,
          );
        }
        return ParserResult.failure(
          error: ImportError(
            type: ImportErrorType.corruptedFile,
            message: 'Failed to open PDF: $e',
          ),
          parserName: name,
          elapsedTime: sw.elapsed,
        );
      }

      final pageContents = <DocumentPage>[];
      final allText = StringBuffer();
      int totalPages = 0;

      try {
        totalPages = document.pages.count;
        final extractor = PdfTextExtractor(document);

        for (int i = 0; i < totalPages; i++) {
          final pageText = extractor.extractText(
            startPageIndex: i,
            endPageIndex: i,
          );

          if (pageText.trim().isNotEmpty) {
            pageContents.add(DocumentPage(
              pageNumber: i + 1,
              text: pageText.trim(),
            ));
            allText.write(pageText.trim());
            allText.write('\n\n');
          } else {
            warnings.add(ImportWarning(
              'Page ${i + 1} contains no extractable text (may be scanned image)',
            ));
          }
        }
      } finally {
        document.dispose();
      }

      final fullText = allText.toString().trim();
      if (fullText.isEmpty) {
        sw.stop();
        return ParserResult.failure(
          error: const ImportError(
            type: ImportErrorType.ocrRequired,
            message: 'PDF contains no extractable text',
            details: 'The PDF appears to be a scanned document. OCR is required.',
          ),
          warnings: warnings,
          parserName: name,
          elapsedTime: sw.elapsed,
        );
      }

      sw.stop();
      return ParserResult.success(
        content: DocumentContent(
          extractedText: fullText,
          pages: pageContents,
          metadata: DocumentMetadata(
            pageCount: totalPages,
            fileSizeBytes: fileSize,
            parserUsed: name,
            importedAt: DateTime.now(),
          ),
        ),
        warnings: warnings,
        parserName: name,
        elapsedTime: sw.elapsed,
      );
    } on FileSystemException catch (e) {
      sw.stop();
      return ParserResult.failure(
        error: ImportError(
          type: ImportErrorType.parseFailed,
          message: 'Failed to read file: ${e.message}',
          details: e.osError?.message,
          filePath: filePath,
          parserName: name,
        ),
        parserName: name,
        elapsedTime: sw.elapsed,
      );
    } catch (e) {
      sw.stop();
      return ParserResult.failure(
        error: ImportError(
          type: ImportErrorType.parseFailed,
          message: 'PDF parsing failed: $e',
          filePath: filePath,
          parserName: name,
        ),
        parserName: name,
        elapsedTime: sw.elapsed,
      );
    }
  }

  /// Check if bytes start with PDF magic number.
  bool _isPdfFile(List<int> bytes) {
    if (bytes.length < 4) return false;
    return bytes[0] == 0x25 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x44 &&
        bytes[3] == 0x46;
  }
}
