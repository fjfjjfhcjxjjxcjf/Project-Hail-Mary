import 'package:flutter_test/flutter_test';
import 'package:project_hail_mary/features/translation/domain/services/profile_engine.dart';

void main() {
  group('TranslationProfileConfig', () {
    test('creates profile with defaults', () {
      final profile = TranslationProfileConfig(
        id: 'test',
        name: 'Test Profile',
        description: 'A test profile',
        contentType: 'books',
        sourceLanguage: 'en',
        targetLanguage: 'fa',
      );

      expect(profile.id, 'test');
      expect(profile.name, 'Test Profile');
      expect(profile.contentType, 'books');
      expect(profile.sourceLanguage, 'en');
      expect(profile.targetLanguage, 'fa');
    });

    test('profile with advanced settings', () {
      final profile = TranslationProfileConfig(
        id: 'advanced',
        name: 'Advanced',
        description: 'Advanced profile',
        contentType: 'books',
        sourceLanguage: 'en',
        targetLanguage: 'fa',
        temperature: 0.3,
        maxTokens: 8192,
        useContextAwareness: true,
        preserveFormatting: true,
        isUncensored: false,
        tone: TranslationTone.literary,
      );

      expect(profile.temperature, 0.3);
      expect(profile.maxTokens, 8192);
      expect(profile.useContextAwareness, true);
      expect(profile.preserveFormatting, true);
      expect(profile.tone, TranslationTone.literary);
    });

    test('fromJson and toJson roundtrip', () {
      final original = TranslationProfileConfig(
        id: 'rt',
        name: 'Roundtrip',
        description: 'Test',
        contentType: 'manga',
        sourceLanguage: 'ja',
        targetLanguage: 'en',
      );

      final json = original.toJson();
      final restored = TranslationProfileConfig.fromJson(json);

      expect(restored.id, original.id);
      expect(restored.contentType, original.contentType);
      expect(restored.sourceLanguage, original.sourceLanguage);
    });

    test('copyWith creates updated profile', () {
      final original = TranslationProfileConfig(
        id: 'copy',
        name: 'Original',
        description: 'Desc',
        contentType: 'books',
        sourceLanguage: 'en',
        targetLanguage: 'fa',
      );

      final updated = original.copyWith(
        name: 'Updated',
        temperature: 0.5,
      );

      expect(updated.name, 'Updated');
      expect(updated.temperature, 0.5);
      expect(updated.id, original.id);
    });
  });

  group('TranslationTone', () {
    test('has expected values', () {
      expect(TranslationTone.basic, isA<TranslationTone>());
      expect(TranslationTone.literary, isA<TranslationTone>());
      expect(TranslationTone.academic, isA<TranslationTone>());
      expect(TranslationTone.manga, isA<TranslationTone>());
    });
  });
}
