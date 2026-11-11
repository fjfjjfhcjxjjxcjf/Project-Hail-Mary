import '../entities/document_element.dart';
import 'ocr_classification_stages.dart';
import 'footnote_stage.dart';
import 'chart_formula_stage.dart';

/// A single stage in the document processing pipeline.
/// Inspired by Docling's multi-stage pipeline architecture.
/// Each stage processes a page and returns the modified page.
abstract class PipelineStage {
  /// Name of this stage (for logging/debugging).
  String get name;

  /// Process a single page and return the modified page.
  Future<PageLayout> process(PageLayout page, PipelineContext context);
}

/// Shared context passed between pipeline stages.
/// Stages can read/write shared state here.
class PipelineContext {
  /// The original document layout (read-only reference).
  final DocumentLayout originalLayout;

  /// Accumulated errors/warnings from all stages.
  final List<String> warnings = [];

  /// Shared state between stages (key-value store).
  final Map<String, dynamic> state = {};

  /// Current processing stage index.
  int currentStageIndex = 0;

  /// Total number of stages.
  int totalStages = 0;

  PipelineContext({required this.originalLayout});

  /// Add a warning (non-fatal).
  void addWarning(String message) {
    warnings.add('[$name] $message');
  }

  /// Get a value from shared state.
  T? getState<T>(String key) => state[key] as T?;

  /// Set a value in shared state.
  void setState(String key, dynamic value) {
    state[key] = value;
  }

  String get name => 'Stage $currentStageIndex';
}

/// Multi-stage pipeline that processes pages through a series of stages.
/// Inspired by Docling's StandardPdfPipeline.
class MultiStagePipeline {
  final List<PipelineStage> _stages = [];

  /// Add a stage to the pipeline.
  void addStage(PipelineStage stage) {
    _stages.add(stage);
  }

  /// Get all registered stages.
  List<PipelineStage> get stages => List.unmodifiable(_stages);

  /// Process all pages through all stages.
  Future<DocumentLayout> process(DocumentLayout input) async {
    final context = PipelineContext(originalLayout: input);
    context.totalStages = _stages.length;

    final processedPages = <PageLayout>[];

    for (final page in input.pages) {
      var currentPage = page;

      for (int i = 0; i < _stages.length; i++) {
        context.currentStageIndex = i;
        try {
          currentPage = await _stages[i].process(currentPage, context);
        } catch (e) {
          context.addWarning('Stage ${_stages[i].name} failed: $e');
          // Continue with the page as-is from previous stage
        }
      }

      processedPages.add(currentPage);
    }

    return DocumentLayout(
      pages: processedPages,
      title: input.title,
      author: input.author,
      defaultDirection: input.defaultDirection,
      totalPages: processedPages.length,
      sourceFormat: input.sourceFormat,
    );
  }
}

// ═══════════════════════════════════════════════════════════════════
// Built-in Pipeline Stages
// ═══════════════════════════════════════════════════════════════════

/// Stage 1: Page Preprocessing
/// - Normalizes element positions
/// - Merges overlapping text blocks
/// - Removes empty elements
class PagePreprocessingStage extends PipelineStage {
  @override
  String get name => 'PagePreprocessing';

  @override
  Future<PageLayout> process(PageLayout page, PipelineContext context) async {
    final cleaned = <DocumentElement>[];

    for (final element in page.elements) {
      // Skip empty text blocks
      if (element is TextBlock && element.text.trim().isEmpty) continue;

      // Skip zero-size elements
      if (element.width <= 0 || element.height <= 0) {
        if (element is! TextBlock || element.text.trim().isNotEmpty) {
          cleaned.add(element);
        }
        continue;
      }

      cleaned.add(element);
    }

    return PageLayout(
      pageNumber: page.pageNumber,
      elements: cleaned,
      pageWidth: page.pageWidth,
      pageHeight: page.pageHeight,
    );
  }
}

/// Stage 2: Layout Postprocessing
/// - Assigns reading order within a page
/// - Merges close text blocks (same line)
/// - Handles orphan text regions
class LayoutPostprocessStage extends PipelineStage {
  @override
  String get name => 'LayoutPostprocess';

