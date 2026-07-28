import 'package:logger/logger.dart';
import '../entities/document_block.dart';

/// OCR Correction AI.
/// Automatically fixes common OCR mistakes before translation.
class OcrCorrectionService {
  final Logger _logger = Logger(printer: PrettyPrinter(methodCount: 0));

  /// Common OCR mistake patterns.
  static const Map<String, String> _commonMistakes = {
    'O': '0', 'o': '0', // Zero vs O
    'l': '1', 'I': '1', // One vs l vs I
    'rn': 'm', 'm': 'rn', // rn vs m
    'cl': 'd', 'd': 'cl', // cl vs d
    'vv': 'w', 'w': 'vv', // vv vs w
    'li': 'h', 'h': 'li', // li vs h
    'uu': 'w', 'ii': 'u', // uu vs w, ii vs u
  };

  /// Fix common OCR mistakes in a text block.
  String fixOcrMistakes(String text) {
    if (text.isEmpty) return text;

    String fixed = text;

    // Fix common character confusions (context-aware)
    fixed = _fixContextualMistakes(fixed);

    // Fix common word-level mistakes
    fixed = _fixWordMistakes(fixed);

    // Fix spacing issues
    fixed = _fixSpacingIssues(fixed);

    return fixed;
  }

  /// Fix context-aware character confusions.
  String _fixContextualMistakes(String text) {
    // Fix "O" vs "0" in numbers
    final numberPattern = RegExp(r'\b(\d[Oo]\d)\b');
    String result = text.replaceAllMapped(numberPattern, (match) {
      return match.group(0)!.replaceAll('O', '0').replaceAll('o', '0');
    });

    // Fix "I" vs "l" in words (lowercase l often misread as I)
    // Only fix when "I" appears in middle of lowercase word
    result = result.replaceAllMapped(RegExp(r'(?<=[a-z])I(?=[a-z])'), (match) {
      return 'l';
    });

    // Fix "l" vs "1" in common words
    final commonWords = ['the', 'this', 'that', 'with', 'from', 'they', 'them', 'then', 'than'];
    for (final word in commonWords) {
      final pattern = RegExp(word.replaceAll('l', '[lI1]'), caseSensitive: false);
      result = result.replaceAllMapped(pattern, (match) {
        return word;
      });
    }

    return result;
  }

  /// Fix common word-level OCR mistakes.
  String _fixWordMistakes(String text) {
    final wordMistakes = {
      'tlie': 'the', 'tbe': 'the', 'tne': 'the',
      'witb': 'with', 'witli': 'with',
      'wben': 'when', 'wbere': 'where',
      'tbey': 'they', 'tbem': 'them',
      'alsd': 'also', 'als0': 'also',
      'bef ore': 'before',
      'aft er': 'after',
      'wi th': 'with',
      'fr om': 'from',
      'th at': 'that',
      'th is': 'this',
    };

    String fixed = text;
    for (final entry in wordMistakes.entries) {
      fixed = fixed.replaceAll(entry.key, entry.value);
    }

    return fixed;
  }

  /// Fix spacing issues caused by OCR.
  String _fixSpacingIssues(String text) {
    String fixed = text;

    // Fix double spaces
    fixed = fixed.replaceAll(RegExp(r' {2,}'), ' ');

    // Fix spaces around punctuation
    fixed = fixed.replaceAll(RegExp(r'\s+([.,!?;:])'), r'$1');

    // Fix missing space after punctuation
    result = result.replaceAllMapped(RegExp(r'([.,!?])([A-Za-z])'), (match) {
      return '${match.group(1)} ${match.group(2)}';
    });

    return fixed;
  }

  /// Correct a block's text and update confidence.
  DocumentBlock correctBlock(DocumentBlock block) {
    if (block.text.isEmpty) return block;

    final originalText = block.text;
    final correctedText = fixOcrMistakes(originalText);

    if (correctedText != originalText) {
      _logger.d('OCR corrected: "$originalText" → "$correctedText"');

      final metadata = Map<String, String>.from(block.metadata);
      metadata['ocrCorrected'] = 'true';
      metadata['ocrOriginal'] = originalText;

      return block.copyWith(
        text: correctedText,
        metadata: metadata,
      );
    }

    return block;
  }

  /// Correct all blocks in a list.
  List<DocumentBlock> correctBlocks(List<DocumentBlock> blocks) {
    return blocks.map(correctBlock).toList();
  }

  /// Get correction statistics.
  Map<String, dynamic> getStats(List<DocumentBlock> blocks) {
    int total = blocks.length;
    int corrected = blocks.where((b) =>
      b.metadata['ocrCorrected'] == 'true'
    ).length;

    return {
      'totalBlocks': total,
      'correctedBlocks': corrected,
      'correctionRate': total > 0 ? corrected / total : 0.0,
    };
  }
}
