import 'dart:io';

import 'package:syncfusion_flutter_pdf/pdf.dart';

import '../../domain/entities/document_content.dart';
import '../../domain/entities/document_parser.dart';

/// Filtered Parser for PDF files using Syncfusion Flutter PDF.
/// Filters out non-translatable headers, footers, URLs, and page numbers.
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

      final bytes = await file.readAsBytes();
      if (!_isPdfFile(bytes)) {
        sw.stop();
        return ParserResult.failure(
          error: const ImportError(
            type: ImportErrorType.corruptedFile,
            message: 'Not a valid PDF file',
          ),
          parserName: name,
          elapsedTime: sw.elapsed,
        );
      }

      final PdfDocument document;
      try {
        document = PdfDocument(inputBytes: bytes);
      } catch (e) {
        sw.stop();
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

          final cleanedText = _filterNonTranslatableContent(pageText);

          if (cleanedText.trim().isNotEmpty) {
            pageContents.add(
              DocumentPage(pageNumber: i + 1, text: cleanedText),
            );
            allText.write(cleanedText);
            allText.write('\n\n');
          } else {
            warnings.add(
              ImportWarning(
                'Page ${i + 1} contains no translatable text after filtering',
              ),
            );
          }
        }
      } finally {
        document.dispose();
      }

      final fullText = allText.toString().trim();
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

  /// Filters out URLs, standalone page numbers, and typical headers/footers
  String _filterNonTranslatableContent(String rawText) {
    final lines = rawText.split('\n');
    final filteredLines = <String>[];

    final urlRegex = RegExp(r'https?://\S+|www\.\S+');
    final pageNumRegex = RegExp(
      r'^(page\s*)?\d+(\s*of\s*\d+)?$',
      caseSensitive: false,
    );

    for (final line in lines) {
      final trimmed = line.trim();
      if (trimmed.isEmpty) continue;
      if (urlRegex.hasMatch(trimmed)) continue;
      if (pageNumRegex.hasMatch(trimmed)) continue;
      if (trimmed.length <= 2 && int.tryParse(trimmed) != null)
        continue; // Standalone digits

      filteredLines.add(line);
    }

    return filteredLines.join('\n');
  }

  bool _isPdfFile(List<int> bytes) {
    if (bytes.length < 4) return false;
    return bytes[0] == 0x25 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x44 &&
        bytes[3] == 0x46;
  }
}
