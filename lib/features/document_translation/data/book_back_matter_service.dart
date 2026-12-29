import 'dart:convert';
import '../../../core/services/smart_ai_router.dart';

class BookSupplementaryMatter {
  final String? translatorNote;
  final String? literaryAnalysis;
  final String? glossary;

  const BookSupplementaryMatter({
    this.translatorNote,
    this.literaryAnalysis,
    this.glossary,
  });

  bool get isEmpty =>
      (translatorNote == null || translatorNote!.trim().isEmpty) &&
      (literaryAnalysis == null || literaryAnalysis!.trim().isEmpty) &&
      (glossary == null || glossary!.trim().isEmpty);
}

/// Generates optional Front/Back Matter (translator note, literary analysis,
/// glossary) strictly in the target language via [// Write as clean, cohesive prose paragraphs for a single Translator's Introduction (combining translator's notes, book context, and literary analysis). Do NOT include [[FOOTNOTE]] tags, JSON braces, or a separate glossary.
    // Write a rich, thorough, and unconstrained Translator's Introduction tailored strictly to the user prompt and the book's depth. Do not artificially shorten it; let it span as many paragraphs and pages as needed.
    SmartAiRouter.runAnalysis].
class BookBackMatterService {
  const BookBackMatterService();

  Future<BookSupplementaryMatter> generate({
    required SmartAiRouter router,
    required String title,
    required String author,
    required String sampleText,
    required String targetLanguageName,
    required bool includeTranslatorNote,
    required bool includeLiteraryAnalysis,
    required bool includeGlossary,
    String customPrompt = '',
  }) async {
    if (!includeTranslatorNote && !includeLiteraryAnalysis && !includeGlossary) {
      return const BookSupplementaryMatter();
    }

    final requestedKeys = <String>[
      if (includeTranslatorNote)
        '"translator_note": "A thoughtful translator note introducing the work, tone, and translation choices."',
      if (includeLiteraryAnalysis)
        '"literary_analysis": "A rich, engaging literary analysis covering historical context, major symbols/themes, and lasting significance."',
      if (includeGlossary)
        '"glossary": "A concise glossary explaining key literary allusions, terms, and symbols referenced in the text."',
    ].join(',\n  ');

    final excerpt =
        sampleText.length > 3500 ? sampleText.substring(0, 3500) : sampleText;

    final prompt = '''
You are a literary editor and scholar. Write the requested supplementary book sections strictly in $targetLanguageName.
Book/Work title: $title
Author: $author

User/Translator Custom Instructions (MUST be respected for tone, terminology, and focus):
${customPrompt.trim().isEmpty ? '(None)' : customPrompt.trim()}

CRITICAL QUALITY RULES (apply in ANY target language):
- Ground every single remark strictly in the provided book excerpt and its actual translation choices.
- Do NOT repeat facts, plots, or explanations that are already explicitly stated inside the translated text itself.
- Avoid generic, filler, or "AI-sounding" literary clichés. Write like a sharp, attentive human editor.
- Keep terminology and proper nouns consistent with the translation and custom instructions above.

Text excerpt:
"""
$excerpt
"""

Return ONLY a valid JSON object (no markdown fences, no extra commentary) with these keys:
{
  $requestedKeys
}
''';

    final raw = await router.runAnalysis(prompt);
    final cleaned = raw
        .trim()
        .replaceAll(RegExp(r'^```(?:json)?\s*'), '')
        .replaceAll(RegExp(r'\s*```$'), '')
        .trim();

    final map = jsonDecode(cleaned) as Map<String, dynamic>;
    return BookSupplementaryMatter(
      translatorNote: includeTranslatorNote
          ? map['translator_note']?.toString().trim()
          : null,
      literaryAnalysis: includeLiteraryAnalysis
          ? map['literary_analysis']?.toString().trim()
          : null,
      glossary: null,
    );
  }
}