  @override
  Future<PageLayout> process(PageLayout page, PipelineContext context) async {
    final elements = List<DocumentElement>.from(page.elements);

    // Sort by existing reading order if assigned, then fallback to vertical position
    elements.sort((a, b) {
      if (a.readingOrder != b.readingOrder) {
        return a.readingOrder.compareTo(b.readingOrder);
      }
      final yDiff = a.y - b.y;
      if (yDiff.abs() > 5) return yDiff > 0 ? 1 : -1; // Different lines
      return (a.x - b.x).toInt(); // Same line, sort by x
    });

    // Assign reading order within page
    final orderedElements = <DocumentElement>[];
    for (int i = 0; i < elements.length; i++) {
      final el = elements[i];
      if (el is TextBlock) {
        orderedElements.add(
          DocumentElement.textBlock(
            text: el.text,
            orig: el.orig,
            x: el.x,
            y: el.y,
            width: el.width,
            height: el.height,
            fontSize: el.fontSize,
            fontWeight: el.fontWeight,
            fontStyle: el.fontStyle,
            fontFamily: el.fontFamily,
            color: el.color,
            language: el.language,
            label: el.label,
            contentLayer: el.contentLayer,
            selfRef: el.selfRef,
            readingOrder: i,
          ),
        );
      } else if (el is ImageBlock) {
        orderedElements.add(
          DocumentElement.imageBlock(
            imageBytes: el.imageBytes,
            x: el.x,
            y: el.y,
            width: el.width,
            height: el.height,
            mimeType: el.mimeType,
            altText: el.altText,
            label: el.label,
            contentLayer: el.contentLayer,
            selfRef: el.selfRef,
            readingOrder: i,
          ),
        );
      } else if (el is TableBlock) {
        orderedElements.add(
          DocumentElement.tableBlock(
            rows: el.rows,
            x: el.x,
            y: el.y,
            width: el.width,
            height: el.height,
            cellPositions: el.cellPositions,
            label: el.label,
            contentLayer: el.contentLayer,
            selfRef: el.selfRef,
            readingOrder: i,
          ),
        );
      } else {
        orderedElements.add(el);
      }
    }

    return PageLayout(
      pageNumber: page.pageNumber,
      elements: orderedElements,
      pageWidth: page.pageWidth,
      pageHeight: page.pageHeight,
    );
  }
}

/// Stage 3: Reading Order Detection (cross-page)
/// Determines reading order across multiple pages.
/// Uses spatial heuristics: top-to-bottom, left-to-right (LTR)
/// or right-to-left (RTL).
class ReadingOrderStage extends PipelineStage {
  final String direction;

  ReadingOrderStage({this.direction = 'ltr'});

  @override
  String get name => 'ReadingOrder';

  @override
  Future<PageLayout> process(PageLayout page, PipelineContext context) async {
    // Per-page reading order is already handled by LayoutPostprocessStage.
    // This stage can be extended for cross-page reading order
    // by looking at the context's originalLayout.
    return page;
  }

