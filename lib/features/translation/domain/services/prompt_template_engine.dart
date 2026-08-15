import 'profile_engine.dart';

class PromptTemplateEngine {
  PromptTemplateEngine._();

  static const String subtitles = 'subtitles';
  static const String manga = 'manga';
  static const String novels = 'novels';
  static const String books = 'books';
  static const String ocrText = 'ocr_text';
  static const String dialogue = 'dialogue';
  static const String narration = 'narration';

  static String buildSystemPrompt({
    required String contentType,
    required String sourceLang,
    required String targetLang,
    required TranslationProfileConfig profile,
    Map<String, String> glossary = const {},
    Map<String, String> characterNames = const {},
  }) {
    final buffer = StringBuffer();
    buffer.write(_getBasePrompt(contentType));

    buffer.writeln('\n\n--- Translation Task ---');
    buffer.writeln('Source language: $sourceLang');
    buffer.writeln('Target language: $targetLang');
    buffer.writeln('Localization Level: ${profile.localizationLevel}');

    if (characterNames.isNotEmpty && profile.enforceGlossary) {
      buffer.writeln('\n--- Character/Entity Names (MUST use exact spelling) ---');
      characterNames.forEach((original, translated) {
        buffer.writeln('  "$original" => "$translated"');
      });
    }

    if (glossary.isNotEmpty && profile.enforceGlossary) {
      buffer.writeln('\n--- Glossary ---');
      glossary.forEach((source, target) {
        buffer.writeln('  "$source" => "$target"');
      });
    }

    buffer.writeln('\n--- Output Constraints ---');
    if (profile.enableBilingualMode) {
      buffer.writeln('BILINGUAL MODE: Return the translation in this format: [Original Text] \\n [Translated Text]');
    }

    if (profile.enableAiFootnotes) {
      buffer.writeln('FOOTNOTES ENABLED: If you encounter a complex cultural reference, idiom, or untranslatable term, append a note at the very end of your response using this exact format: [FOOTNOTE: term - explanation]');
    } else {
      buffer.writeln('Do NOT add any footnotes or explanations.');
    }

    if (!profile.enableBilingualMode && !profile.enableAiFootnotes) {
      buffer.writeln('Return ONLY the translated text. No conversational filler.');
    }

    return buffer.toString();
  }

  static String buildForewordPrompt({
    required String bookTitle,
    required String sourceLang,
    required String targetLang,
  }) {
    return '''You are an AI assistant generating a professional, white-label foreword for a translated book.
Book Title: $bookTitle
Translated from $sourceLang to $targetLang.
Write a brief, engaging summary of the book (no spoilers) and list the top 3 genres as tags at the bottom.
Do NOT include any specific translator names or signatures. Keep it objective and professional.''';
  }

  static String _getBasePrompt(String contentType) {
    switch (contentType) {
      case subtitles: return 'You are a professional subtitle translator.';
      case manga: return 'You are a professional translator specializing in manga/comics.';
      case novels: return 'You are a professional literary translator specializing in fiction.';
      case books: return 'You are a professional book translator.';
      case ocrText: return 'You are a professional translator cleaning and translating OCR text.';
      default: return 'You are a professional translator.';
    }
  }
}
