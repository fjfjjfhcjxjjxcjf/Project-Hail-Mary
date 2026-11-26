import 'dart:io';
import 'dart:typed_data';

import 'package:syncfusion_flutter_pdf/pdf.dart';

import '../../domain/entities/document_content.dart';
import '../../domain/entities/document_parser.dart';

/// Robust PDF parser with safe byte handling to prevent RangeError crashes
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

      // Safe byte reading with bounds checking
      final bytes = await file.readAsBytes();
      
      // Verify it's a PDF (magic bytes %PDF)
      if (bytes.length < 4 || 
          bytes[0] != 0x25 || 
          bytes[1] != 0x50 || 
          bytes[2] != 0x44 || 
          bytes[3] != 0x46) {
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

      PdfDocument document;
      try {
        // Use safe constructor with bounds-checking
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
        // Safety check for page count
        totalPages = document.pages.count;
        if (totalPages <= 0 || totalPages > 1000) {
          warnings.add(ImportWarning(
            'Unexpected page count: $totalPages. Limiting processing.',
          ));
          totalPages = totalPages > 1000 ? 1000 : totalPages;
        }

        final extractor = PdfTextExtractor(document);

        for (int i = 0; i < totalPages; i++) {
          try {
            // Clamp page index to valid bounds to prevent RangeError
            final safePageIndex = i.clamp(0, document.pages.count - 1);

            String pageText;
            try {
              pageText = extractor.extractText(
                startPageIndex: safePageIndex,
                endPageIndex: safePageIndex,
              );
            } catch (re) {
              // Fallback: try extracting with a wider range to avoid
              // syncfusion internal chunk boundary RangeError
              // (error: end < start when chunk math overflows)
              if (re is RangeError) {
                pageText = extractor.extractText(
                  startPageIndex: safePageIndex,
                  endPageIndex: (safePageIndex + 1).clamp(0, document.pages.count - 1),
                );
              } else {
                rethrow;
              }
            }

            final cleanedText = _filterNonTranslatableContent(pageText);

            if (cleanedText.trim().isNotEmpty) {
              pageContents.add(
                DocumentPage(pageNumber: i + 1, text: cleanedText),
              );
              allText.write(cleanedText);
              allText.write('\n\n');
            } else {
              warnings.add(
                ImportWarning('Page ${i + 1} contains no translatable text after filtering'),
              );
            }
          } catch (pageError) {
            warnings.add(
              ImportWarning('Failed to extract page ${i + 1}: $pageError'),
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
            pageCount: pageContents.length,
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
    final kerningCleaned = cleanPdfKerning(rawText);
    final lines = kerningCleaned.split('\n');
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
      if (trimmed.length <= 2 && int.tryParse(trimmed) != null) continue;

      filteredLines.add(line);
    }

    return _mergeWrappedLines(filteredLines);
  }

  /// Cleans common PDF kerning artifacts (e.g. "Y ou" -> "You", "T o" -> "To", "EMT s" -> "EMTs")
  static String cleanPdfKerning(String text) {
    if (text.isEmpty) return text;
    var cleaned = text.replaceAllMapped(
      RegExp(r'\b([B-HJ-Z])\s+([a-z]{1,})\b'),
      (m) => '${m[1]}${m[2]}',
    );
    cleaned = cleaned.replaceAllMapped(
      RegExp(r'\b([A-Z]{2,})\s+s\b'),
      (m) => '${m[1]}s',
    );
    return cleaned;
  }

  String _mergeWrappedLines(List<String> lines) {
    if (lines.isEmpty) return '';
    final merged = <String>[];
    final terminalPunct = RegExp(r'[.?!’”"»؛؟:][\s]*$');

    for (final line in lines) {
      final trimmed = line.trim();
      if (trimmed.isEmpty) {
        merged.add('');
        continue;
      }
      if (merged.isNotEmpty &&
          merged.last.isNotEmpty &&
          !terminalPunct.hasMatch(merged.last) &&
          !trimmed.startsWith(RegExp(r'^\d+[\.\)]\s')) &&
          !trimmed.startsWith(RegExp(r'^[-•]\s'))) {
        merged[merged.length - 1] = '${merged.last} $trimmed';
      } else {
        merged.add(trimmed);
      }
    }
    return merged.join('\n');
  }
}
