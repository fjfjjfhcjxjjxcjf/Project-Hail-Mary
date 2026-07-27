import 'package:logger/logger.dart';
import '../entities/document_block.dart';
import '../entities/document_analysis.dart';

/// AI Review Pass result for a single block.
class ReviewResult {
  final String blockId;
  final double qualityScore;
  final List<String> issues;
  final List<String> suggestions;
  final String? correctedText;

  const ReviewResult({
    required this.blockId,
    required this.qualityScore,
    this.issues = const [],
    this.suggestions = const [],
    this.correctedText,
  });
}

/// AI Review Pass - runs a second AI pass after translation.
/// Checks for terminology, grammar, consistency, and mistranslations.
class AiReviewPass {
  final Logger _logger = Logger(printer: PrettyPrinter(methodCount: 0));

  /// Generate review prompt for a block.
  String generateReviewPrompt({
    required DocumentBlock block,
    required String glossaryContext,
    required String characterContext,
    required String styleContext,
    String? previousTranslation,
  }) {
    final buffer = StringBuffer();
    buffer.writeln('You are a professional translation reviewer. Analyze the following translation and identify issues.');

    if (glossaryContext.isNotEmpty) {
      buffer.writeln('\n$glossaryContext');
    }

    if (characterContext.isNotEmpty) {
      buffer.writeln('\n$characterContext');
    }

    if (styleContext.isNotEmpty) {
      buffer.writeln('\n$styleContext');
    }

    buffer.writeln('\n--- Original Text ---');
    buffer.writeln(block.text);

    buffer.writeln('\n--- Translation ---');
    buffer.writeln(block.translatedText ?? '(not translated)');

    buffer.writeln('\n--- Review Checklist ---');
    buffer.writeln('1. Terminology: Are all proper nouns translated consistently?');
    buffer.writeln('2. Names: Are character names consistent?');
    buffer.writeln('3. Grammar: Is the translation grammatically correct?');
    buffer.writeln('4. Consistency: Does it match the style/tone of the project?');
    buffer.writeln('5. Mistranslations: Are there any mistranslated words or phrases?');
    buffer.writeln('6. Awkward wording: Is the translation natural-sounding?');
    buffer.writeln('7. Missing text: Is any text omitted?');

    buffer.writeln('\n--- Output Format ---');
    buffer.writeln('SCORE: [0-100]');
    buffer.writeln('ISSUES: [list any issues found, or "none"]');
    buffer.writeln('SUGGESTIONS: [list suggested improvements, or "none"]');
    buffer.writeln('CORRECTED: [corrected translation if issues found, or "none"]');

    return buffer.toString();
  }

  /// Parse review response into a ReviewResult.
  ReviewResult parseReviewResponse(String blockId, String response) {
    double score = 80.0;
    final issues = <String>[];
    final suggestions = <String>[];
    String? correctedText;

    final lines = response.split('\n');
    for (final line in lines) {
      if (line.startsWith('SCORE:')) {
        score = double.tryParse(line.substring(6).trim()) ?? 80.0;
      } else if (line.startsWith('ISSUES:') && !line.contains('none')) {
        issues.add(line.substring(7).trim());
      } else if (line.startsWith('SUGGESTIONS:') && !line.contains('none')) {
        suggestions.add(line.substring(12).trim());
      } else if (line.startsWith('CORRECTED:') && !line.contains('none')) {
        correctedText = line.substring(10).trim();
      }
    }

    return ReviewResult(
      blockId: blockId,
      qualityScore: score,
      issues: issues,
      suggestions: suggestions,
      correctedText: correctedText,
    );
  }

  /// Generate summary report for all review results.
  Map<String, dynamic> generateSummary(List<ReviewResult> results) {
    if (results.isEmpty) {
      return {'averageScore': 0, 'totalBlocks': 0};
    }

    final avgScore = results.map((r) => r.qualityScore).reduce((a, b) => a + b) / results.length;
    final totalIssues = results.fold<int>(0, (sum, r) => sum + r.issues.length);
    final blocksWithSuggestions = results.where((r) => r.suggestions.isNotEmpty).length;

    return {
      'averageScore': avgScore,
      'totalBlocks': results.length,
      'totalIssues': totalIssues,
      'blocksWithSuggestions': blocksWithSuggestions,
      'quality': avgScore >= 80 ? 'good' : avgScore >= 60 ? 'fair' : 'poor',
    };
  }
}
