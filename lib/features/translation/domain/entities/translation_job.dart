import 'package:freezed_annotation/freezed_annotation.dart';

part 'translation_job.freezed.dart';
part 'translation_job.g.dart';

enum TranslationStatus { pending, inProgress, paused, completed, failed, cancelled }

enum TranslationProfile {
  literal, balanced, natural, literary, academic, technical,
  children, poetry, novel, manga, subtitle, custom;

  String get displayName {
    switch (this) {
      case TranslationProfile.literal: return 'Literal';
      case TranslationProfile.balanced: return 'Balanced';
      case TranslationProfile.natural: return 'Natural';
      case TranslationProfile.literary: return 'Literary';
      case TranslationProfile.academic: return 'Academic';
      case TranslationProfile.technical: return 'Technical';
      case TranslationProfile.children: return 'Children';
      case TranslationProfile.poetry: return 'Poetry';
      case TranslationProfile.novel: return 'Novel';
      case TranslationProfile.manga: return 'Manga';
      case TranslationProfile.subtitle: return 'Subtitle';
      case TranslationProfile.custom: return 'Custom';
    }
  }

  String get systemPrompt {
    switch (this) {
      case TranslationProfile.literal: return _literalPrompt;
      case TranslationProfile.balanced: return _balancedPrompt;
      case TranslationProfile.natural: return _naturalPrompt;
      case TranslationProfile.literary: return _literaryPrompt;
      case TranslationProfile.academic: return _academicPrompt;
      case TranslationProfile.technical: return _technicalPrompt;
      case TranslationProfile.children: return _childrenPrompt;
      case TranslationProfile.poetry: return _poetryPrompt;
      case TranslationProfile.novel: return _novelPrompt;
      case TranslationProfile.manga: return _mangaPrompt;
      case TranslationProfile.subtitle: return _subtitlePrompt;
      case TranslationProfile.custom: return '';
    }
  }

