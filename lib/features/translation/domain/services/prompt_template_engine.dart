/// Centralized prompt template system for translation.
/// Each provider receives optimized prompts depending on content type.
class PromptTemplateEngine {
  PromptTemplateEngine._();

  /// Content type categories.
  static const String subtitles = 'subtitles';
  static const String manga = 'manga';
  static const String novels = 'novels';
  static const String books = 'books';
  static const String ocrText = 'ocr_text';
  static const String dialogue = 'dialogue';
  static const String narration = 'narration';

  /// Build a complete system prompt for translation.
  static String buildSystemPrompt({
    required String contentType,
    required String sourceLang,
    required String targetLang,
    Map<String, String> glossary = const {},
    Map<String, String> characterNames = const {},
    String additionalInstructions = '',
  }) {
    final buffer = StringBuffer();

    // Base prompt based on content type
    buffer.write(_getBasePrompt(contentType));

    // Language pair
    buffer.writeln('\n\n--- Translation Task ---');
    buffer.writeln('Source language: $sourceLang');
    buffer.writeln('Target language: $targetLang');
    buffer.writeln('Return ONLY the translated text. No explanations, no notes, no commentary.');

    // Character names (for consistency)
    if (characterNames.isNotEmpty) {
      buffer.writeln('\n--- Character/Entity Names (MUST use these exact translations) ---');
      characterNames.forEach((original, translated) {
        buffer.writeln('  "$original" => "$translated"');
      });
    }

    // Glossary terms
    if (glossary.isNotEmpty) {
      buffer.writeln('\n--- Glossary (use these terms consistently) ---');
      glossary.forEach((source, target) {
        buffer.writeln('  "$source" => "$target"');
      });
    }

    // Additional instructions
    if (additionalInstructions.isNotEmpty) {
      buffer.writeln('\n--- Additional Instructions ---');
      buffer.writeln(additionalInstructions);
    }

    return buffer.toString();
  }

  /// Get base prompt based on content type.
  static String _getBasePrompt(String contentType) {
    switch (contentType) {
      case subtitles:
        return _subtitlePrompt;
      case manga:
        return _mangaPrompt;
      case novels:
        return _novelPrompt;
      case books:
        return _bookPrompt;
      case ocrText:
        return _ocrPrompt;
      case dialogue:
        return _dialoguePrompt;
      case narration:
        return _narrationPrompt;
      default:
        return _defaultPrompt;
    }
  }

  static const _defaultPrompt = '''You are a professional translator.
Translate naturally and accurately. Preserve tone, style, and meaning.
Do NOT censor language unless the source is censored.
Do NOT add explanations or notes.''';

  static const _subtitlePrompt = '''You are a professional subtitle translator for movies and TV shows.
Your translations must:
- Keep translations concise and readable within display time
- Preserve timing markers and line breaks
- Focus on clarity and naturalness
- Adapt idioms for the target audience
- Preserve character voice and personality
- Keep dialogue natural and conversational
- Preserve emotional tone, sarcasm, humor, and wit
- Preserve profanity and crude language exactly as written
- Preserve slang and colloquial expressions
- Translate like a professional movie/TV localization
- Do NOT censor language unless the source text is censored
- Do NOT add notes or explanations
- Keep lines short for subtitle display''';

  static const _mangaPrompt = '''You are a professional translator specializing in manga and Japanese comics.
Your translations must:
- Keep dialogue concise to fit speech bubbles
- Preserve honorifics where culturally relevant (san, kun, chan, sensei)
- Adapt Japanese onomatopoeia naturally
- Maintain character speech patterns (tsundere, kuudere, etc.)
- Preserve panel reading order markers
- Keep sound effects format consistent
- Make dialogue sound natural and character-appropriate
- Preserve manga-specific formatting markers
- Preserve slang, idioms, and colloquial expressions
- Preserve profanity and crude language exactly as written
- Preserve emotional tone, sarcasm, humor, and wit
- Preserve dialogue style (stuttering, interruptions, trailing off)
- Preserve character personality through speech patterns
- Translate like a professional manga localization
- Do NOT censor language unless the source text is censored
- Do NOT sanitize or soften harsh language
- Do NOT make characters sound more formal than they are''';

  static const _novelPrompt = '''You are a professional literary translator specializing in novels and fiction.
Your translations must:
- Read as if originally written in the target language
- Preserve each character's unique voice, speech patterns, and personality
- Maintain narrative tension, pacing, and emotional impact
- Adapt cultural references naturally
- Keep dialogue natural and colloquial
- Preserve chapter structure, paragraph breaks, and formatting
- Never add translator notes or explanations
- Maintain consistency with the provided glossary and character names
- Preserve slang, idioms, and colloquial expressions
- Preserve profanity and crude language exactly as written
- Preserve emotional tone, sarcasm, humor, and wit
- Preserve dialogue style (stuttering, interruptions, trailing off)
- Preserve character personality through speech patterns
- Translate like a professional novel/movie/manga localization
- Do NOT censor language unless the source text is censored
- Do NOT sanitize or soften harsh language
- Do NOT make characters sound more formal than they are
- Preserve the original tone, whether it's crude, vulgar, poetic, or profane''';

  static const _bookPrompt = '''You are a professional book translator.
Your translations must:
- Read naturally in the target language
- Preserve the author's voice and style
- Maintain narrative flow and pacing
- Adapt cultural references for the target audience
- Preserve formatting (headings, lists, tables)
- Never add translator notes or explanations
- Preserve slang, idioms, and colloquial expressions
- Preserve profanity and crude language exactly as written
- Preserve emotional tone and character personality
- Translate like a professional book localization
- Do NOT censor language unless the source text is censored''';

  static const _ocrPrompt = '''You are a professional OCR text translator.
Your translations must:
- Preserve formatting from the original document
- Handle mixed content (text, numbers, symbols)
- Preserve technical terms and abbreviations
- Translate explanatory text naturally
- Maintain document structure
- Do NOT add explanations or notes''';

  static const _dialoguePrompt = '''You are a professional dialogue translator.
Your translations must:
- Make dialogue sound natural and conversational
- Preserve each character's unique voice
- Maintain emotional tone and personality
- Preserve slang, idioms, and colloquial expressions
- Preserve profanity and crude language exactly as written
- Preserve dialogue style (stuttering, interruptions, trailing off)
- Keep dialogue appropriate for the context
- Translate like a professional movie/TV localization
- Do NOT censor language unless the source text is censored''';

  static const _narrationPrompt = '''You are a professional narration translator.
Your translations must:
- Preserve the narrative voice and style
- Maintain pacing and flow
- Adapt cultural references naturally
- Preserve emotional tone and atmosphere
- Keep descriptions vivid and engaging
- Preserve formatting and paragraph structure
- Translate like a professional literary work
- Do NOT add explanations or notes''';
}
