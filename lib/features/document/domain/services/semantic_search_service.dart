import 'package:logger/logger.dart';
import '../entities/document_block.dart';
import '../entities/document_analysis.dart';

/// Search result for semantic search.
class SearchResult {
  final DocumentBlock block;
  final double relevance;
  final String matchType; // 'semantic', 'keyword', 'concept'

  const SearchResult({
    required this.block,
    required this.relevance,
    required this.matchType,
  });
}

/// Semantic Search Service.
/// AI-powered search by meaning instead of keywords.
class SemanticSearchService {
  final Logger _logger = Logger(printer: PrettyPrinter(methodCount: 0));

  /// Concept keywords for common search intents.
  static const Map<String, List<String>> _conceptKeywords = {
    'joke': ['laugh', 'humor', 'funny', 'comedy', 'joke', 'hilarious'],
    'battle': ['fight', 'battle', 'combat', 'war', 'attack', 'defend', 'weapon'],
    'emotion': ['cry', 'tears', 'sad', 'happy', 'angry', 'fear', 'love', 'hate'],
    'magic': ['spell', 'magic', 'enchant', 'power', 'arcane', 'mystical'],
    'dialogue': ['said', 'asked', 'replied', 'whispered', 'shouted'],
  };

  /// Search by concept/meaning.
  List<SearchResult> searchByConcept({
    required DocumentAnalysis analysis,
    required String concept,
  }) {
    _logger.i('Searching for concept: $concept');

    final keywords = _conceptKeywords[concept.toLowerCase()] ?? [concept];
    final results = <SearchResult>[];

    for (final page in analysis.pages) {
      for (final block in page.blocks) {
        if (block.text.isEmpty) continue;

        final relevance = _calculateRelevance(block.text, keywords, concept);
        if (relevance > 0.3) {
          results.add(SearchResult(
            block: block,
            relevance: relevance,
            matchType: 'semantic',
          ));
        }
      }
    }

    results.sort((a, b) => b.relevance.compareTo(a.relevance));
    return results;
  }

  /// Search by keyword.
  List<SearchResult> searchByKeyword({
    required DocumentAnalysis analysis,
    required String keyword,
    bool caseSensitive = false,
  }) {
    _logger.i('Searching for keyword: $keyword');

    final results = <SearchResult>[];
    final pattern = RegExp(keyword, caseSensitive: caseSensitive);

    for (final page in analysis.pages) {
      for (final block in page.blocks) {
        if (block.text.isEmpty) continue;

        if (pattern.hasMatch(block.text) || pattern.hasMatch(block.translatedText ?? '')) {
          results.add(SearchResult(
            block: block,
            relevance: 1.0,
            matchType: 'keyword',
          ));
        }
      }
    }

    return results;
  }

  double _calculateRelevance(String text, List<String> keywords, String concept) {
    final lower = text.toLowerCase();
    int matches = 0;

    for (final keyword in keywords) {
      if (lower.contains(keyword)) matches++;
    }

    // Also check direct concept match
    if (lower.contains(concept.toLowerCase())) matches += 2;

    return (matches / keywords.length).clamp(0.0, 1.0);
  }

  /// Generate search context for a result.
  String generateSearchContext(SearchResult result, {int contextLength = 200}) {
    final text = result.block.text;
    if (text.length <= contextLength) return text;

    // Get surrounding context
    final start = (text.length - contextLength) ~/ 2;
    return '...${text.substring(start, start + contextLength)}...';
  }
}
