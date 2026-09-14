import 'package:logger/logger.dart';
import 'package:uuid/uuid.dart';

import '../entities/document_block.dart';
import '../../../translation/data/sources/translation_data_source.dart';
import '../../../translation/domain/entities/translation_job.dart';
import '../../../translation/domain/entities/ai_provider.dart';

final _uuid = Uuid();

/// A translation candidate with its profile.
class TranslationCandidate {
  final String id;
  final TranslationProfile profile;
  final String text;
  final bool isSelected;

  const TranslationCandidate({
    required this.id,
    required this.profile,
    required this.text,
    this.isSelected = false,
  });
}

/// Multiple Translation Candidates service.
/// Generates multiple translation options for user selection.
class TranslationCandidatesService {
  final TranslationDataSource _dataSource;
  final Logger _logger = Logger(printer: PrettyPrinter(methodCount: 0));

  TranslationCandidatesService(this._dataSource);

  /// Generate multiple translation candidates for a text block.
  Future<List<TranslationCandidate>> generateCandidates({
    required String text,
    required String sourceLanguage,
    required String targetLanguage,
    required AiProvider provider,
    List<TranslationProfile>? profiles,
  }) async {
    final targetProfiles =
        profiles ??
        [
          TranslationProfile.literal,
          TranslationProfile.balanced,
          TranslationProfile.natural,
          TranslationProfile.literary,
        ];

    _logger.i('Generating ${targetProfiles.length} translation candidates...');

    final candidates = <TranslationCandidate>[];

    for (final profile in targetProfiles) {
      try {
        final translated = await _dataSource.translateChunk(
          text: text,
          sourceLanguage: sourceLanguage,
          targetLanguage: targetLanguage,
          profile: profile,
          provider: provider,
        );

        candidates.add(
          TranslationCandidate(
            id: _uuid.v4(),
            profile: profile,
            text: translated,
          ),
        );
      } catch (e) {
        _logger.e('Failed to generate candidate for ${profile.name}: $e');
      }
    }

    _logger.i('Generated ${candidates.length} candidates');
    return candidates;
  }

  /// Generate candidates for subtitle/manga profiles.
  Future<List<TranslationCandidate>> generateSubtitleCandidates({
    required String text,
    required String sourceLanguage,
    required String targetLanguage,
    required AiProvider provider,
  }) {
    return generateCandidates(
      text: text,
      sourceLanguage: sourceLanguage,
      targetLanguage: targetLanguage,
      provider: provider,
      profiles: [
        TranslationProfile.balanced,
        TranslationProfile.natural,
        TranslationProfile.subtitle,
      ],
    );
  }

  /// Generate candidates for manga profiles.
  Future<List<TranslationCandidate>> generateMangaCandidates({
    required String text,
    required String sourceLanguage,
    required String targetLanguage,
    required AiProvider provider,
  }) {
    return generateCandidates(
      text: text,
      sourceLanguage: sourceLanguage,
      targetLanguage: targetLanguage,
      provider: provider,
      profiles: [
        TranslationProfile.balanced,
        TranslationProfile.natural,
        TranslationProfile.manga,
      ],
    );
  }
}
