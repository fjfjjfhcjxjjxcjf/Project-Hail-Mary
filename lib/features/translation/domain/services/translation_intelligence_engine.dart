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

  Future<String> translate({
    required String text,
    required String sourceLang,
    required String targetLang,
    required String characterContext,
  }) async {
    final cached = await memory.lookup(text);
    if (cached != null) return cached;

    final locked = terminology.applyLocks(text);
    final normalized = consistency.normalizeEntities(locked, characterContext);
    final translation = await _sendToAiProvider(normalized, sourceLang, targetLang);
    await memory.save(text, translation);

    return translation;
  }

  Future<String> _sendToAiProvider(String text, String src, String tgt) async {
    return text;
  }
}
