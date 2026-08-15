import 'dart:async';
import 'dart:collection';
import 'dart:math' as math;
import 'package:logger/logger.dart';
import '../entities/translation_job.dart';
import '../entities/ai_provider.dart';
import '../../data/sources/provider_data_source.dart';
import '../services/translation_memory_service.dart';

/// Orchestrates parallel translation with Exponential Backoff for resilience.
class TranslationOrchestrator {
  final Logger _logger = Logger(printer: PrettyPrinter(methodCount: 0));
  final ProviderDataSource _dataSource;
  final TranslationMemoryService? _memoryService;

  TranslationOrchestrator(this._dataSource, {TranslationMemoryService? memoryService})
      : _memoryService = memoryService;

  Future<List<TranslatedChunk>> translateParallel({
    required List<TranslatedChunk> chunks,
    required AiProvider provider,
    required String sourceLang,
    required String targetLang,
    required String systemPrompt,
    int maxConcurrent = 3,
    Function(int completed, int total)? onProgress,
  }) async {
    final completedChunks = <int, TranslatedChunk>{};
    final semaphore = _Semaphore(maxConcurrent);
    final futures = <Future<void>>[];

    for (int i = 0; i < chunks.length; i++) {
      final chunk = chunks[i];
      final index = i;

      futures.add(semaphore.acquire().then((_) async {
        try {
          if (_memoryService != null) {
            final cached = await _memoryService!.getCached(
              sourceText: chunk.originalText, sourceLang: sourceLang, targetLang: targetLang,
            );
            if (cached != null) {
              completedChunks[index] = TranslatedChunk(
                id: chunk.id, index: chunk.index, originalText: chunk.originalText,
                translatedText: cached, isComplete: true,
              );
              onProgress?.call(completedChunks.length, chunks.length);
              return;
            }
          }

          // Exponential Backoff Retry Logic
          int retries = 0;
          const int maxRetries = 5;
          String translated = '';
          bool success = false;

          while (!success && retries <= maxRetries) {
            try {
              translated = await _dataSource.translate(
                text: chunk.originalText, sourceLang: sourceLang, targetLang: targetLang, provider: provider,
              );
              success = true;
            } catch (e) {
              final errorStr = e.toString().toLowerCase();
              if (errorStr.contains('429') || errorStr.contains('503') || errorStr.contains('timeout')) {
                retries++;
                if (retries > maxRetries) rethrow;
                final delaySeconds = math.pow(2, retries).toInt();
                _logger.w('[Rate Limit/Network Error] Retrying chunk $index in $delaySeconds seconds (Attempt $retries/$maxRetries)...');
                await Future.delayed(Duration(seconds: delaySeconds));
              } else {
                rethrow; // Fatal error, do not retry
              }
            }
          }

          if (_memoryService != null && success) {
            await _memoryService!.cache(
              sourceText: chunk.originalText, sourceLang: sourceLang, targetLang: targetLang, translation: translated,
            );
          }

          completedChunks[index] = TranslatedChunk(
            id: chunk.id, index: chunk.index, originalText: chunk.originalText,
            translatedText: translated, isComplete: true,
          );
          onProgress?.call(completedChunks.length, chunks.length);

        } catch (e) {
          _logger.e('Chunk $index translation failed permanently: $e');
          completedChunks[index] = TranslatedChunk(
            id: chunk.id, index: chunk.index, originalText: chunk.originalText,
            translatedText: '[Translation failed: $e]', isComplete: false, errorMessage: e.toString(),
          );
          onProgress?.call(completedChunks.length, chunks.length);
        } finally {
          semaphore.release();
        }
      }));
    }

    await Future.wait(futures);
    final sortedKeys = completedChunks.keys.toList()..sort();
    return sortedKeys.map((k) => completedChunks[k]!).toList();
  }
}

class _Semaphore {
  final int _maxCount;
  int _currentCount = 0;
  final Queue<_CompleterWrapper> _queue = Queue<_CompleterWrapper>();

  _Semaphore(this._maxCount);

  Future<void> acquire() {
    if (_currentCount < _maxCount) {
      _currentCount++;
      return Future.value();
    }
    final completer = Completer<void>();
    _queue.add(_CompleterWrapper(completer));
    return completer.future;
  }

  void release() {
    if (_queue.isNotEmpty) {
      final wrapper = _queue.removeFirst();
      wrapper.completer.complete();
    } else {
      _currentCount--;
    }
  }
}

class _CompleterWrapper {
  final Completer<void> completer;
  _CompleterWrapper(this.completer);
}
