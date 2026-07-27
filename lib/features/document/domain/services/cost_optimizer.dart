import 'package:logger/logger.dart';
import '../../../translation/domain/entities/ai_provider.dart';

/// Cost estimation for a translation job.
class CostEstimate {
  final double totalCost;
  final double costPerChar;
  final int totalChars;
  final String providerName;
  final Map<String, double> breakdown;

  const CostEstimate({
    required this.totalCost,
    required this.costPerChar,
    required this.totalChars,
    required this.providerName,
    this.breakdown = const {},
  });
}

/// Cost Optimizer Service.
/// Reduces API cost by using cheaper models when quality is sufficient.
class CostOptimizer {
  final Logger _logger = Logger(printer: PrettyPrinter(methodCount: 0));

  /// Provider cost tiers (cost per 1K characters).
  static const Map<ProviderType, double> _costTiers = {
    ProviderType.googleFree: 0.0,
    ProviderType.openAI: 0.03,
    ProviderType.anthropic: 0.025,
    ProviderType.google: 0.02,
    ProviderType.deepSeek: 0.005,
  };

  /// Estimate cost for a translation job.
  CostEstimate estimateCost({
    required AiProvider provider,
    required int totalChars,
  }) {
    final costPer1k = _costTiers[provider.type] ?? 0.01;
    final totalCost = (totalChars / 1000) * costPer1k;

    return CostEstimate(
      totalCost: totalCost,
      costPerChar: costPer1k / 1000,
      totalChars: totalChars,
      providerName: provider.name,
      breakdown: {
        'base': totalCost,
      },
    );
  }

  /// Recommend cheapest provider for a job.
  AiProvider? recommendCheapest({
    required List<AiProvider> providers,
    required int totalChars,
    double? maxBudget,
  }) {
    if (providers.isEmpty) return null;

    AiProvider? cheapest;
    double lowestCost = double.infinity;

    for (final provider in providers) {
      final estimate = estimateCost(provider: provider, totalChars: totalChars);

      if (estimate.totalCost < lowestCost) {
        if (maxBudget == null || estimate.totalCost <= maxBudget) {
          lowestCost = estimate.totalCost;
          cheapest = provider;
        }
      }
    }

    return cheapest;
  }

  /// Split text into cheap vs expensive segments.
  Map<String, List<String>> categorizeSegments({
    required List<String> segments,
    required AiProvider expensiveProvider,
    required AiProvider cheapProvider,
    double difficultyThreshold = 0.7,
  }) {
    final cheapSegments = <String>[];
    final expensiveSegments = <String>[];

    for (final segment in segments) {
      final difficulty = _estimateDifficulty(segment);

      if (difficulty > difficultyThreshold) {
        expensiveSegments.add(segment);
      } else {
        cheapSegments.add(segment);
      }
    }

    return {
      'cheap': cheapSegments,
      'expensive': expensiveSegments,
    };
  }

  double _estimateDifficulty(String text) {
    // Simple heuristic: longer text with complex punctuation = harder
    double difficulty = 0.0;

    // Length factor
    if (text.length > 500) difficulty += 0.2;
    if (text.length > 1000) difficulty += 0.2;

    // Technical content indicators
    if (text.contains(RegExp(r'[{}\[\]<>]'))) difficulty += 0.2;
    if (text.contains(RegExp(r'\d+\.\d+'))) difficulty += 0.1;

    // Dialogue complexity
    if (text.split('"').length > 5) difficulty += 0.1;

    return difficulty.clamp(0.0, 1.0);
  }

  /// Generate cost comparison report.
  String generateComparisonReport({
    required List<AiProvider> providers,
    required int totalChars,
  }) {
    final buffer = StringBuffer();
    buffer.writeln('=== Cost Comparison Report ===');
    buffer.writeln('Total characters: $totalChars');
    buffer.writeln('');

    for (final provider in providers) {
      final estimate = estimateCost(provider: provider, totalChars: totalChars);
      buffer.writeln('${provider.name}: \$${estimate.totalCost.toStringAsFixed(4)}');
    }

    return buffer.toString();
  }
}
