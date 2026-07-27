import 'package:logger/logger.dart';
import '../entities/document_analysis.dart';

/// Quality score breakdown.
class QualityScore {
  final double consistency;
  final double terminology;
  final double ocrQuality;
  final double layoutPreservation;
  final double translationQuality;
  final double overall;

  const QualityScore({
    required this.consistency,
    required this.terminology,
    required this.ocrQuality,
    required this.layoutPreservation,
    required this.translationQuality,
    required this.overall,
  });
}

/// Automatic Quality Score Service.
/// Scores every translated document across multiple dimensions.
class AutoQualityScoreService {
  final Logger _logger = Logger(printer: PrettyPrinter(methodCount: 0));

  /// Calculate comprehensive quality score for a document.
  QualityScore calculateScore(DocumentAnalysis analysis) {
    _logger.i('Calculating quality score...');

    final consistencyScore = _scoreConsistency(analysis);
    final terminologyScore = _scoreTerminology(analysis);
    final ocrScore = _scoreOcrQuality(analysis);
    final layoutScore = _scoreLayoutPreservation(analysis);
    final translationScore = _scoreTranslationQuality(analysis);

    final overall = (consistencyScore * 0.25) +
        (terminologyScore * 0.20) +
        (ocrScore * 0.15) +
        (layoutScore * 0.15) +
        (translationScore * 0.25);

    return QualityScore(
      consistency: consistencyScore,
      terminology: terminologyScore,
      ocrQuality: ocrScore,
      layoutPreservation: layoutScore,
      translationQuality: translationScore,
      overall: overall,
    );
  }

  double _scoreConsistency(DocumentAnalysis analysis) {
    // Check if terms are consistently translated
    int total = 0;
    int consistent = 0;

    for (final page in analysis.pages) {
      for (final block in page.blocks) {
        if (block.text.isEmpty) continue;
        total++;
        if (block.isTranslated) consistent++;
      }
    }

    return total > 0 ? consistent / total : 0.0;
  }

  double _scoreTerminology(DocumentAnalysis analysis) {
    // Check terminology usage
    int total = 0;
    int withGlossary = 0;

    for (final page in analysis.pages) {
      for (final block in page.blocks) {
        if (block.text.isEmpty) continue;
        total++;
        if (block.glossaryTerms.isNotEmpty) withGlossary++;
      }
    }

    return total > 0 ? withGlossary / total : 1.0; // Default high if no terms
  }

  double _scoreOcrQuality(DocumentAnalysis analysis) {
    // Based on OCR confidence
    double totalConfidence = 0;
    int count = 0;

    for (final page in analysis.pages) {
      for (final block in page.blocks) {
        if (block.text.isEmpty) continue;
        totalConfidence += _confidenceToDouble(block.confidence);
        count++;
      }
    }

    return count > 0 ? totalConfidence / count : 0.0;
  }

  double _confidenceToDouble(dynamic confidence) {
    switch (confidence.toString()) {
      case 'ConfidenceLevel.high': return 1.0;
      case 'ConfidenceLevel.medium': return 0.7;
      case 'ConfidenceLevel.low': return 0.4;
      case 'ConfidenceLevel.none': return 0.1;
      default: return 0.8;
    }
  }

  double _scoreLayoutPreservation(DocumentAnalysis analysis) {
    // Check if layout is preserved (blocks have bounding boxes)
    int total = 0;
    int withLayout = 0;

    for (final page in analysis.pages) {
      for (final block in page.blocks) {
        if (block.text.isEmpty) continue;
        total++;
        if (block.boundingBox != null) withLayout++;
      }
    }

    return total > 0 ? withLayout / total : 0.0;
  }

  double _scoreTranslationQuality(DocumentAnalysis analysis) {
    // Check translation completeness and quality indicators
    int total = 0;
    int translated = 0;
    int withIssues = 0;

    for (final page in analysis.pages) {
      for (final block in page.blocks) {
        if (block.text.isEmpty) continue;
        total++;
        if (block.isTranslated) translated++;

        // Check for potential issues
        if (block.translatedText != null) {
          final ratio = block.translatedText!.length / block.text.length;
          if (ratio > 3.0 || ratio < 0.2) withIssues++;
        }
      }
    }

    if (total == 0) return 0.0;
    final completeness = translated / total;
    final issueRate = total > 0 ? withIssues / total : 0.0;

    return (completeness * 0.8 + (1 - issueRate) * 0.2).clamp(0.0, 1.0);
  }

  /// Generate human-readable quality report.
  String generateReport(QualityScore score) {
    final buffer = StringBuffer();
    buffer.writeln('=== Quality Score Report ===');
    buffer.writeln('Overall: ${(score.overall * 100).toStringAsFixed(1)}%');
    buffer.writeln('');
    buffer.writeln('Consistency:        ${(score.consistency * 100).toStringAsFixed(1)}%');
    buffer.writeln('Terminology:        ${(score.terminology * 100).toStringAsFixed(1)}%');
    buffer.writeln('OCR Quality:        ${(score.ocrQuality * 100).toStringAsFixed(1)}%');
    buffer.writeln('Layout Preservation: ${(score.layoutPreservation * 100).toStringAsFixed(1)}%');
    buffer.writeln('Translation Quality: ${(score.translationQuality * 100).toStringAsFixed(1)}%');
    buffer.writeln('');

    if (score.overall >= 0.8) {
      buffer.writeln('✅ Excellent quality - Ready for export');
    } else if (score.overall >= 0.6) {
      buffer.writeln('⚠️ Good quality - Review recommended');
    } else {
      buffer.writeln('❌ Poor quality - Significant issues found');
    }

    return buffer.toString();
  }
}
