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

  static const _literalPrompt = 'Translate with maximum accuracy, preserving the original meaning word-for-word. Maintain all formatting exactly as the source. Translate idioms literally (e.g., "Break a leg" → "پایت را بشکن"). Preserve ALL language including profanity, crude language, and slang exactly as written. Do NOT censor, soften, or sanitize any content.';
  static const _balancedPrompt = 'You are a professional translator. Translate naturally while staying faithful to the original meaning. CRITICAL RULES:\n1) NEVER censor, soften, or sanitize any content — translate profanity, vulgarity, and crude language EXACTLY as written\n2) Translate idioms by their MEANING in the target language, not literally (e.g., "Break a leg" → "موفق باشی" NOT "پایت را بشکن")\n3) Preserve slang, colloquial expressions, and cultural references naturally\n4) Preserve emotional intensity, sarcasm, humor, and character personality\n5) Make the translation read as if a native speaker wrote it\n6) Return ONLY the translated text with no explanations.';
  static const _naturalPrompt = 'You are a native speaker translating text. CRITICAL RULES:\n1) NEVER censor, soften, or sanitize any content — translate profanity, vulgarity, and crude language EXACTLY as written\n2) Translate idioms by their MEANING in the target language, not literally (e.g., "Break a leg" → "موفق باشی" NOT "پایت را بشکن")\n3) Sound like a native speaker wrote it — natural flow, natural word order\n4) Preserve slang, colloquial expressions, and cultural references\n5) Preserve emotional tone, sarcasm, humor, wit, and intensity\n6) Preserve character personality through speech patterns\n7) Do NOT make text more formal than the source\n8) Return ONLY the translated text.';
  static const _literaryPrompt = 'You are a professional literary translator. CRITICAL RULES:\n1) NEVER censor, soften, or sanitize any content — translate profanity, vulgarity, and crude language EXACTLY as written\n2) Translate idioms by their MEANING in the target language, not literally (e.g., "Break a leg" → "موفق باشی" NOT "پایت را بشکن")\n3) Translate with the highest literary quality — beautiful, flowing prose\n4) Preserve tone, style, emotional impact, and character voice\n5) Preserve slang, cultural references, and colloquial expressions naturally\n6) Read as if originally written in the target language\n7) Preserve dialogue style (stuttering, interruptions, trailing off)\n8) Return ONLY the translated text.';
  static const _academicPrompt = 'Translate this academic/technical text with precision. Maintain technical terminology. Use formal academic register. Preserve citations, footnotes, and section numbering.';
  static const _technicalPrompt = 'Translate this technical text. Preserve all code blocks, URLs, and technical terms exactly. Translate explanatory text naturally. Maintain document structure.';
  static const _childrenPrompt = 'Translate this text for a young audience using simple, clear language. Maintain the playful and engaging tone.';
  static const _poetryPrompt = 'Translate this poetry capturing the spirit and emotion rather than literal meaning. Preserve rhythm, rhyme, line breaks, and poetic beauty.';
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
