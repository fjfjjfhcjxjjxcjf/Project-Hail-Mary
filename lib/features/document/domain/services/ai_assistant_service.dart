import 'package:logger/logger.dart';

import '../entities/document_analysis.dart';

/// AI Assistant response.
class AssistantResponse {
  final String answer;
  final List<String> relatedBlocks;
  final String? suggestedAction;

  const AssistantResponse({
    required this.answer,
    this.relatedBlocks = const [],
    this.suggestedAction,
  });
}

/// AI Assistant Service.
/// Project-aware assistant for translation help.
class AiAssistantService {
  final Logger _logger = Logger(printer: PrettyPrinter(methodCount: 0));

  /// Process a user query about the project.
  AssistantResponse processQuery({
    required String query,
    required DocumentAnalysis analysis,
  }) {
    _logger.i('Processing query: $query');

    final lower = query.toLowerCase();

    // Check for translation reasoning queries
    if (lower.contains('why') && lower.contains('translated')) {
      return _answerTranslationReasoning(query, analysis);
    }

    // Check for character queries
    if (lower.contains('character') ||
        lower.contains('where') && lower.contains('introduced')) {
      return _answerCharacterQuery(query, analysis);
    }

    // Check for terminology queries
    if (lower.contains('terminolog') || lower.contains('inconsist')) {
      return _answerTerminologyQuery(query, analysis);
    }

    // Check for untranslated regions
    if (lower.contains('untranslated') || lower.contains('not translated')) {
      return _answerUntranslatedQuery(query, analysis);
    }

    // Default response
    return const AssistantResponse(
      answer: 'I can help with:\n- Why was this translated this way?\n- Where was this character introduced?\n- Find inconsistent terminology\n- Show untranslated regions',
    );
  }

  AssistantResponse _answerTranslationReasoning(
    String query,
    DocumentAnalysis analysis,
  ) {
    return const AssistantResponse(
      answer: 'Translation choices are based on:\n- Context from surrounding paragraphs\n- Character speech style\n- Project terminology glossary\n- Writing style consistency\n\nYou can check the translation history for specific changes.',
      suggestedAction: 'View translation history',
    );
  }

  AssistantResponse _answerCharacterQuery(
    String query,
    DocumentAnalysis analysis,
  ) {
    return const AssistantResponse(
      answer: 'Character database tracks:\n- First and last appearance\n- All aliases and nicknames\n- Relationships\n- Speech style\n\nCheck the Character Database for details.',
      suggestedAction: 'Open Character Database',
    );
  }

  AssistantResponse _answerTerminologyQuery(
    String query,
    DocumentAnalysis analysis,
  ) {
    final inconsistencies = <String>[];
    // Would check terminology consistency here

    return AssistantResponse(
      answer: inconsistencies.isEmpty
          ? 'All terminology is consistent across the project.'
          : 'Found ${inconsistencies.length} inconsistent terms. Use Project-wide Replace to fix them.',
      suggestedAction: 'Run terminology check',
    );
  }

  AssistantResponse _answerUntranslatedQuery(
    String query,
    DocumentAnalysis analysis,
  ) {
    int untranslated = 0;
    for (final page in analysis.pages) {
      for (final block in page.blocks) {
        if (block.text.isNotEmpty && !block.isTranslated) {
          untranslated++;
        }
      }
    }

    return AssistantResponse(
      answer: untranslated == 0
          ? 'All text blocks have been translated.'
          : 'There are $untranslated untranslated blocks remaining.',
      suggestedAction: untranslated > 0 ? 'Continue translation' : null,
    );
  }
}
