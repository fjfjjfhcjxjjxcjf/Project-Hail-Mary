import 'dart:async';

import 'package:logger/logger.dart';

import '../entities/translation_job.dart';
import '../entities/ai_provider.dart';
import '../../data/sources/provider_data_source.dart';
import '../services/translation_memory_service.dart';
import '../services/translation_context_manager.dart';
import '../services/prompt_template_engine.dart';
import '../services/profile_engine.dart';

/// Orchestrates translation with Exponential Backoff for resilience.
/// Supports both parallel (fast) and sequential (context-aware) modes.
class TranslationOrchestrator {
  final Logger _logger = Logger(printer: PrettyPrinter(methodCount: 0));
  final ProviderDataSource _dataSource;
  final TranslationMemoryService? _memoryService;
  final TranslationContextManager _contextManager = TranslationContextManager();

  TranslationOrchestrator(
    this._dataSource, {
    TranslationMemoryService? memoryService,
  }) : _memoryService = memoryService;

  /// Main entry point for translating a list of chunks
  Future<List<TranslatedChunk>> processChunks({
    required List<TranslatedChunk> chunks,
    required AiProvider provider,
    required String sourceLang,
    required String targetLang,
    required TranslationProfileConfig profile,
    Map<String, String> glossary = const {},
    Function(int completed, int total)? onProgress,
  }) async {
    _contextManager.clear();
    final results = <TranslatedChunk>[];

    // If context awareness is required, we MUST process sequentially to maintain story continuity.
    if (profile.useContextAwareness) {
      _logger.i('Starting Context-Aware Sequential Translation');
      for (var i = 0; i < chunks.length; i++) {
        final chunk = chunks[i];
        final result = await _translateSingleChunkWithContext(
          chunk: chunk,
          provider: provider,
          sourceLang: sourceLang,
          targetLang: targetLang,
          profile: profile,
          glossary: glossary,
        );
        results.add(result);
        onProgress?.call(i + 1, chunks.length);
      }
    } else {
      _logger.i('Starting Parallel Translation (No Context Memory)');
      // Original parallel logic for isolated texts (e.g., UI strings, short docs)
      final futures = chunks.map(
        (chunk) => _translateSingleChunkWithContext(
          chunk: chunk,
          provider: provider,
          sourceLang: sourceLang,
          targetLang: targetLang,
          profile: profile,
          glossary: glossary,
        ),
      );
      results.addAll(await Future.wait(futures));
      onProgress?.call(results.length, chunks.length);
    }

    return results;
  }

  Future<TranslatedChunk> _translateSingleChunkWithContext({
    required TranslatedChunk chunk,
    required AiProvider provider,
    required String sourceLang,
    required String targetLang,
    required TranslationProfileConfig profile,
    Map<String, String> glossary = const {},
  }) async {
    try {
      // Build context prompt if using context awareness
      final contextPrompt = profile.useContextAwareness
          ? _contextManager.buildContextPrompt()
          : null;

      // Build system prompt using PromptTemplateEngine
      final systemPrompt = PromptTemplateEngine.buildSystemPrompt(
        contentType: 'books', // Defaulting to books for long text
        sourceLang: sourceLang,
        targetLang: targetLang,
        profile: profile,
        glossary: glossary,
        previousContext: contextPrompt,
      );

      // Translate using the data source
      final translatedText = await _dataSource.translate(
        text: chunk.originalText,
        sourceLang: sourceLang,
        targetLang: targetLang,
        provider: provider,
        profile: profile,
        temperature: profile.defaultTemperature,
      );

      // Update Memory
      if (profile.useContextAwareness) {
        _contextManager.addTranslatedChunk(translatedText);

        // Check if we need to compress memory into a new summary
        if (_contextManager.needsSummaryUpdate) {
          await _generateAndInjectSummary(provider, profile, systemPrompt);
        }
      }

      // Cache if memory service is available
      if (_memoryService != null && translatedText.isNotEmpty) {
        await _memoryService!.store(
          sourceText: chunk.originalText,
          targetText: translatedText,
          sourceLang: sourceLang,
          targetLang: targetLang,
        );
      }

      return chunk.copyWith(translatedText: translatedText, isComplete: true);
    } catch (e) {
      _logger.e('Failed to translate chunk ${chunk.id}: $e');
      return chunk; // Return incomplete chunk on failure
    }
  }

  /// Generates a compressed summary of the current context
  Future<void> _generateAndInjectSummary(
    AiProvider provider,
    TranslationProfileConfig profile,
    String systemPrompt,
  ) async {
    try {
      _logger.i('Memory full: Compressing context into a new story summary...');
      final currentContext = _contextManager.buildContextPrompt();

      // Use the existing translate method but with a summary request
      final summaryText = await _dataSource.translate(
        text:
            'Based on the following story context, write a highly compressed summary (max 300 words) of the plot, character relationships, and current situation. Ignore meta-notes. Focus strictly on narrative facts.\n\n${currentContext}',
        sourceLang: 'en',
        targetLang: 'en',
        provider: provider,
        profile: profile,
        temperature: 0.3,
      );

      _contextManager.updateRunningSummary(summaryText);
      _logger.i('Context successfully compressed.');
    } catch (e) {
      _logger.w('Failed to generate running summary: $e');
      // If summary generation fails, we continue without crashing,
      // the sliding window will just keep moving.
    }
  }
}
