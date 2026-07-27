import 'package:logger/logger.dart';
import '../entities/document_block.dart';
import '../entities/document_analysis.dart';

/// Comparison view for a block.
class ComparisonView {
  final String blockId;
  final String? originalText;
  final String? ocrText;
  final String? translatedText;
  final String? finalText;
  final int pageNumber;

  const ComparisonView({
    required this.blockId,
    this.originalText,
    this.ocrText,
    this.translatedText,
    this.finalText,
    this.pageNumber = 0,
  });
}

/// Live Compare Service.
/// Provides side-by-side comparison views.
class LiveCompareService {
  final Logger _logger = Logger(printer: PrettyPrinter(methodCount: 0));

  /// Get comparison view for a specific block.
  ComparisonView getBlockComparison(DocumentBlock block) {
    return ComparisonView(
      blockId: block.id,
      originalText: block.text,
      ocrText: block.metadata['ocrOriginal'],
      translatedText: block.translatedText,
      finalText: block.translatedText ?? block.text,
      pageNumber: block.pageNumber,
    );
  }

  /// Get comparison view for an entire page.
  List<ComparisonView> getPageComparison(DocumentAnalysis analysis, int pageIndex) {
    if (pageIndex >= analysis.pages.length) return [];

    final page = analysis.pages[pageIndex];
    return page.blocks.map(getBlockComparison).toList();
  }

  /// Get side-by-side comparison data.
  Map<String, String> getSideBySideData(ComparisonView view) {
    return {
      'Original': view.originalText ?? '',
      'OCR': view.ocrText ?? '(no OCR)',
      'Translated': view.translatedText ?? '(not translated)',
      'Final': view.finalText ?? '',
    };
  }

  /// Generate diff between original and translated.
  String generateDiff(String original, String translated) {
    final buffer = StringBuffer();
    final origWords = original.split(RegExp(r'\s+'));
    final transWords = translated.split(RegExp(r'\s+'));

    int i = 0;
    int j = 0;

    while (i < origWords.length || j < transWords.length) {
      if (i < origWords.length && j < transWords.length) {
        if (origWords[i] == transWords[j]) {
          buffer.write('${origWords[i]} ');
          i++;
          j++;
        } else {
          buffer.write('[-${origWords[i]}-] ');
          buffer.write('[+${transWords[j]}+] ');
          i++;
          j++;
        }
      } else if (i < origWords.length) {
        buffer.write('[-${origWords[i]}-] ');
        i++;
      } else {
        buffer.write('[+${transWords[j]}+] ');
        j++;
      }
    }

    return buffer.toString();
  }
}
