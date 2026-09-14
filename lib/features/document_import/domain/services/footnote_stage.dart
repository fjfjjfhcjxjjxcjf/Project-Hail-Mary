import '../entities/document_element.dart';
import '../../../translation/data/services/footnote_service.dart';
import 'pipeline_stages.dart';

/// Footnote Pipeline Stage — adds footnotes after translation.
/// Detects unfamiliar terms and adds definitions/references.
/// Appends a footnotes section as the last element on the last page.
class FootnoteStage extends PipelineStage {
  final FootnoteService _footnoteService;

  FootnoteStage({FootnoteService? footnoteService})
    : _footnoteService = footnoteService ?? FootnoteService();

  @override
  String get name => 'Footnotes';

  @override
  Future<PageLayout> process(PageLayout page, PipelineContext context) async {
    // Only process the last page to append footnotes
    final isLastPage =
        context.getState<int>('totalPages') ==
        context.getState<int>('currentPageIndex');

    if (!isLastPage) return page;

    // Check if footnotes are enabled
    final enabled = context.getState<bool>('enableFootnotes') ?? false;
    if (!enabled) return page;

    final footnotesSection = _footnoteService.generateFootnotesSection();
    if (footnotesSection.isEmpty) return page;

    // Find the maximum Y position on the page
    double maxY = 0;
    for (final el in page.elements) {
      final bottom = el.y + el.height;
      if (bottom > maxY) maxY = bottom;
    }

    // Add footnotes as a text block at the bottom
    final footnoteElement = DocumentElement.textBlock(
      text: footnotesSection,
      x: 0,
      y: maxY + 40,
      width: page.pageWidth,
      height: 200,
      fontSize: 10,
      label: DocItemLabel.footnote,
      contentLayer: ContentLayer.notes,
      selfRef: '#/footnotes',
      readingOrder: page.elements.length,
    );

    return PageLayout(
      pageNumber: page.pageNumber,
      elements: [...page.elements, footnoteElement],
      pageWidth: page.pageWidth,
      pageHeight: page.pageHeight + 240,
    );
  }

  /// Scan translated text for terms that might need footnotes.
  /// Call this after translation of each text block.
  List<String> detectTermsNeedingFootnotes(
    String originalText,
    String translatedText,
  ) {
    final terms = <String>[];

    // Detect capitalized words (potential proper nouns)
    final capitalizedPattern = RegExp(r'\b[A-Z][a-z]+(?:\s[A-Z][a-z]+)*\b');
    for (final match in capitalizedPattern.allMatches(originalText)) {
      final term = match.group(0)!;
      // Skip common English words
      if (!_isCommonWord(term)) {
        terms.add(term);
      }
    }

    // Detect numbers with special formatting (dates, percentages)
    final numberPattern = RegExp(
      r'\b\d{4}\b|\b\d{1,2}[/\-]\d{1,2}[/\-]\d{2,4}\b',
    );
    for (final match in numberPattern.allMatches(originalText)) {
      // Numbers might need context
    }

    return terms;
  }

  bool _isCommonWord(String word) {
    const common = {
      'The',
      'This',
      'That',
      'These',
      'Those',
      'When',
      'Where',
      'What',
      'Which',
      'Who',
      'How',
      'But',
      'And',
      'For',
      'Not',
      'All',
      'Can',
      'Had',
      'Her',
      'Was',
      'One',
      'Our',
      'Out',
      'Are',
      'Has',
      'His',
      'Its',
      'May',
      'New',
      'Now',
      'Old',
      'See',
      'Way',
      'Day',
      'Did',
      'Get',
      'Let',
      'Say',
      'She',
      'Too',
      'Use',
      'Man',
      'Big',
      'End',
      'Why',
      'Try',
      'Ask',
      'Men',
      'ran',
      'said',
      'each',
      'make',
      'like',
      'long',
      'look',
      'many',
      'some',
      'them',
      'than',
      'very',
      'come',
      'could',
      'have',
      'will',
      'been',
      'from',
      'they',
      'were',
      'your',
      'with',
    };
    return common.contains(word);
  }

  /// Get the footnote service for external use.
  FootnoteService get footnoteService => _footnoteService;
}
