import 'terminology_service.dart';
import 'translation_memory_service.dart';
import 'consistency_engine.dart';

/// Translation Intelligence Orchestrator (Vol VIII).
class TranslationIntelligenceEngine {
  final TerminologyService terminology;
  final TranslationMemoryService memory;
  final ConsistencyEngine consistency;

  TranslationIntelligenceEngine({
    required this.terminology,
    required this.memory,
    required this.consistency,
  });

  Future<String?> translate({
    required String text,
    required String sourceLang,
    required String targetLang,
    required String characterContext,
  }) async {
    // Check translation memory for exact match first.
    final cached = await memory.getCached(
      sourceText: text,
      sourceLang: sourceLang,
      targetLang: targetLang,
    );
    if (cached != null) return cached;
    if (cached != null) return cached.targetText;

    final translation = await _sendToAiProvider(text, sourceLang, targetLang);

    await memory.store(
      sourceText: text,
      targetText: translation,
      sourceLang: sourceLang,
      targetLang: targetLang,
      characterName: characterContext.isEmpty ? null : characterContext,
    );

    return translation;
  }

  Future<String> _sendToAiProvider(String text, String src, String tgt) async {
    return text;
  }
}