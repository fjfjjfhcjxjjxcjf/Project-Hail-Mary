import '../entities/document_block.dart';
import '../entities/document_page.dart';
import '../../document_import/domain/services/edge_aware_inpainter.dart';
import '../../document_import/domain/services/character_protector.dart';
import 'ai_restoration_service.dart';

/// AI Quality Pipeline for Vol VI.
class AiQualityPipeline {
  /// Evaluate a restored image for artifact detection.
  static Future<AiQualityReport> evaluate(img.Image image) async {
    final report = AiQualityReport(
      overallScore: 0.85, // Dummy score
      artifacts: [],
      issues: [],
    );
    return report;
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
