import '../entities/document_element.dart';
import '../../translation/domain/entities/translation_job.dart';
import '../../translation/data/sources/translation_data_source.dart';

/// Translates a DocumentLayout by translating text blocks in-place.
/// Preserves positions, formatting, and images.
class LayoutTranslationPipeline {
  final TranslationDataSource _dataSource;

  LayoutTranslationPipeline(this._dataSource);

  /// Translate all text blocks in a DocumentLayout.
  /// Returns a new DocumentLayout with translated text.
  Future<DocumentLayout> translateLayout({
    required DocumentLayout layout,
    required String sourceLanguage,
    required String targetLanguage,
    required TranslationProfile profile,
    required String providerId,
    String? customPrompt,
    void Function(double progress)? onProgress,
  }) async {
    final translatedPages = <PageLayout>[];

    for (int i = 0; i < layout.pages.length; i++) {
      final page = layout.pages[i];
      final translatedElements = <DocumentElement>[];

      for (final element in page.elements) {
        if (element is TextBlock && element.text.trim().isNotEmpty) {
          // Translate the text
          final translatedText = await _translateText(
            text: element.text,
            sourceLanguage: sourceLanguage,
            targetLanguage: targetLanguage,
            profile: profile,
            providerId: providerId,
            customPrompt: customPrompt,
          );

          // Keep the same position, size, formatting
          translatedElements.add(DocumentElement.textBlock(
            text: translatedText,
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
          ));
        } else {
          // Keep images, tables, etc. unchanged
          translatedElements.add(element);
        }
      }

      translatedPages.add(PageLayout(
        pageNumber: page.pageNumber,
        elements: translatedElements,
        pageWidth: page.pageWidth,
        pageHeight: page.pageHeight,
      ));

      // Report progress
      onProgress?.call((i + 1) / layout.pages.length);
    }

    return DocumentLayout(
      pages: translatedPages,
      defaultDirection: _isRtlLanguage(targetLanguage) ? 'rtl' : 'ltr',
      title: layout.title,
      author: layout.author,
    );
  }

  /// Translate a single text block.
  Future<String> _translateText({
    required String text,
    required String sourceLanguage,
    required String targetLanguage,
    required TranslationProfile profile,
    required String providerId,
    String? customPrompt,
  }) async {
    try {
      final result = await _dataSource.translate(
        text: text,
        sourceLanguage: sourceLanguage,
        targetLanguage: targetLanguage,
        profile: profile,
        providerId: providerId,
        customPrompt: customPrompt,
      );
      return result;
    } catch (e) {
      // Return original text if translation fails
      return text;
    }
  }

  bool _isRtlLanguage(String langCode) {
    const rtlLangs = ['ar', 'fa', 'he', 'ur', 'yi', 'ps', 'sd', 'ug'];
    return rtlLangs.contains(langCode.toLowerCase());
  }
}
