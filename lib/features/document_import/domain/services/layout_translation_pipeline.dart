import '../entities/document_element.dart';
import '../../../translation/domain/entities/translation_job.dart';
import '../../../translation/domain/entities/ai_provider.dart';
import '../../../translation/data/sources/translation_data_source.dart';

class LayoutTranslationPipeline {
  final TranslationDataSource _dataSource;
  static const String _blockSeparator = '\n\n---BLOCK---\n\n';

  LayoutTranslationPipeline(this._dataSource);

  Future<DocumentLayout> translateLayout({
    required DocumentLayout layout,
    required String sourceLanguage,
    required String targetLanguage,
    required TranslationProfile profile,
    required AiProvider provider,
    void Function(double progress)? onProgress,
  }) async {
    final translatedPages = <PageLayout>[];

    for (int i = 0; i < layout.pages.length; i++) {
      final page = layout.pages[i];

      // 1. Gather all translatable text nodes
      final textNodes = <String>[];
      for (final element in page.elements) {
        if (element is TextBlock && element.text.trim().isNotEmpty) {
          textNodes.add(element.text.trim());
        } else if (element is TableBlock) {
          for (final row in element.rows) {
            for (final cell in row) {
              if (cell.trim().isNotEmpty) textNodes.add(cell.trim());
            }
          }
        }
      }

      // 2. Context-Aware Batched Translation
      final List<String> translatedNodes = [];
      if (textNodes.isNotEmpty) {
        final batchedText = textNodes.join(_blockSeparator);
        final translatedBatch = await _translateText(
          text: batchedText,
          sourceLanguage: sourceLanguage,
          targetLanguage: targetLanguage,
          profile: profile,
          provider: provider,
        );

        final splitTranslated = translatedBatch.split(
          RegExp(r'\n*\s*---BLOCK---\s*\n*'),
        );
        if (splitTranslated.length == textNodes.length) {
          translatedNodes.addAll(splitTranslated);
        } else {
          translatedNodes.addAll(textNodes);
        }
      }

      // 3. Remap translated text precisely back to the original layout elements
      int nodeIndex = 0;
      final translatedElements = <DocumentElement>[];

      for (final element in page.elements) {
        if (element is TextBlock && element.text.trim().isNotEmpty) {
          translatedElements.add(
            DocumentElement.textBlock(
              text: translatedNodes.isNotEmpty
                  ? translatedNodes[nodeIndex++]
                  : element.text,
              orig: element.text,
              x: element.x,
              y: element.y,
              width: element.width,
              height: element.height,
              fontSize: element.fontSize,
              fontWeight: element.fontWeight,
              fontStyle: element.fontStyle,
              fontFamily: element.fontFamily,
              color: element.color,
              language: targetLanguage,
              label: element.label,
              contentLayer: element.contentLayer,
              selfRef: element.selfRef,
              readingOrder: element.readingOrder,
            ),
          );
        } else if (element is TableBlock) {
          final translatedRows = <List<String>>[];
          for (final row in element.rows) {
            final translatedRow = <String>[];
            for (final cell in row) {
              translatedRow.add(
                cell.trim().isNotEmpty && translatedNodes.isNotEmpty
                    ? translatedNodes[nodeIndex++]
                    : cell,
              );
            }
            translatedRows.add(translatedRow);
          }
          translatedElements.add(
            DocumentElement.tableBlock(
              rows: translatedRows,
              x: element.x,
              y: element.y,
              width: element.width,
              height: element.height,
              cellPositions: element.cellPositions,
              label: element.label,
              contentLayer: element.contentLayer,
              selfRef: element.selfRef,
              readingOrder: element.readingOrder,
            ),
          );
        } else {
          translatedElements.add(element);
        }
      }

      translatedPages.add(
        PageLayout(
          pageNumber: page.pageNumber,
          elements: translatedElements,
          pageWidth: page.pageWidth,
          pageHeight: page.pageHeight,
        ),
      );

      onProgress?.call((i + 1) / layout.pages.length);
    }

    return DocumentLayout(
      pages: translatedPages,
      defaultDirection: _isRtlLanguage(targetLanguage) ? 'rtl' : 'ltr',
      title: layout.title,
      author: layout.author,
      totalPages: translatedPages.length,
      sourceFormat: layout.sourceFormat,
    );
  }

  Future<String> _translateText({
    required String text,
    required String sourceLanguage,
    required String targetLanguage,
    required TranslationProfile profile,
    required AiProvider provider,
  }) async {
    try {
      return await _dataSource.translateChunk(
        text: text,
        sourceLanguage: sourceLanguage,
        targetLanguage: targetLanguage,
        profile: profile,
        provider: provider,
      );
    } catch (e) {
      return text;
    }
  }

  bool _isRtlLanguage(String langCode) {
    const rtlLangs = ['ar', 'fa', 'he', 'ur', 'yi', 'ps', 'sd', 'ug'];
    return rtlLangs.contains(langCode.toLowerCase());
  }
}
