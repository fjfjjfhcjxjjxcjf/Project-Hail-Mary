import 'dart:async';
import 'dart:io';

import '../entities/document_content.dart';
import '../entities/document_element.dart';
import '../entities/document_parser.dart';
import '../services/document_import_pipeline.dart';
import '../services/layout_translation_pipeline.dart';
import '../services/layout_exporter.dart';
import '../../../translation/domain/entities/ai_provider.dart';
import '../../../translation/domain/entities/translation_job.dart';
import '../../../translation/data/sources/translation_data_source.dart';
import '../../../translation/domain/services/translation_memory_service.dart';

/// Unified Document Translation Service.
/// Handles streamed, chunked document translation across large books/PDFs/EPUBs
/// with memory safety and consistency.
class DocumentTranslationService {
  final DocumentImportPipeline _importPipeline;
  final LayoutTranslationPipeline _layoutTranslationPipeline;
  final TranslationMemoryService? _memoryService;

  DocumentTranslationService({
    DocumentImportPipeline? importPipeline,
    LayoutTranslationPipeline? layoutTranslationPipeline,
    TranslationMemoryService? memoryService,
    required TranslationDataSource dataSource,
  }) : _importPipeline = importPipeline ?? DocumentImportPipeline(),
       _layoutTranslationPipeline =
           layoutTranslationPipeline ?? LayoutTranslationPipeline(dataSource),
       _memoryService = memoryService;

  /// Translate a document file with memory-safe chunking/streaming per page.
  Future<String> translateDocument({
    required String filePath,
    required String sourceLanguage,
    required String targetLanguage,
    required TranslationProfile profile,
    required AiProvider provider,
    String outputFormat = 'html',
    void Function(double progress, String status)? onProgress,
  }) async {
    onProgress?.call(0.0, 'Importing and parsing document...');

    // 1. Import document using robust import pipeline
    ParserResult? parserResult;
    await for (final result in _importPipeline.importDocumentStream(filePath)) {
      parserResult = result;
    }

    if (parserResult == null ||
        !parserResult!.isSuccess ||
        parserResult!.content == null) {
      throw Exception(
        'Failed to import document: ${parserResult?.error?.message ?? "Unknown error"}',
      );
    }

    final content = parserResult!.content!;
    onProgress?.call(0.3, 'Translating pages incrementally...');

    // 2. Convert DocumentContent to DocumentLayout for layout-aware translation
    final List<PageLayout> translatedPages = [];
    final totalPages = content.pages.length;

    for (int i = 0; i < totalPages; i++) {
      final pageInfo = content.pages[i];
      final pageNum = pageInfo.pageNumber;

      onProgress?.call(
        0.3 + (0.5 * (i / (totalPages > 0 ? totalPages : 1))),
        'Translating page ${i + 1} of $totalPages...',
      );

      // Extract elements for this page
      final List<DocumentElement> pageElements = [];

      // Split page text into paragraphs/blocks safely
      final paragraphs = pageInfo.text
          .split('\n\n')
          .where((t) => t.trim().isNotEmpty)
          .toList();
      if (paragraphs.isEmpty && pageInfo.text.trim().isNotEmpty) {
        paragraphs.add(pageInfo.text.trim());
      }

      for (final textBlock in paragraphs) {
        final text = textBlock.trim();
        if (text.isEmpty) continue;

        String translatedText = text;

        // Check translation memory first if available
        if (_memoryService != null) {
          final cached = await _memoryService.getCached(
            sourceText: text,
            sourceLang: sourceLanguage,
            targetLang: targetLanguage,
          );
          if (cached != null) {
            translatedText = cached;
          } else {
            translatedText = await _translateSingleBlock(
              text: text,
              sourceLanguage: sourceLanguage,
              targetLanguage: targetLanguage,
              profile: profile,
              provider: provider,
            );

            await _memoryService.store(
              sourceText: text,
              targetText: translatedText,
              sourceLang: sourceLanguage,
              targetLang: targetLanguage,
            );
          }
        } else {
          translatedText = await _translateSingleBlock(
            text: text,
            sourceLanguage: sourceLanguage,
            targetLanguage: targetLanguage,
            profile: profile,
            provider: provider,
          );
        }

        pageElements.add(
          DocumentElement.textBlock(
            text: translatedText,
            orig: text,
            x: 0.0,
            y: 0.0,
            width: 500.0,
            height: 50.0,
            fontSize: 14.0,
            language: targetLanguage,
          ),
        );
      }

      translatedPages.add(
        PageLayout(
          pageNumber: pageNum,
          elements: pageElements,
          pageWidth: pageInfo.layoutInfo?.width ?? 600.0,
          pageHeight: pageInfo.layoutInfo?.height ?? 800.0,
        ),
      );
    }

    final translatedLayout = DocumentLayout(
      pages: translatedPages,
      title: content.metadata.title ?? '',
      author: content.metadata.author ?? '',
      totalPages: translatedPages.length,
      sourceFormat: content.metadata.parserUsed ?? 'unknown',
    );

    onProgress?.call(0.8, 'Reconstructing output document...');

    // 3. Reconstruct and export document
    String exportedResult;
    if (outputFormat.toLowerCase() == 'markdown' ||
        outputFormat.toLowerCase() == 'md') {
      exportedResult = LayoutExporter.toMarkdown(translatedLayout);
    } else {
      exportedResult = await LayoutExporter.toHtml(translatedLayout);
    }

    onProgress?.call(1.0, 'Translation complete');
    return exportedResult;
  }

  Future<String> _translateSingleBlock({
    required String text,
    required String sourceLanguage,
    required String targetLanguage,
    required TranslationProfile profile,
    required AiProvider provider,
  }) async {
    try {
      final singlePageLayout = PageLayout(
        pageNumber: 1,
        elements: [
          DocumentElement.textBlock(
            text: text,
            x: 0,
            y: 0,
            width: 100,
            height: 20,
          ),
        ],
        pageWidth: 100,
        pageHeight: 100,
      );

      final layout = DocumentLayout(
        pages: [singlePageLayout],
        totalPages: 1,
        sourceFormat: 'txt',
      );

      final translated = await _layoutTranslationPipeline.translateLayout(
        layout: layout,
        sourceLanguage: sourceLanguage,
        targetLanguage: targetLanguage,
        profile: profile,
        provider: provider,
      );

      if (translated.pages.isNotEmpty &&
          translated.pages.first.elements.isNotEmpty) {
        final elem = translated.pages.first.elements.first;
        if (elem is TextBlock) {
          return elem.text;
        }
      }
      return text;
    } catch (_) {
      return text;
    }
  }
}
