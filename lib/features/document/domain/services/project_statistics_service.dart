import 'package:logger/logger.dart';
import '../entities/document_analysis.dart';

/// Project statistics data.
class ProjectStats {
  final int totalPages;
  final int totalWords;
  final int totalCharacters;
  final int totalBlocks;
  final int translatedBlocks;
  final double translationProgress;
  final int translationTimeMs;
  final double averageOcrConfidence;
  final int terminologyCount;
  final Map<String, int> providerUsage;
  final Map<String, dynamic> additionalStats;

  const ProjectStats({
    required this.totalPages,
    required this.totalWords,
    required this.totalCharacters,
    required this.totalBlocks,
    required this.translatedBlocks,
    required this.translationProgress,
    this.translationTimeMs = 0,
    this.averageOcrConfidence = 0.0,
    this.terminologyCount = 0,
    this.providerUsage = const {},
    this.additionalStats = const {},
  });
}

/// Project Statistics Service.
/// Generates analytics for translation projects.
class ProjectStatisticsService {
  final Logger _logger = Logger(printer: PrettyPrinter(methodCount: 0));

  /// Calculate statistics for a document analysis.
  ProjectStats calculateStats(DocumentAnalysis analysis) {
    _logger.i('Calculating project statistics...');

    int totalPages = analysis.pages.length;
    int totalWords = 0;
    int totalCharacters = 0;
    int totalBlocks = 0;
    int translatedBlocks = 0;
    double totalConfidence = 0;
    int confidenceCount = 0;

    for (final page in analysis.pages) {
      for (final block in page.blocks) {
        totalBlocks++;

        if (block.text.isNotEmpty) {
          totalWords += block.text.split(RegExp(r'\s+')).length;
          totalCharacters += block.text.length;
        }

        if (block.isTranslated) translatedBlocks++;

        if (block.confidence != null) {
          totalConfidence += _confidenceToDouble(block.confidence);
          confidenceCount++;
        }
      }
    }

    final progress = totalBlocks > 0 ? translatedBlocks / totalBlocks : 0.0;
    final avgConfidence = confidenceCount > 0 ? totalConfidence / confidenceCount : 0.0;

    return ProjectStats(
      totalPages: totalPages,
      totalWords: totalWords,
      totalCharacters: totalCharacters,
      totalBlocks: totalBlocks,
      translatedBlocks: translatedBlocks,
      translationProgress: progress,
      averageOcrConfidence: avgConfidence,
    );
  }

  double _confidenceToDouble(dynamic confidence) {
    switch (confidence.toString()) {
      case 'ConfidenceLevel.high': return 1.0;
      case 'ConfidenceLevel.medium': return 0.7;
      case 'ConfidenceLevel.low': return 0.4;
      default: return 0.8;
    }
  }

  /// Generate formatted statistics report.
  String generateReport(ProjectStats stats) {
    final buffer = StringBuffer();
    buffer.writeln('=== Project Statistics ===');
    buffer.writeln('Pages: ${stats.totalPages}');
    buffer.writeln('Words: ${stats.totalWords}');
    buffer.writeln('Characters: ${stats.totalCharacters}');
    buffer.writeln('Blocks: ${stats.totalBlocks}');
    buffer.writeln('Translated: ${stats.translatedBlocks}/${stats.totalBlocks}');
    buffer.writeln('Progress: ${(stats.translationProgress * 100).toStringAsFixed(1)}%');
    buffer.writeln('OCR Confidence: ${(stats.averageOcrConfidence * 100).toStringAsFixed(1)}%');
    buffer.writeln('Terminology: ${stats.terminologyCount} terms');
    return buffer.toString();
  }
}
