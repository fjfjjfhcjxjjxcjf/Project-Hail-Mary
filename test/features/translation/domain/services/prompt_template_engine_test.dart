import 'package:flutter_test/flutter_test';
import 'package:project_hail_mary/features/translation/domain/services/prompt_template_engine.dart';
import 'package:project_hail_mary/features/translation/domain/services/profile_engine.dart';

void main() {
  group('PromptTemplateEngine', () {
    test('builds system prompt with basic params', () {
      final profile = TranslationProfileConfig(
        id: 'test',
        name: 'Test Profile',
        description: 'Test',
        contentType: 'books',
        sourceLanguage: 'en',
        targetLanguage: 'fa',
      );

      final prompt = PromptTemplateEngine.buildSystemPrompt(
        contentType: 'books',
        sourceLang: 'en',
        targetLang: 'fa',
        profile: profile,
      );

      expect(prompt, contains('en'));
      expect(prompt, contains('fa'));
    });

    test('includes glossary in prompt', () {
      final profile = TranslationProfileConfig(
        id: 'test',
        name: 'Test',
        description: 'Test',
        contentType: 'books',
        sourceLanguage: 'en',
        targetLanguage: 'fa',
      );

      final prompt = PromptTemplateEngine.buildSystemPrompt(
        contentType: 'books',
        sourceLang: 'en',
        targetLang: 'fa',
        profile: profile,
        glossary: {'hello': 'سلام'},
      );

      expect(prompt, contains('hello'));
      expect(prompt, contains('سلام'));
    });

    test('includes context when provided', () {
      final profile = TranslationProfileConfig(
        id: 'test',
        name: 'Test',
        description: 'Test',
        contentType: 'books',
        sourceLanguage: 'en',
        targetLanguage: 'fa',
      );

      final context = 'Previous: Hello world';
      final prompt = PromptTemplateEngine.buildSystemPrompt(
        contentType: 'books',
        sourceLang: 'en',
        targetLang: 'fa',
        profile: profile,
        previousContext: context,
      );

      expect(prompt, contains(context));
    });

    test('includes formatting constraints when enabled', () {
      final profile = TranslationProfileConfig(
        id: 'test',
        name: 'Test',
        description: 'Test',
        contentType: 'books',
        sourceLanguage: 'en',
        targetLanguage: 'fa',
        preserveFormatting: true,
      );

      final prompt = PromptTemplateEngine.buildSystemPrompt(
        contentType: 'books',
        sourceLang: 'en',
        targetLang: 'fa',
        profile: profile,
      );

      expect(prompt, contains('Formatting'));
    });
  });
}
