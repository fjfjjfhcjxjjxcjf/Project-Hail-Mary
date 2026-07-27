import '../entities/document_block.dart';
import '../entities/document_page.dart';
import '../entities/document_analysis.dart';

/// Types of quality issues found.
enum QualityIssueType { missingText, overflowingText, overlappingText, untranslatedRegion, lowConfidence, emptyBlock }

/// A quality issue found in the document.
class QualityIssue {
  final QualityIssueType type;
  final String description;
  final int pageNumber;
  final String? blockId;
  final Severity severity;

  const QualityIssue({
    required this.type,
    required this.description,
    required this.pageNumber,
    this.blockId,
    this.severity = Severity.warning,
  });
}

enum Severity { info, warning, error }

/// Quality check result.
class QualityReport {
  final List<QualityIssue> issues;
  final int totalBlocks;
  final int translatedBlocks;
  final int errorCount;
  final int warningCount;

  const QualityReport({
    required this.issues,
    required this.totalBlocks,
    required this.translatedBlocks,
    required this.errorCount,
    required this.warningCount,
  });

  bool get hasErrors => errorCount > 0;
  bool get hasWarnings => warningCount > 0;
  bool get isReady => !hasErrors;
}

/// Service for verifying document quality before export.
class QualityService {
  /// Run all quality checks on a document analysis.
  QualityReport checkQuality(DocumentAnalysis analysis) {
    final issues = <QualityIssue>[];
    int totalBlocks = 0;
    int translatedBlocks = 0;

    for (final page in analysis.pages) {
      for (final block in page.blocks) {
        if (block.text.trim().isEmpty) continue;
        totalBlocks++;

        // Check: untranslated block
        if (!block.isTranslated && block.translatedText == null) {
          issues.add(QualityIssue(
            type: QualityIssueType.untranslatedRegion,
            description: 'Block "${block.text.substring(0, block.text.length.clamp(0, 50))}" has not been translated',
            pageNumber: page.pageNumber,
            blockId: block.id,
            severity: Severity.error,
          ));
          continue;
        }
        translatedBlocks++;

        // Check: empty translation
        if (block.translatedText != null && block.translatedText!.trim().isEmpty) {
          issues.add(QualityIssue(
            type: QualityIssueType.emptyBlock,
            description: 'Block has empty translation',
            pageNumber: page.pageNumber,
            blockId: block.id,
            severity: Severity.warning,
          ));
        }

        // Check: text overflow (translation much longer than original)
        if (block.translatedText != null && block.boundingBox != null) {
          final originalLength = block.text.length;
          final translatedLength = block.translatedText!.length;
          if (translatedLength > originalLength * 3 && originalLength > 10) {
            issues.add(QualityIssue(
              type: QualityIssueType.overflowingText,
              description: 'Translation is ${translatedLength ~/ originalLength}x longer than original',
              pageNumber: page.pageNumber,
              blockId: block.id,
              severity: Severity.warning,
            ));
          }
        }

        // Check: low OCR confidence
        if (block.confidence == ConfidenceLevel.low || block.confidence == ConfidenceLevel.none) {
          issues.add(QualityIssue(
            type: QualityIssueType.lowConfidence,
            description: 'Low OCR confidence: ${block.text.substring(0, block.text.length.clamp(0, 30))}',
            pageNumber: page.pageNumber,
            blockId: block.id,
            severity: Severity.info,
          ));
        }
      }
    }

    // Check: overlapping blocks
    for (final page in analysis.pages) {
      final blocksWithBounds = page.blocks.where((b) => b.boundingBox != null).toList();
      for (int i = 0; i < blocksWithBounds.length; i++) {
        for (int j = i + 1; j < blocksWithBounds.length; j++) {
          final overlap = _calculateOverlap(
            blocksWithBounds[i].boundingBox!,
            blocksWithBounds[j].boundingBox!,
          );
          if (overlap > 0.5) {
            issues.add(QualityIssue(
              type: QualityIssueType.overlappingText,
              description: 'Blocks overlap significantly (${(overlap * 100).toInt()}%)',
              pageNumber: page.pageNumber,
              severity: Severity.warning,
            ));
          }
        }
      }
    }

    return QualityReport(
      issues: issues,
      totalBlocks: totalBlocks,
      translatedBlocks: translatedBlocks,
      errorCount: issues.where((i) => i.severity == Severity.error).length,
      warningCount: issues.where((i) => i.severity == Severity.warning).length,
    );
  }

  double _calculateOverlap(BoundingBox a, BoundingBox b) {
    final x1 = a.x > b.x ? a.x : b.x;
    final y1 = a.y > b.y ? a.y : b.y;
    final x2 = (a.x + a.width) < (b.x + b.width) ? (a.x + a.width) : (b.x + b.width);
    final y2 = (a.y + a.height) < (b.y + b.height) ? (a.y + a.height) : (b.y + b.height);
    if (x2 <= x1 || y2 <= y1) return 0;
    final intersection = (x2 - x1) * (y2 - y1);
    final areaA = a.width * a.height;
    final areaB = b.width * b.height;
    final union = areaA + areaB - intersection;
    return union > 0 ? intersection / union : 0;
  }
}
