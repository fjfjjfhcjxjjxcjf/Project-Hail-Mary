import 'package:logger/logger.dart';
import 'package:holkimanyus/features/document/domain/entities/document_block.dart';

/// OCR word confidence data.
class OcrWordConfidence {
  final String word;
  final double confidence;
  final int startIndex;
  final int endIndex;

  const OcrWordConfidence({
    required this.word,
    required this.confidence,
    required this.startIndex,
    required this.endIndex,
  });
}

/// OCR Quality Service.
/// Stores OCR confidence and highlights uncertain words.
class OcrQualityService {
  // Logger available for debugging

  /// Analyze confidence for each word in a block.
  List<OcrWordConfidence> analyzeWords(String text, double baseConfidence) {
    if (text.isEmpty) return [];

    final words = text.split(RegExp(r'\s+'));
    final results = <OcrWordConfidence>[];
    int index = 0;

    for (final word in words) {
      // Estimate word-level confidence based on characteristics
      double wordConfidence = baseConfidence;

      // Short words might be less reliable
      if (word.length <= 2) wordConfidence -= 0.1;

      // Words with mixed case might be uncertain
      if (word != word.toLowerCase() && word != word.toUpperCase()) {
        wordConfidence -= 0.05;
      }

      // Words with numbers mixed in
      if (word.contains(RegExp(r'[a-zA-Z].*\d|\d.*[a-zA-Z]'))) {
        wordConfidence -= 0.1;
      }

      results.add(
        OcrWordConfidence(
          word: word,
          confidence: wordConfidence.clamp(0.0, 1.0),
          startIndex: index,
          endIndex: index + word.length,
        ),
      );

      index += word.length + 1; // +1 for space
    }

    return results;
  }

  /// Get words that need review (low confidence).
  List<OcrWordConfidence> getUncertainWords(
    List<OcrWordConfidence> words, {
    double threshold = 0.7,
  }) {
    return words.where((w) => w.confidence < threshold).toList();
  }

  /// Generate highlighted text showing confidence levels.
  String generateConfidenceReport(List<OcrWordConfidence> words) {
    final buffer = StringBuffer();
    buffer.writeln('=== OCR Confidence Report ===');

    int total = words.length;
    int high = words.where((w) => w.confidence >= 0.9).length;
    int medium = words
        .where((w) => w.confidence >= 0.7 && w.confidence < 0.9)
        .length;
    int low = words.where((w) => w.confidence < 0.7).length;

    buffer.writeln('Total words: $total');
    buffer.writeln('High confidence (≥90%): $high');
    buffer.writeln('Medium confidence (70-90%): $medium');
    buffer.writeln('Low confidence (<70%): $low');

    if (low > 0) {
      buffer.writeln('\nWords needing review:');
      for (final word in getUncertainWords(words)) {
        buffer.writeln(
          '  "${word.word}" (${(word.confidence * 100).toStringAsFixed(0)}%)',
        );
      }
    }

    return buffer.toString();
  }
}
