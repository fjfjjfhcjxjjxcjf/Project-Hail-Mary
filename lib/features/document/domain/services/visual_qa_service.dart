import 'package:logger/logger.dart';
import '../entities/document_block.dart';
import '../entities/document_page.dart';
import '../entities/document_analysis.dart';

/// Visual QA - verify rebuilt pages before export.
enum VisualIssueType { textOverflow, overlappingText, hiddenText, wrongAlignment, unreadableFontSize, incorrectDirection, lowContrast }

/// A visual QA issue.
class VisualIssue {
  final VisualIssueType type;
  final String description;
  final int pageNumber;
  final String? blockId;
  final Severity severity;

  const VisualIssue({
    required this.type,
    required this.description,
    required this.pageNumber,
    this.blockId,
    this.severity = Severity.warning,
  });
}

enum Severity { info, warning, error }

/// Visual QA Report.
class VisualQaReport {
  final List<VisualIssue> issues;
  final int totalPages;
  final int errorCount;
  final int warningCount;

  const VisualQaReport({
    required this.issues,
    required this.totalPages,
    required this.errorCount,
    required this.warningCount,
  });

  bool get hasErrors => errorCount > 0;
  bool get isReady => !hasErrors;
}

/// Visual QA Service.
/// Verifies document pages for visual quality issues.
class VisualQaService {
  final Logger _logger = Logger(printer: PrettyPrinter(methodCount: 0));

  /// Run all visual QA checks on a document.
  VisualQaReport checkDocument(DocumentAnalysis analysis) {
    _logger.i('Running Visual QA checks...');

    final issues = <VisualIssue>[];

    for (final page in analysis.pages) {
      issues.addAll(_checkPage(page));
    }

    return VisualQaReport(
      issues: issues,
      totalPages: analysis.pages.length,
      errorCount: issues.where((i) => i.severity == Severity.error).length,
      warningCount: issues.where((i) => i.severity == Severity.warning).length,
    );
  }

  List<VisualIssue> _checkPage(DocumentPage page) {
    final issues = <VisualIssue>[];

    // Check text overflow
    for (final block in page.blocks) {
      if (block.boundingBox == null || block.translatedText == null) continue;

      final overflow = _checkTextOverflow(block);
      if (overflow != null) issues.add(overflow);

      final overlap = _checkOverlappingText(block, page.blocks);
      if (overlap != null) issues.add(overlap);

      final fontSize = _checkFontSize(block);
      if (fontSize != null) issues.add(fontSize);

      final direction = _checkWritingDirection(block);
      if (direction != null) issues.add(direction);
    }

    return issues;
  }

  /// Check if text overflows its bounding box.
  VisualIssue? _checkTextOverflow(DocumentBlock block) {
    if (block.boundingBox == null || block.translatedText == null) return null;

    final text = block.translatedText!;
    final box = block.boundingBox!;

    // Estimate text dimensions (approximate)
    final estimatedWidth = text.length * 8.0; // Approximate char width
    final estimatedHeight = (text.length / (box.width / 8.0)) * 14.0; // Approximate line height

    if (estimatedWidth > box.width * 1.5 || estimatedHeight > box.height * 1.5) {
      return VisualIssue(
        type: VisualIssueType.textOverflow,
        description: 'Text overflows bubble bounds',
        pageNumber: block.pageNumber,
        blockId: block.id,
        severity: Severity.warning,
      );
    }

    return null;
  }

  /// Check for overlapping text blocks.
  VisualIssue? _checkOverlappingText(DocumentBlock block, List<DocumentBlock> allBlocks) {
    if (block.boundingBox == null) return null;

    for (final other in allBlocks) {
      if (other.id == block.id || other.boundingBox == null) continue;

      final overlap = _calculateOverlap(block.boundingBox!, other.boundingBox!);
      if (overlap > 0.7) {
        return VisualIssue(
          type: VisualIssueType.overlappingText,
          description: 'Text blocks overlap significantly',
          pageNumber: block.pageNumber,
          blockId: block.id,
          severity: Severity.error,
        );
      }
    }

    return null;
  }

  /// Check if font size is too small to read.
  VisualIssue? _checkFontSize(DocumentBlock block) {
    final fontSizeStr = block.metadata['bubbleFontSize'];
    if (fontSizeStr != null) {
      final fontSize = double.tryParse(fontSizeStr) ?? 14;
      if (fontSize < 8) {
        return VisualIssue(
          type: VisualIssueType.unreadableFontSize,
          description: 'Font size too small: ${fontSize.toStringAsFixed(1)}px',
          pageNumber: block.pageNumber,
          blockId: block.id,
          severity: Severity.warning,
        );
      }
    }
    return null;
  }

  /// Check if writing direction is correct.
  VisualIssue? _checkWritingDirection(DocumentBlock block) {
    final direction = block.metadata['textDirection'];
    if (direction == null) return null;

    final text = block.translatedText ?? block.text;
    if (text.isEmpty) return null;

    // Check RTL text in LTR direction or vice versa
    final firstChar = text.runes.first;
    final isRtlChar = (firstChar >= 0x0600 && firstChar <= 0x06FF) ||
        (firstChar >= 0x0590 && firstChar <= 0x05FF);

    if (isRtlChar && direction == 'ltr') {
      return VisualIssue(
        type: VisualIssueType.incorrectDirection,
        description: 'RTL text with LTR direction',
        pageNumber: block.pageNumber,
        blockId: block.id,
        severity: Severity.error,
      );
    }

    return null;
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
