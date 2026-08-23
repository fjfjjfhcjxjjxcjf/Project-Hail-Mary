import 'package:flutter_test/flutter_test';
import 'package:project_hail_mary/features/translation/domain/services/translation_context_manager.dart';

void main() {
  group('TranslationContextManager', () {
    final manager = TranslationContextManager();

    setUp(() {
      manager.clear();
    });

    test('initial state is empty', () {
      expect(manager.buildContextPrompt(), '');
      expect(manager.needsSummaryUpdate, false);
    });

    test('adds translated chunk', () {
      manager.addTranslatedChunk('Translated text 1');
      expect(manager.buildContextPrompt(), contains('Translated text 1'));
    });

    test('slides window after max chunks', () {
      manager.addTranslatedChunk('Chunk 1');
      manager.addTranslatedChunk('Chunk 2');
      manager.addTranslatedChunk('Chunk 3'); // Should slide

      final context = manager.buildContextPrompt();
      expect(context, isNot(contains('Chunk 1')));
      expect(context, contains('Chunk 2'));
      expect(context, contains('Chunk 3'));
    });

    test('tracks chunks for summary update', () {
      for (int i = 0; i < 20; i++) {
        manager.addTranslatedChunk('Chunk $i');
      }

      expect(manager.needsSummaryUpdate, true);
    });

    test('resets counter after summary update', () {
      for (int i = 0; i < 20; i++) {
        manager.addTranslatedChunk('Chunk $i');
      }

      manager.updateRunningSummary('New summary');
      expect(manager.needsSummaryUpdate, false);
    });

    test('includes running summary in prompt', () {
      manager.updateRunningSummary('Story summary');
      manager.addTranslatedChunk('New text');

      final prompt = manager.buildContextPrompt();
      expect(prompt, contains('Story summary'));
      expect(prompt, contains('New text'));
    });

    test('clears all state', () {
      manager.addTranslatedChunk('Text');
      manager.updateRunningSummary('Summary');

      manager.clear();

      expect(manager.buildContextPrompt(), '');
      expect(manager.needsSummaryUpdate, false);
    });

    test('builds context prompt with all parts', () {
      manager.updateRunningSummary('Long summary');
      
      for (int i = 0; i < 3; i++) {
        manager.addTranslatedChunk('Chunk $i');
      }

      final prompt = manager.buildContextPrompt();
      expect(prompt, contains('Long summary'));
      expect(prompt, contains('Chunk 2'));
      expect(prompt, contains('Chunk 3'));
    });
  });
}
