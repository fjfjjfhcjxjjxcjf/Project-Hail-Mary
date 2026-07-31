import '../entities/document_element.dart';
import 'pipeline_stages.dart';
import 'page_analyzer.dart';
import 'text_region_detector.dart';
import 'language_detector.dart';
import 'reading_order_engine.dart' as ro;
import 'typography_engine.dart';
import 'layout_reconstructor.dart';
import 'ocr_classification_stages.dart';

/// Professional-grade pipeline architecture v2.
/// Matches industry standard: Input → Analysis → Translation → Reconstruction → Export
/// 
/// Pipeline Flow:
/// ```
/// Input
///    ↓
/// Document Loader (existing parsers)
///    ↓
/// Page Analyzer (DPI, orientation, direction)
///    ↓
/// Layout Analysis (block detection)
///    ↓
/// Object Detection (balloons, panels, images)
///    ↓
/// Text Region Detection (text location without OCR)
///    ↓
/// OCR (text extraction)
///    ↓
/// Language Detection (per-block language)
///    ↓
/// Translation (with TM leverage)
///    ↓
/// Typography Engine (font matching)
///    ↓
/// Layout Reconstruction (text fitting)
///    ↓
/// Renderer (output generation)
///    ↓
/// Output
/// ```
class PipelineV2 {
  final List<PipelineStage> _stages = [];
  
  /// Add a stage to the pipeline.
  void addStage(PipelineStage stage) {
    _stages.add(stage);
  }
  
  /// Get all registered stages.
  List<PipelineStage> get stages => List.unmodifiable(_stages);
  
  /// Process all pages through all stages.
  Future<DocumentLayout> process(DocumentLayout input) async {
    final context = PipelineContext(originalLayout: input);
    context.totalStages = _stages.length;
    
    final processedPages = <PageLayout>[];
    
    for (final page in input.pages) {
      var currentPage = page;
      
      for (int i = 0; i < _stages.length; i++) {
        context.currentStageIndex = i;
        try {
          currentPage = await _stages[i].process(currentPage, context);
        } catch (e) {
          context.addWarning('Stage ${_stages[i].name} failed: $e');
          // Continue with the page as-is from previous stage
        }
      }
      
      processedPages.add(currentPage);
    }
    
    return DocumentLayout(
      pages: processedPages,
      title: input.title,
      author: input.author,
      defaultDirection: input.defaultDirection,
      totalPages: processedPages.length,
      sourceFormat: input.sourceFormat,
    );
  }
}

/// Create professional pipeline with all stages.
/// This is the recommended pipeline for production use.
PipelineV2 createProfessionalPipeline({
  String direction = 'ltr',
  bool enableOCR = true,
  bool enableLanguageDetection = true,
  bool enableTypographyAnalysis = true,
}) {
  final pipeline = PipelineV2();
  
  // Phase 1: Analysis
  pipeline.addStage(PageAnalyzerStage());
  pipeline.addStage(LayoutAnalysisStage());
  pipeline.addStage(TextRegionDetectionStage());
  
  // Phase 2: Extraction
  if (enableOCR) {
    pipeline.addStage(OcrStage());
  }
  
  // Phase 3: Intelligence
  if (enableLanguageDetection) {
    pipeline.addStage(LanguageDetectionStage());
  }
  
  // Phase 4: Pre-translation
  pipeline.addStage(ro.ReadingOrderStage(direction: direction));
  
  // Phase 5: Typography (analysis only - reconstruction happens after translation)
  if (enableTypographyAnalysis) {
    pipeline.addStage(TypographyAnalysisStage());
  }
  
  return pipeline;
}

/// Create lightweight pipeline for quick preview.
/// Skips heavy analysis stages.
PipelineV2 createQuickPipeline({String direction = 'ltr'}) {
  final pipeline = PipelineV2();
  pipeline.addStage(PagePreprocessingStage());
  pipeline.addStage(LayoutPostprocessStage());
  pipeline.addStage(ro.ReadingOrderStage(direction: direction));
  return pipeline;
}
