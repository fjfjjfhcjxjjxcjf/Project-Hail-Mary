import 'package:logger/logger.dart';
import '../entities/document_block.dart';
import '../entities/document_page.dart';
import '../entities/document_analysis.dart';
import '../../../translation/data/sources/translation_data_source.dart';
import '../../../translation/domain/entities/translation_job.dart';
import '../../../translation/domain/entities/ai_provider.dart';

/// Translation pipeline for document blocks.
/// Translates each block independently while preserving context.
class DocumentTranslationService {
  final TranslationDataSource _dataSource;
  final Logger _logger = Logger(printer: PrettyPrinter(methodCount: 0));

  DocumentTranslationService(this._dataSource);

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
    
    final totalPages = analysis.pages.length;
    int translatedBlocks = 0;
    int totalBlocks = analysis.totalBlocks;
    
    final updatedPages = <DocumentPage>[];
    
    for (int pageIdx = 0; pageIdx < totalPages; pageIdx++) {
      final page = analysis.pages[pageIdx];
      final updatedBlocks = <DocumentBlock>[];
      
      for (final block in page.blocks) {
        // Skip blocks without translatable text
        if (block.text.trim().isEmpty || block.type == BlockType.image) {
          updatedBlocks.add(block);
          continue;
        }
        
        // Skip already translated blocks
        if (block.isTranslated && block.translatedText != null) {
          updatedBlocks.add(block);
          translatedBlocks++;
          continue;
        }
        
        try {
          final translated = await _dataSource.translateChunk(
            text: block.text,
            sourceLanguage: sourceLanguage,
            targetLanguage: targetLanguage,
            profile: profile,
            provider: provider,
          );
          
          updatedBlocks.add(block.copyWith(
            translatedText: translated,
            isTranslated: true,
          ));
        } catch (e) {
          _logger.e('Failed to translate block: $e');
          // Keep original text on failure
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

  /// Translate a single block (for incremental usage).
  Future<DocumentBlock> translateBlock({
    required DocumentBlock block,
    required AiProvider provider,
    required String sourceLanguage,
    required String targetLanguage,
    TranslationProfile profile = TranslationProfile.balanced,
  }) async {
    if (block.text.trim().isEmpty) return block;
    
    try {
      final translated = await _dataSource.translateChunk(
        text: block.text,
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
    int failed = 0;
    
    for (final page in analysis.pages) {
      for (final block in page.blocks) {
        if (block.text.trim().isEmpty) continue;
        total++;
        if (block.isTranslated) {
          translated++;
        } else if (block.translatedText == null) {
          failed++;
        }
      }
    }
    
    return {
      'total': total,
      'translated': translated,
      'failed': failed,
      'progress': total > 0 ? translated / total : 0.0,
    };
  }
}
