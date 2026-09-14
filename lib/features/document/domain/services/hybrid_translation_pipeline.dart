import 'package:logger/logger.dart';

import '../../../translation/domain/entities/ai_provider.dart';
import 'smart_provider_router.dart';

/// A single stage in the hybrid pipeline.
class PipelineStage {
  final String name;
  final String
  type; // 'ocr', 'translation', 'editing', 'review', 'reconstruction'
  final AiProvider? provider;
  final Map<String, dynamic> config;

  const PipelineStage({
    required this.name,
    required this.type,
    this.provider,
    this.config = const {},
  });
}

/// Result of a pipeline stage.
class StageResult {
  final String stageName;
  final bool success;
  final String? error;
  final Map<String, dynamic> output;
  final int durationMs;

  const StageResult({
    required this.stageName,
    required this.success,
    this.error,
    this.output = const {},
    this.durationMs = 0,
  });
}

/// Hybrid Translation Pipeline.
/// Supports multiple providers in one workflow.
@Deprecated('Use LayoutTranslationPipeline in features/document_import instead')
class HybridTranslationPipeline {
  final Logger _logger = Logger(printer: PrettyPrinter(methodCount: 0));
  final SmartProviderRouter _router;
  final List<PipelineStage> _stages = [];
  final List<StageResult> _results = [];

  HybridTranslationPipeline({SmartProviderRouter? router})
    : _router = router ?? SmartProviderRouter();

  /// Add a stage to the pipeline.
  void addStage(PipelineStage stage) {
    _stages.add(stage);
    _logger.d('Added stage: ${stage.name} (${stage.type})');
  }

  /// Set up default pipeline (OCR → Translation → Review → Reconstruction).
  void setupDefaultPipeline({
    required AiProvider? ocrProvider,
    required AiProvider translationProvider,
    required AiProvider? reviewProvider,
  }) {
    _stages.clear();
    _stages.add(PipelineStage(name: 'OCR', type: 'ocr', provider: ocrProvider));
    _stages.add(
      PipelineStage(
        name: 'Translation',
        type: 'translation',
        provider: translationProvider,
      ),
    );
    _stages.add(
      PipelineStage(name: 'Review', type: 'review', provider: reviewProvider),
    );
    _stages.add(PipelineStage(name: 'Reconstruction', type: 'reconstruction'));
  }

  /// Auto-route providers for all stages.
  void autoRouteProviders(List<AiProvider> availableProviders) {
    final stages = _stages.map((s) => s.type).toList();
    _router.autoRoute(availableProviders: availableProviders, stages: stages);

    for (int i = 0; i < _stages.length; i++) {
      final route = _router.getRoute(_stages[i].type);
      if (route != null) {
        _stages[i] = PipelineStage(
          name: _stages[i].name,
          type: _stages[i].type,
          provider: route.provider,
          config: _stages[i].config,
        );
      }
    }
  }

  /// Execute the pipeline.
  Future<List<StageResult>> execute({
    required Map<String, dynamic> input,
    void Function(double progress, String stage)? onProgress,
  }) async {
    _logger.i('Executing pipeline with ${_stages.length} stages...');
    _results.clear();

    Map<String, dynamic> currentInput = input;

    for (int i = 0; i < _stages.length; i++) {
      final stage = _stages[i];
      final progress = i / _stages.length;
      onProgress?.call(progress, 'Running ${stage.name}...');

      _logger.i('Stage ${i + 1}/${_stages.length}: ${stage.name}');

      final stopwatch = Stopwatch()..start();

      try {
        final output = await _executeStage(stage, currentInput);
        stopwatch.stop();

        _results.add(
          StageResult(
            stageName: stage.name,
            success: true,
            output: output,
            durationMs: stopwatch.elapsedMilliseconds,
          ),
        );

        currentInput = output;
      } catch (e) {
        stopwatch.stop();
        _logger.e('Stage ${stage.name} failed: $e');

        _results.add(
          StageResult(
            stageName: stage.name,
            success: false,
            error: e.toString(),
            durationMs: stopwatch.elapsedMilliseconds,
          ),
        );

        // Continue to next stage on error
      }
    }

    onProgress?.call(1.0, 'Pipeline complete');
    _logger.i('Pipeline complete: ${_results.length} stages executed');

    return _results;
  }

  Future<Map<String, dynamic>> _executeStage(
    PipelineStage stage,
    Map<String, dynamic> input,
  ) async {
    // Placeholder - real implementation would call actual services
    return {
      'stage': stage.name,
      'provider': stage.provider?.name ?? 'none',
      'input': input,
      'output': 'processed',
    };
  }

  /// Get pipeline stages.
  List<PipelineStage> get stages => List.unmodifiable(_stages);

  /// Get execution results.
  List<StageResult> get results => List.unmodifiable(_results);

  /// Get total execution time.
  int get totalDurationMs =>
      _results.fold<int>(0, (sum, r) => sum + r.durationMs);
}
