import 'package:logger/logger.dart';
import '../entities/document_block.dart';
import '../entities/document_page.dart';
import '../entities/document_analysis.dart';
import '../entities/terminology.dart';
import '../../../translation/data/sources/translation_data_source.dart';
import '../../../translation/domain/entities/translation_job.dart';
import '../../../translation/domain/entities/ai_provider.dart';
import 'terminology_service.dart';

/// Translation pipeline for document blocks with terminology consistency.
/// Ensures all terms are translated consistently using the glossary.
class DocumentTranslationService {
  final TranslationDataSource _dataSource;
  final TerminologyService _terminologyService;
  final Logger _logger = Logger(printer: PrettyPrinter(methodCount: 0));

  DocumentTranslationService(this._dataSource, {TerminologyService? terminologyService})
      : _terminologyService = terminologyService ?? TerminologyService();

  /// Get the terminology service for direct access.
  TerminologyService get terminology => _terminologyService;

  /// Translate all blocks in a document analysis.
  Future<DocumentAnalysis> translateDocument({
    required DocumentAnalysis analysis,
    required AiProvider provider,
    required String sourceLanguage,
    required String targetLanguage,
    TranslationProfile profile = TranslationProfile.balanced,
    void Function(double progress, String status)? onProgress,
  }) async {
    _logger.i('Starting document translation: ${analysis.documentName}');

    // 1. Auto-detect existing terminology from previous translations
    _terminologyService.autoDetectTerms(analysis);

    // 2. Generate glossary prompt for AI
    final glossaryPrompt = _terminologyService.generateGlossaryPrompt();
    _logger.i('Glossary has ${_terminologyService.entries.length} terms');

    final totalPages = analysis.pages.length;
    int translatedBlocks = 0;
    int totalBlocks = analysis.totalBlocks;

    final updatedPages = <DocumentPage>[];

    for (int pageIdx = 0; pageIdx < totalPages; pageIdx++) {
      final page = analysis.pages[pageIdx];
      final updatedBlocks = <DocumentBlock>[];

      for (final block in page.blocks) {
        if (block.text.trim().isEmpty || block.type == BlockType.image) {
          updatedBlocks.add(block);
          continue;
        }

        if (block.isTranslated && block.translatedText != null) {
          updatedBlocks.add(block);
          translatedBlocks++;
          continue;
        }

        try {
          // Build translation text with glossary context
          String textToTranslate = block.text;

          // Prepend glossary context for locked terms
          if (glossaryPrompt.isNotEmpty) {
            textToTranslate = '$glossaryPrompt\n\n$textToTranslate';
          }

          final translated = await _dataSource.translateChunk(
            text: textToTranslate,
            sourceLanguage: sourceLanguage,
            targetLanguage: targetLanguage,
            profile: profile,
            provider: provider,
          );

          // Auto-detect new terms from this translation
          _autoDetectFromBlock(block.text, translated, page.pageNumber);

          updatedBlocks.add(block.copyWith(
            translatedText: translated,
            isTranslated: true,
          ));
        } catch (e) {
          _logger.e('Failed to translate block: $e');
          updatedBlocks.add(block);
        }

        translatedBlocks++;
        final progress = totalBlocks > 0 ? translatedBlocks / totalBlocks : 0.0;
        onProgress?.call(progress, 'Translating block $translatedBlocks of $totalBlocks');
      }

      updatedPages.add(page.copyWith(blocks: updatedBlocks));
    }

    final result = analysis.copyWith(
      pages: updatedPages,
      status: AnalysisStatus.completed,
      progress: 1.0,
      completedAt: DateTime.now(),
    );

    _logger.i('Translation complete: $translatedBlocks blocks translated');
    return result;
  }

  /// Auto-detect terms from a single source-translation pair.
  void _autoDetectFromBlock(String source, String translated, int pageNumber) {
    final sourceTerms = _extractProperNouns(source);
    final translatedTerms = _extractProperNouns(translated);

    for (int i = 0; i < sourceTerms.length && i < translatedTerms.length; i++) {
      // Only add if term is not already locked
      final existing = _terminologyService.getTerm(sourceTerms[i]);
      if (existing == null || !existing.isLocked) {
        _terminologyService.addOrUpdateTerm(
          sourceTerm: sourceTerms[i],
          translatedTerm: translatedTerms[i],
          pageNumber: pageNumber,
        );
      }
    }
  }

  List<String> _extractProperNouns(String text) {
    final terms = <String>[];
    final words = text.split(RegExp(r'\s+'));

    for (int i = 0; i < words.length; i++) {
      final word = words[i].replaceAll(RegExp(r'[^\w]'), '');
      if (word.isEmpty) continue;

      final isFirstWord = i == 0 || (i > 0 && words[i - 1].endsWith(RegExp(r'[.!?]')));
      if (word[0] == word[0].toUpperCase() && word[0] != word[0].toLowerCase() && !isFirstWord) {
        if (word.length > 1 && !_isCommonWord(word)) {
          terms.add(word);
        }
      }
    }

    return terms;
  }

  bool _isCommonWord(String word) {
    const common = {'The', 'This', 'That', 'There', 'Their', 'What', 'When', 'Where', 'Which', 'While', 'After', 'Before', 'Between', 'Under', 'Over', 'Into', 'With', 'From', 'About', 'Would', 'Could', 'Should', 'Have', 'Been', 'Were', 'Being', 'Will', 'Shall', 'Can', 'May', 'Might', 'Must'};
    return common.contains(word);
  }

  /// Translate a single block.
  Future<DocumentBlock> translateBlock({
    required DocumentBlock block,
    required AiProvider provider,
    required String sourceLanguage,
    required String targetLanguage,
    TranslationProfile profile = TranslationProfile.balanced,
  }) async {
    if (block.text.trim().isEmpty) return block;

    final glossaryPrompt = _terminologyService.generateGlossaryPrompt();
    String textToTranslate = block.text;
    if (glossaryPrompt.isNotEmpty) {
      textToTranslate = '$glossaryPrompt\n\n$textToTranslate';
    }

    try {
      final translated = await _dataSource.translateChunk(
        text: textToTranslate,
        sourceLanguage: sourceLanguage,
        targetLanguage: targetLanguage,
        profile: profile,
        provider: provider,
      );

      return block.copyWith(
        translatedText: translated,
        isTranslated: true,
      );
    } catch (e) {
      _logger.e('Failed to translate block: $e');
      return block;
    }
  }

  /// Get translation statistics.
  Map<String, dynamic> getStats(DocumentAnalysis analysis) {
    int total = 0;
    int translated = 0;

    for (final page in analysis.pages) {
      for (final block in page.blocks) {
        if (block.text.trim().isEmpty) continue;
        total++;
        if (block.isTranslated) translated++;
      }
    }

    return {
      'total': total,
      'translated': translated,
      'progress': total > 0 ? translated / total : 0.0,
      'terminology': _terminologyService.getStats(),
    };
  }
}
