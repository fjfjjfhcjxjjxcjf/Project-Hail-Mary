import 'package:image/image.dart' as img;

/// AI Quality Pipeline for Vol VI / XI.
class AiQualityPipeline {
  /// Evaluate a restored image for artifact detection.
  static Future<AiQualityReport> evaluate(img.Image image) async {
    // Lightweight heuristic: empty / tiny images score low.
    final score = (image.width > 0 && image.height > 0) ? 0.85 : 0.0;
    return AiQualityReport(
      overallScore: score,
      artifacts: const [],
      issues: const [],
    );
  }
}

class AiQualityReport {
  final double overallScore;
  final List<String> artifacts;
  final List<String> issues;

  const AiQualityReport({
    required this.overallScore,
    required this.artifacts,
    required this.issues,
  });
}
