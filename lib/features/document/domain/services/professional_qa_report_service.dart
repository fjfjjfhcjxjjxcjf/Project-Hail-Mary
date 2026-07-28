import 'package:logger/logger.dart';
import '../entities/document_analysis.dart';

/// QA Report item.
class QaReportItem {
  final String category;
  final String severity; // 'error', 'warning', 'info'
  final String message;
  final int? pageNumber;
  final String? blockId;

  const QaReportItem({
    required this.category,
    required this.severity,
    required this.message,
    this.pageNumber,
    this.blockId,
  });
}

/// Professional QA Report.
class ProfessionalQaReport {
  final DateTime generatedAt;
  final List<QaReportItem> items;
  final Map<String, dynamic> statistics;
  final double overallScore;

  const ProfessionalQaReport({
    required this.generatedAt,
    required this.items,
    required this.statistics,
    required this.overallScore,
  });

  int get errorCount => items.where((i) => i.severity == 'error').length;
  int get warningCount => items.where((i) => i.severity == 'warning').length;
  bool get hasIssues => errorCount > 0 || warningCount > 0;
}

/// Professional QA Report Service.
/// Generates comprehensive quality reports.
class ProfessionalQaReportService {
  final Logger _logger = Logger(printer: PrettyPrinter(methodCount: 0));

  /// Generate a complete QA report.
  ProfessionalQaReport generateReport(DocumentAnalysis analysis) {
    _logger.i('Generating QA report...');

    final items = <QaReportItem>[];

    // Check terminology consistency
    items.addAll(_checkTerminology(analysis));

    // Check OCR quality
    items.addAll(_checkOcrQuality(analysis));

    // Check missing text
    items.addAll(_checkMissingText(analysis));

    // Check layout issues
    items.addAll(_checkLayout(analysis));

    // Calculate score
    final score = _calculateScore(items);

    // Gather statistics
    final stats = _gatherStatistics(analysis);

    return ProfessionalQaReport(
      generatedAt: DateTime.now(),
      items: items,
      statistics: stats,
      overallScore: score,
    );
  }

  List<QaReportItem> _checkTerminology(DocumentAnalysis analysis) {
    final items = <QaReportItem>[];
    // Would check terminology consistency here
    return items;
  }

  List<QaReportItem> _checkOcrQuality(DocumentAnalysis analysis) {
    final items = <QaReportItem>[];

    for (final page in analysis.pages) {
      for (final block in page.blocks) {
        if (block.confidence != null) {
          final conf = _confidenceToDouble(block.confidence);
          if (conf < 0.6) {
            items.add(QaReportItem(
              category: 'OCR Quality',
              severity: 'warning',
              message: 'Low OCR confidence: ${(conf * 100).toStringAsFixed(0)}%',
              pageNumber: page.pageNumber,
              blockId: block.id,
            ));
          }
        }
      }
    }

    return items;
  }

  List<QaReportItem> _checkMissingText(DocumentAnalysis analysis) {
    final items = <QaReportItem>[];

    for (final page in analysis.pages) {
      for (final block in page.blocks) {
        if (block.text.isNotEmpty && !block.isTranslated) {
          items.add(QaReportItem(
            category: 'Missing Translation',
            severity: 'warning',
            message: 'Block not translated',
            pageNumber: page.pageNumber,
            blockId: block.id,
          ));
        }
      }
    }

    return items;
  }

  List<QaReportItem> _checkLayout(DocumentAnalysis analysis) {
    final items = <QaReportItem>[];
    // Would check layout preservation here
    return items;
  }

  double _calculateScore(List<QaReportItem> items) {
    if (items.isEmpty) return 100.0;

    int deductions = 0;
    for (final item in items) {
      switch (item.severity) {
        case 'error':
          deductions += 10;
          break;
        case 'warning':
          deductions += 3;
          break;
        default:
          deductions += 1;
      }
    }

    return (100 - deductions).clamp(0.0, 100.0).toDouble();
  }

  Map<String, dynamic> _gatherStatistics(DocumentAnalysis analysis) {
    int totalBlocks = 0;
    int translatedBlocks = 0;

    for (final page in analysis.pages) {
      for (final block in page.blocks) {
        totalBlocks++;
        if (block.isTranslated) translatedBlocks++;
      }
    }

    return {
      'totalBlocks': totalBlocks,
      'translatedBlocks': translatedBlocks,
      'completionRate': totalBlocks > 0 ? translatedBlocks / totalBlocks : 0.0,
    };
  }

  double _confidenceToDouble(dynamic confidence) {
    switch (confidence.toString()) {
      case 'ConfidenceLevel.high': return 1.0;
      case 'ConfidenceLevel.medium': return 0.7;
      case 'ConfidenceLevel.low': return 0.4;
      default: return 0.8;
    }
  }

  /// Generate formatted report.
  String formatReport(ProfessionalQaReport report) {
    final buffer = StringBuffer();
    buffer.writeln('=== Professional QA Report ===');
    buffer.writeln('Generated: ${report.generatedAt}');
    buffer.writeln('Score: ${report.overallScore.toStringAsFixed(1)}/100');
    buffer.writeln('');
    buffer.writeln('Errors: ${report.errorCount}');
    buffer.writeln('Warnings: ${report.warningCount}');

    if (report.hasIssues) {
      buffer.writeln('\n--- Issues ---');
      for (final item in report.items) {
        final prefix = item.severity == 'error' ? '❌' : '⚠️';
        buffer.writeln('$prefix [${item.category}] ${item.message}');
      }
    } else {
      buffer.writeln('\n✅ No issues found');
    }

    return buffer.toString();
  }
}