  /// Process reading order across all pages (called separately).
  Future<DocumentLayout> processDocument(DocumentLayout layout) async {
    int globalOrder = 0;
    final updatedPages = <PageLayout>[];

    for (final page in layout.pages) {
      // Sort elements by position (top-to-bottom, then left-to-right or RTL)
      final sorted = List<DocumentElement>.from(page.elements);
      sorted.sort((a, b) {
        final yDiff = a.y - b.y;
        if (yDiff.abs() > 5) return yDiff > 0 ? 1 : -1;
        if (direction == 'rtl') return (b.x - a.x).toInt(); // RTL
        return (a.x - b.x).toInt(); // LTR
      });

      // Re-assign global reading order
      final reordered = <DocumentElement>[];
      for (final el in sorted) {
        if (el is TextBlock) {
          reordered.add(
            DocumentElement.textBlock(
              text: el.text,
              orig: el.orig,
              x: el.x,
              y: el.y,
              width: el.width,
              height: el.height,
              fontSize: el.fontSize,
              fontWeight: el.fontWeight,
              fontStyle: el.fontStyle,
              fontFamily: el.fontFamily,
              color: el.color,
              language: el.language,
              label: el.label,
              contentLayer: el.contentLayer,
              selfRef: el.selfRef,
              readingOrder: globalOrder++,
            ),
          );
        } else if (el is ImageBlock) {
          reordered.add(
            DocumentElement.imageBlock(
              imageBytes: el.imageBytes,
              x: el.x,
              y: el.y,
              width: el.width,
              height: el.height,
              mimeType: el.mimeType,
              altText: el.altText,
              label: el.label,
              contentLayer: el.contentLayer,
              selfRef: el.selfRef,
              readingOrder: globalOrder++,
            ),
          );
        } else if (el is TableBlock) {
          reordered.add(
            DocumentElement.tableBlock(
              rows: el.rows,
              x: el.x,
              y: el.y,
              width: el.width,
              height: el.height,
              cellPositions: el.cellPositions,
              label: el.label,
              contentLayer: el.contentLayer,
              selfRef: el.selfRef,
              readingOrder: globalOrder++,
            ),
          );
        } else {
          reordered.add(el);
        }
      }

      updatedPages.add(
        PageLayout(
          pageNumber: page.pageNumber,
          elements: reordered,
          pageWidth: page.pageWidth,
          pageHeight: page.pageHeight,
        ),
      );
    }

    return DocumentLayout(
      pages: updatedPages,
      title: layout.title,
      author: layout.author,
      defaultDirection: layout.defaultDirection,
      totalPages: layout.totalPages,
      sourceFormat: layout.sourceFormat,
    );
  }
}

/// Default pipeline with standard stages.
/// Equivalent to Docling's StandardPdfPipeline.
MultiStagePipeline createDefaultPipeline({String direction = 'ltr'}) {
  final pipeline = MultiStagePipeline();
  pipeline.addStage(PagePreprocessingStage());
  pipeline.addStage(ImageClassificationStage());
  pipeline.addStage(LayoutPostprocessStage());
  pipeline.addStage(OcrStage());
  pipeline.addStage(ChartFormulaStage());
  pipeline.addStage(FootnoteStage());
  return pipeline;
}

/// Stage: Layout Analysis
/// Analyzes page layout and classifies regions into different block types.
///
/// This stage:
/// - Groups nearby text blocks into paragraphs
/// - Detects column structures
/// - Identifies headers and footers
/// - Classifies content regions (body, furniture, notes)
class LayoutAnalysisStage extends PipelineStage {
  @override
  String get name => 'LayoutAnalysis';

  @override
  Future<PageLayout> process(PageLayout page, PipelineContext context) async {
    final elements = List<DocumentElement>.from(page.elements);

    // Group nearby text blocks into paragraphs
    final grouped = _groupTextBlocks(elements, page.pageWidth);

    // Classify regions
    final classified = _classifyRegions(grouped, page.pageHeight);

    // Store analysis in context
    context.setState('layoutAnalysis_${page.pageNumber}', classified);

    return PageLayout(
      pageNumber: page.pageNumber,
      elements: classified,
      pageWidth: page.pageWidth,
      pageHeight: page.pageHeight,
    );
  }

