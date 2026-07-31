import '../entities/document_element.dart';
import 'pipeline_stages.dart';

/// Chart & Formula Detection Stage.
/// Detects charts, diagrams, and mathematical formulas in document elements.
/// Uses heuristic analysis for pattern matching.
class ChartFormulaStage extends PipelineStage {
  @override
  String get name => 'Chart/Formula Detection';

  @override
  Future<PageLayout> process(PageLayout page, PipelineContext context) async {
    final elements = <DocumentElement>[];

    for (final element in page.elements) {
      if (element is TextBlock) {
        // Check for mathematical formulas
        final detectedType = _detectFormulaOrChart(element);
        if (detectedType != null) {
          elements.add(element.copyWith(
            label: detectedType,
          ));
        } else {
          elements.add(element);
        }
      } else if (element is ImageBlock) {
        // Check for chart/diagram images
        final isChart = _detectChartImage(element);
        if (isChart) {
          elements.add(element.copyWith(
            label: DocItemLabel.picture,
          ));
        } else {
          elements.add(element);
        }
      } else {
        elements.add(element);
      }
    }

    return page.copyWith(elements: elements);
  }

  /// Detect if a text block contains a mathematical formula.
  DocItemLabel? _detectFormulaOrChart(TextBlock element) {
    final text = element.text.trim();

    // Formula patterns
    final formulaPatterns = [
      // Basic math operators
      RegExp(r'[=+\-*/^∫∑∏√∞≈≠≤≥±×÷]'),
      // Greek letters
      RegExp(r'[αβγδεζηθικλμνξπρστυφχψω]'),
      // Subscript/superscript notation
      RegExp(r'[_^]\{[^}]+\}'),
      // Fraction notation
      RegExp(r'\\frac|\\dfrac|\\tfrac'),
      // Integral/sum notation
      RegExp(r'\\int|\\sum|\\prod|\\lim'),
      // Matrix notation
      RegExp(r'\\begin\{matrix\}|\\begin\{pmatrix\}|\\begin{bmatrix\}'),
      // Equation numbering
      RegExp(r'\(\d+\.\d+\)|\[\d+\]'),
    ];

    // Check for formula indicators
    int formulaScore = 0;
    for (final pattern in formulaPatterns) {
      if (pattern.hasMatch(text)) formulaScore++;
    }

    // High density of math symbols = formula
    if (formulaScore >= 2) {
      return DocItemLabel.text; // Keep as text but mark for special handling
    }

    // Check for chart/data patterns
    final chartPatterns = [
      // Percentage values
      RegExp(r'\d+\.?\d*\s*%'),
      // Data table-like patterns
      RegExp(r'\d+\s*[|,]\s*\d+'),
      // Axis labels
      RegExp(r'(x|y|z)\s*axis|horizontal|vertical'),
      // Chart keywords
      RegExp(r'(chart|graph|figure|diagram|plot|table|data)', caseSensitive: false),
    ];

    int chartScore = 0;
    for (final pattern in chartPatterns) {
      if (pattern.hasMatch(text)) chartScore++;
    }

    if (chartScore >= 2) {
      return DocItemLabel.picture; // Mark as image-like content
    }

    return null; // No special detection
  }

  /// Detect if an image is likely a chart or diagram.
  bool _detectChartImage(ImageBlock element) {
    // Charts typically have:
    // 1. Large dimensions
    // 2. Specific aspect ratios (16:9, 4:3, etc.)
    // 3. Empty alt text or placeholder

    final aspectRatio = element.width / (element.height > 0 ? element.height : 1);

    // Common chart aspect ratios
    final isChartRatio = aspectRatio > 1.2 && aspectRatio < 2.0;

    // Large images are more likely charts
    final isLargeImage = element.width > 300 || element.height > 200;

    // Empty alt text suggests auto-generated image
    final hasEmptyAlt = element.altText.isEmpty;

    return isChartRatio && isLargeImage && hasEmptyAlt;
  }
}

/// Extension for copyWith on DocumentElement subtypes.
extension _DocumentElementCopy on DocumentElement {
  DocumentElement copyWith({DocItemLabel? label}) {
    if (this is TextBlock) {
      final t = this as TextBlock;
      return DocumentElement.textBlock(
        text: t.text,
        orig: t.orig,
        x: t.x,
        y: t.y,
        width: t.width,
        height: t.height,
        fontSize: t.fontSize,
        fontWeight: t.fontWeight,
        fontStyle: t.fontStyle,
        fontFamily: t.fontFamily,
        label: label ?? t.label,
        contentLayer: t.contentLayer,
        selfRef: t.selfRef,
        readingOrder: t.readingOrder,
      );
    } else if (this is ImageBlock) {
      final img = this as ImageBlock;
      return DocumentElement.imageBlock(
        imageBytes: img.imageBytes,
        x: img.x,
        y: img.y,
        width: img.width,
        height: img.height,
        mimeType: img.mimeType,
        altText: img.altText,
        label: label ?? (img.label as DocItemLabel? ?? DocItemLabel.text), // Default to text if null
        contentLayer: img.contentLayer,
        selfRef: img.selfRef,
        readingOrder: img.readingOrder,
      );
    }
    return this;
  }
}

int max(int a, int b) => a > b ? a : b;