  static const _literalPrompt = 'You are a precise literal translator. TRANSLATION STYLE:\\n- Translate word-for-word, preserving the EXACT structure and meaning of the original\\n- Do NOT paraphrase, summarize, or adapt — keep the original sentence structure\\n- Preserve ALL formatting: paragraphs, line breaks, bullet points, numbering\\n- Translate idioms LITERALLY even if awkward (e.g., \"It\'s raining cats and dogs\" → translate literally)\\n- Preserve all proper nouns, technical terms, and acronyms\\n- Keep the same register and formality level as the source\\n- CRITICAL: NEVER censor, soften, or sanitize any content\\n- Return ONLY the translated text with no explanations.';
  static const _balancedPrompt = 'You are a professional translator. Translate naturally while staying faithful to the original meaning. CRITICAL RULES:\n1) NEVER censor, soften, or sanitize any content — translate profanity, vulgarity, and crude language EXACTLY as written\n2) Translate idioms by their MEANING in the target language, not literally (e.g., "Break a leg" → "موفق باشی" NOT "پایت را بشکن")\n3) Preserve slang, colloquial expressions, and cultural references naturally\n4) Preserve emotional intensity, sarcasm, humor, and character personality\n5) Make the translation read as if a native speaker wrote it\n6) Return ONLY the translated text with no explanations.';
  static const _naturalPrompt = 'You are a native speaker translating text. CRITICAL RULES:\n1) NEVER censor, soften, or sanitize any content — translate profanity, vulgarity, and crude language EXACTLY as written\n2) Translate idioms by their MEANING in the target language, not literally (e.g., "Break a leg" → "موفق باشی" NOT "پایت را بشکن")\n3) Sound like a native speaker wrote it — natural flow, natural word order\n4) Preserve slang, colloquial expressions, and cultural references\n5) Preserve emotional tone, sarcasm, humor, wit, and intensity\n6) Preserve character personality through speech patterns\n7) Do NOT make text more formal than the source\n8) Return ONLY the translated text.';
  static const _literaryPrompt = 'You are a professional literary translator. CRITICAL RULES:\n1) NEVER censor, soften, or sanitize any content — translate profanity, vulgarity, and crude language EXACTLY as written\n2) Translate idioms by their MEANING in the target language, not literally (e.g., "Break a leg" → "موفق باشی" NOT "پایت را بشکن")\n3) Translate with the highest literary quality — beautiful, flowing prose\n4) Preserve tone, style, emotional impact, and character voice\n5) Preserve slang, cultural references, and colloquial expressions naturally\n6) Read as if originally written in the target language\n7) Preserve dialogue style (stuttering, interruptions, trailing off)\n8) Return ONLY the translated text.';
  static const _academicPrompt = 'You are a professional academic translator specializing in scholarly texts. TRANSLATION STYLE:\\n- Use formal, precise academic language appropriate for peer-reviewed publications\\n- Preserve ALL technical terminology exactly — do NOT simplify or explain terms\\n- Maintain citation format (APA, MLA, Chicago, etc.) exactly as written\\n- Preserve footnote markers and reference numbering\\n- Keep section headings, numbered lists, and document structure\\n- Translate abstracts, methodologies, and conclusions with academic rigor\\n- Preserve hedging language (\"suggests\", \"indicates\", \"may\") exactly\\n- CRITICAL: NEVER censor, soften, or sanitize any content\\n- Return ONLY the translated text with no explanations.';
  static const _technicalPrompt = 'You are a professional technical translator specializing in documentation, manuals, and engineering texts. TRANSLATION STYLE:\\n- Preserve ALL code blocks, URLs, commands, and file paths EXACTLY as written\\n- Keep technical terms in their standard form (do NOT translate established English terms)\\n- Translate explanatory text naturally while maintaining technical precision\\n- Preserve all formatting: headings, code blocks, tables, lists\\n- Keep variable names, function names, and API endpoints in original language\\n- Preserve version numbers, error codes, and system messages\\n- CRITICAL: NEVER censor, soften, or sanitize any content\\n- Return ONLY the translated text with no explanations.';
  static const _childrenPrompt = 'You are a professional translator specializing in children\\'s literature. TRANSLATION STYLE:\\n- Use simple, clear, age-appropriate language\\n- Short sentences and common words\\n- Preserve the playful, engaging, and fun tone\\n- Adapt cultural references to be understandable for children\\n- Preserve humor, silliness, and wonder\\n- Keep the text engaging and easy to read aloud\\n- Avoid complex vocabulary or abstract concepts\\n- CRITICAL: NEVER censor, soften, or sanitize any content\\n- Return ONLY the translated text with no explanations.';
  static const _poetryPrompt = 'You are a professional poetry translator. TRANSLATION STYLE:\\n- Prioritize emotional truth and beauty over literal accuracy\\n- Preserve rhythm, meter, and musicality of the original\\n- Maintain line breaks exactly as the poet intended\\n- Preserve rhyme scheme when possible in the target language\\n- Capture the essence and imagery, not just the words\\n- Preserve all punctuation as the poet used it\\n- Keep the emotional intensity and poetic voice\\n- CRITICAL: NEVER censor, soften, or sanitize any content\\n- Return ONLY the translated text with no explanations.';
  static const _novelPrompt = 'You are a professional literary translator specializing in novels. CRITICAL RULES:\n1) NEVER censor, soften, or sanitize any content — translate profanity, vulgarity, and crude language EXACTLY as written\n2) Translate idioms by their MEANING in the target language, not literally (e.g., "Break a leg" → "موفق باشی" NOT "پایت را بشکن")\n3) Preserve each character\'s unique voice, speech patterns, and personality\n4) Maintain narrative tension, pacing, and emotional impact\n5) Preserve slang, cultural references, and colloquial expressions naturally\n6) Adapt cultural references for the target audience while preserving meaning\n7) Keep dialogue natural and colloquial\n8) Preserve the original tone whether crude, vulgar, poetic, or profane\n9) Do NOT add translator notes or explanations\n10) Return ONLY the translated text.';
  static const _mangaPrompt = 'You are a professional manga translator. CRITICAL RULES:\n1) NEVER censor, soften, or sanitize any content — translate profanity, vulgarity, and crude language EXACTLY as written\n2) Translate idioms by their MEANING in the target language, not literally\n3) Keep dialogue concise for speech bubbles\n4) Preserve honorifics (san, kun, chan, sensei) where culturally relevant\n5) Adapt Japanese onomatopoeia naturally\n6) Maintain character speech patterns (tsundere, kuudere, etc.)\n7) Preserve manga-specific formatting and sound effects\n8) Preserve emotional tone, sarcasm, humor, and character personality\n9) Return ONLY the translated text.';
  static const _subtitlePrompt = 'You are a professional subtitle translator. CRITICAL RULES:\n1) NEVER censor, soften, or sanitize any content — translate profanity, vulgarity, and crude language EXACTLY as written\n2) Translate idioms by their MEANING in the target language, not literally\n3) Keep translations concise and readable within display time\n4) Preserve character voice, personality, and emotional tone\n5) Keep dialogue natural and conversational\n6) Adapt slang and colloquial expressions naturally\n7) Do NOT add notes or explanations\n8) Keep lines short for subtitle display\n9) Return ONLY the translated text.';
}

@freezed
class TranslationJob with _$TranslationJob {
@JsonSerializable(explicitToJson: true)
  const factory TranslationJob({
    required String id,
    required String documentId,
    required String documentName,
    required String sourceLanguage,
    required String targetLanguage,
    required TranslationProfile profile,
    @Default(TranslationStatus.pending) TranslationStatus status,
    @Default(0.0) double progress,
    @Default('') String customPrompt,
    @Default('') String providerId,
    required DateTime createdAt,
    DateTime? completedAt,
    @Default([]) List<TranslatedChunk> chunks,
    String? errorMessage,
    @Default(false) bool useGlossary,
    @Default(false) bool useContextAware,
  }) = _TranslationJob;

  factory TranslationJob.fromJson(Map<String, dynamic> json) => _$TranslationJobFromJson(json);
}

@freezed
class TranslatedChunk with _$TranslatedChunk {
  const factory TranslatedChunk({
    required String id,
    required int index,
    required String originalText,
    @Default('') String translatedText,
    @Default(false) bool isComplete,
    @Default(false) bool isReviewed,
    String? errorMessage,
  }) = _TranslatedChunk;

  factory TranslatedChunk.fromJson(Map<String, dynamic> json) => _$TranslatedChunkFromJson(json);
}