  List<DocumentElement> _groupTextBlocks(
    List<DocumentElement> elements,
    double pageWidth,
  ) {
    final result = <DocumentElement>[];
    final textBlocks = elements.whereType<TextBlock>().toList();
    final nonTextElements = elements.where((e) => e is! TextBlock).toList();

    // Sort text blocks by position
    textBlocks.sort((a, b) {
      final yDiff = a.y - b.y;
      if (yDiff.abs() > 5) return yDiff > 0 ? 1 : -1;
      return (a.x - b.x).toInt();
    });

    // Group blocks that are close together vertically
    final groups = <List<TextBlock>>[];
    List<TextBlock>? currentGroup;

    for (final block in textBlocks) {
      if (currentGroup == null) {
        currentGroup = [block];
        groups.add(currentGroup);
      } else {
        final lastBlock = currentGroup.last;
        final verticalGap = block.y - (lastBlock.y + lastBlock.height);

        // If vertical gap is small (< 20% of font size), same paragraph
        if (verticalGap.abs() < lastBlock.fontSize * 0.5) {
          currentGroup.add(block);
        } else {
          currentGroup = [block];
          groups.add(currentGroup);
        }
      }
    }

    // Convert groups back to elements
    for (final group in groups) {
      if (group.length == 1) {
        result.add(group.first);
      } else {
        // Merge group into single text block
        final mergedText = group.map((b) => b.text).join('\n');
        final firstBlock = group.first;

        // Calculate merged bounding box
        double minX = group.first.x;
        double minY = group.first.y;
        double maxX = group.first.x + group.first.width;
        double maxY = group.first.y + group.first.height;

        for (final block in group) {
          if (block.x < minX) minX = block.x;
          if (block.y < minY) minY = block.y;
          if (block.x + block.width > maxX) maxX = block.x + block.width;
          if (block.y + block.height > maxY) maxY = block.y + block.height;
        }

        result.add(
          DocumentElement.textBlock(
            text: mergedText,
            orig: firstBlock.orig,
            x: minX,
            y: minY,
            width: maxX - minX,
            height: maxY - minY,
            fontSize: firstBlock.fontSize,
            fontWeight: firstBlock.fontWeight,
            fontStyle: firstBlock.fontStyle,
            fontFamily: firstBlock.fontFamily,
            color: firstBlock.color,
            language: firstBlock.language,
            label: firstBlock.label,
            contentLayer: firstBlock.contentLayer,
            selfRef: firstBlock.selfRef,
            readingOrder: firstBlock.readingOrder,
          ),
        );
      }
    }

    // Add back non-text elements
    result.addAll(nonTextElements);

    return result;
  }

  List<DocumentElement> _classifyRegions(
    List<DocumentElement> elements,
    double pageHeight,
  ) {
    return elements.map((element) {
      if (element is! TextBlock) return element;

      // Classify based on position
      final relativeY = element.y / pageHeight;

      // Header (top 10% of page)
      if (relativeY < 0.1 && element.height < 50) {
        return DocumentElement.textBlock(
          text: element.text,
          orig: element.orig,
          x: element.x,
          y: element.y,
          width: element.width,
          height: element.height,
          fontSize: element.fontSize,
          fontWeight: element.fontWeight,
          fontStyle: element.fontStyle,
          fontFamily: element.fontFamily,
          color: element.color,
          language: element.language,
          label: DocItemLabel.pageHeader,
          contentLayer: ContentLayer.furniture,
          selfRef: element.selfRef,
          readingOrder: element.readingOrder,
        );
      }

      // Footer (bottom 10% of page)
      if (relativeY > 0.9 && element.height < 50) {
        return DocumentElement.textBlock(
          text: element.text,
          orig: element.orig,
          x: element.x,
          y: element.y,
          width: element.width,
          height: element.height,
          fontSize: element.fontSize,
          fontWeight: element.fontWeight,
          fontStyle: element.fontStyle,
          fontFamily: element.fontFamily,
          color: element.color,
          language: element.language,
          label: DocItemLabel.pageFooter,
          contentLayer: ContentLayer.furniture,
          selfRef: element.selfRef,
          readingOrder: element.readingOrder,
        );
      }

      // Large font = title or section header
      if (element.fontSize > 20) {
        return DocumentElement.textBlock(
          text: element.text,
          orig: element.orig,
          x: element.x,
          y: element.y,
          width: element.width,
          height: element.height,
          fontSize: element.fontSize,
          fontWeight: element.fontWeight,
          fontStyle: element.fontStyle,
          fontFamily: element.fontFamily,
          color: element.color,
          language: element.language,
          label: DocItemLabel.sectionHeader,
          contentLayer: ContentLayer.body,
          selfRef: element.selfRef,
          readingOrder: element.readingOrder,
        );
      }

      return element;
    }).toList();
  }
}

/// Simplified pipeline without OCR (for non-scanned documents).
MultiStagePipeline createSimplePipeline({String direction = 'ltr'}) {
  final pipeline = MultiStagePipeline();
  pipeline.addStage(PagePreprocessingStage());
  pipeline.addStage(ImageClassificationStage());
  pipeline.addStage(LayoutPostprocessStage());
  return pipeline;
}
