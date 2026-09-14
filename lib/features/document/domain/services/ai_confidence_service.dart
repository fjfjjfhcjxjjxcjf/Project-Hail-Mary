import 'package:logger/logger.dart';

import '../entities/document_block.dart';
import '../entities/document_analysis.dart';

/// Confidence result for a translated block.
class ConfidenceResult {
  final String blockId;
  final double confidence; // 0-1
  final List<String> concerns;
  final bool needsReview;

  const ConfidenceResult({
    required this.blockId,
    required this.confidence,
    this.concerns = const [],
    this.needsReview = false,
  });
}

/// AI Confidence Service.
/// Estimates confidence for every translated segment.
class AiConfidenceService {
  final Logger _logger = Logger(printer: PrettyPrinter(methodCount: 0));

  /// Analyze confidence for a single block.
  ConfidenceResult analyzeBlock(DocumentBlock block) {
    if (block.translatedText == null) {
      return ConfidenceResult(
        blockId: block.id,
        confidence: 0.0,
        needsReview: true,
      );
    }

    final concerns = <String>[];
    double confidence = 0.8; // Base confidence

    // Check translation length ratio
    final ratio = block.translatedText!.length / block.text.length;
    if (ratio > 3.0 || ratio < 0.3) {
      concerns.add('Unusual length ratio: ${ratio.toStringAsFixed(1)}x');
      confidence -= 0.2;
    }

    // Check for untranslated text
    if (block.translatedText == block.text) {
      concerns.add('Text appears untranslated');
      confidence -= 0.3;
    }

    // Check OCR confidence
    final ocrConf = _confidenceToDouble(block.confidence);
    if (ocrConf < 0.7) {
      concerns.add(
        'Low OCR confidence: ${(ocrConf * 100).toStringAsFixed(0)}%',
      );
      confidence -= 0.1;
    }

    // Check for special characters that might indicate issues
    if (block.translatedText!.contains('[') &&
        block.translatedText!.contains(']')) {
      concerns.add('Contains bracketed text');
      confidence -= 0.1;
    }

    confidence = confidence.clamp(0.0, 1.0);

    return ConfidenceResult(
      blockId: block.id,
      confidence: confidence,
      concerns: concerns,
      needsReview: confidence < 0.6,
    );
  }

  /// Analyze all blocks in a document.
  List<ConfidenceResult> analyzeDocument(DocumentAnalysis analysis) {
    _logger.i('Analyzing confidence for document...');

    final results = <ConfidenceResult>[];

    for (final page in analysis.pages) {
      for (final block in page.blocks) {
        if (block.text.isEmpty) continue;
        results.add(analyzeBlock(block));
      }
    }

    return results;
  }

  /// Get blocks that need review.
  List<DocumentBlock> getBlocksNeedingReview(DocumentAnalysis analysis) {
    final results = analyzeDocument(analysis);
    final needReview = <String>[];

    for (final result in results) {
      if (result.needsReview) {
        needReview.add(result.blockId);
      }
    }

    final blocks = <DocumentBlock>[];
    for (final page in analysis.pages) {
      for (final block in page.blocks) {
        if (needReview.contains(block.id)) {
          blocks.add(block);
        }
      }
    }

    return blocks;
  }

  double _confidenceToDouble(dynamic confidence) {
    switch (confidence.toString()) {
      case 'ConfidenceLevel.high':
        return 1.0;
      case 'ConfidenceLevel.medium':
        return 0.7;
      case 'ConfidenceLevel.low':
        return 0.4;
      default:
        return 0.8;
    }
  }

  /// Generate confidence report.
  String generateReport(List<ConfidenceResult> results) {
    if (results.isEmpty) return 'No blocks analyzed';

    final avgConfidence =
        results.map((r) => r.confidence).reduce((a, b) => a + b) /
        results.length;
    final needsReview = results.where((r) => r.needsReview).length;

    final buffer = StringBuffer();
    buffer.writeln('=== AI Confidence Report ===');
    buffer.writeln(
      'Average confidence: ${(avgConfidence * 100).toStringAsFixed(1)}%',
    );
    buffer.writeln('Blocks needing review: $needsReview/${results.length}');

    if (needsReview > 0) {
      buffer.writeln('\nBlocks with low confidence:');
      for (final result in results.where((r) => r.needsReview)) {
        buffer.writeln(
          '  - ${result.blockId}: ${(result.confidence * 100).toStringAsFixed(0)}%',
        );
        for (final concern in result.concerns) {
          buffer.writeln('    $concern');
        }
      }
    }

    return buffer.toString();
  }
}
