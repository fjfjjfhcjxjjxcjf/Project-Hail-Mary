import 'package:logger/logger.dart';

import '../../../translation/domain/entities/ai_provider.dart';

/// Provider routing configuration.
class ProviderRoute {
  final String stageName;
  final AiProvider provider;
  final int priority;

  const ProviderRoute({
    required this.stageName,
    required this.provider,
    this.priority = 0,
  });
}

/// Routing rule for automatic provider selection.
class RoutingRule {
  final String stageName;
  final List<String> preferredProviders;
  final bool autoSelect;
  final double? maxCostPer1kChars;
  final int? maxLatencyMs;

  const RoutingRule({
    required this.stageName,
    this.preferredProviders = const [],
    this.autoSelect = true,
    this.maxCostPer1kChars,
    this.maxLatencyMs,
  });
}

/// Smart Provider Router.
/// Automatically selects providers for each translation stage.
class SmartProviderRouter {
  final Logger _logger = Logger(printer: PrettyPrinter(methodCount: 0));
  final Map<String, RoutingRule> _rules = {};
  final List<ProviderRoute> _routes = [];

  /// Register a routing rule for a stage.
  void registerRule(RoutingRule rule) {
    _rules[rule.stageName] = rule;
    _logger.d('Registered routing rule for: ${rule.stageName}');
  }

  /// Auto-route providers for a complete workflow.
  List<ProviderRoute> autoRoute({
    required List<AiProvider> availableProviders,
    required List<String> stages,
  }) {
    _logger.i('Auto-routing ${stages.length} stages...');

    final routes = <ProviderRoute>[];

    for (int i = 0; i < stages.length; i++) {
      final stage = stages[i];
      final rule = _rules[stage];

      AiProvider? selected;

      if (rule != null && rule.preferredProviders.isNotEmpty) {
        // Use configured preference
        for (final pref in rule.preferredProviders) {
          selected = availableProviders
              .where((p) => p.name.toLowerCase().contains(pref.toLowerCase()))
              .firstOrNull;
          if (selected != null) break;
        }
      }

      // Fallback to auto-selection
      selected ??= _autoSelectProvider(availableProviders, stage);

      if (selected != null) {
        routes.add(
          ProviderRoute(stageName: stage, provider: selected, priority: i),
        );
      }
    }

    _routes.clear();
    _routes.addAll(routes);

    _logger.i('Routed ${routes.length} stages');
    return routes;
  }

  AiProvider? _autoSelectProvider(List<AiProvider> providers, String stage) {
    if (providers.isEmpty) return null;

    // Simple heuristic routing
    switch (stage.toLowerCase()) {
      case 'ocr':
        // Prefer local/free OCR
        return providers
                .where((p) => p.type == ProviderType.googleFree)
                .firstOrNull ??
            providers.firstOrNull;
      case 'translation':
        // Prefer best quality provider
        return providers
                .where((p) => p.type != ProviderType.googleFree)
                .firstOrNull ??
            providers.firstOrNull;
      case 'review':
        // Prefer highest quality provider
        return providers.firstOrNull;
      default:
        return providers.firstOrNull;
    }
  }

  /// Get route for a specific stage.
  ProviderRoute? getRoute(String stageName) {
    return _routes.where((r) => r.stageName == stageName).firstOrNull;
  }

  /// Get all routes.
  List<ProviderRoute> get routes => List.unmodifiable(_routes);

  /// Clear all routes.
  void clearRoutes() => _routes.clear();
}
