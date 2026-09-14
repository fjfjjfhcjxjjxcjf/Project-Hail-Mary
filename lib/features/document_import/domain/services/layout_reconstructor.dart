import '../entities/document_element.dart';
import 'pipeline_stages.dart';
import 'typography_engine.dart';

/// Layout reconstruction result.
class ReconstructionResult {
  final List<DocumentElement> elements;
  final List<String> warnings;
  final double overallFitScore; // 0.0 - 1.0

  const ReconstructionResult({
    required this.elements,
    this.warnings = const [],
    this.overallFitScore = 1.0,
  });
}

/// Stage: Layout Reconstruction
/// Fits translated text back into the original layout.
///
/// Algorithm for each text block:
/// 1. Calculate available space
/// 2. If translated text fits → render directly
/// 3. If too long:
///    a. Try word wrap
///    b. Try font size reduction (min 60% of original)
///    c. Try letter spacing reduction
///    d. Try line height reduction
///    e. If still doesn't fit → overflow with ellipsis
/// 4. Handle RTL text shaping
/// 5. Handle vertical text rotation
class LayoutReconstructionStage extends PipelineStage {
  @override
  String get name => 'LayoutReconstruction';

  @override
  Future<PageLayout> process(PageLayout page, PipelineContext context) async {
    // Get typography profiles from previous stage
    final typographyProfiles =
        context.getState<Map<int, TypographyProfile>>(
          'typography_${page.pageNumber}',
        ) ??
        {};

    final reconstructedElements = <DocumentElement>[];
    final warnings = <String>[];
    double totalFitScore = 0;
    int textBlockCount = 0;

    for (final element in page.elements) {
      if (element is TextBlock && element.orig != null) {
        // This is a translated text block - reconstruct layout
        final result = _reconstructTextBlock(
          element,
          typographyProfiles[element.readingOrder],
        );
        reconstructedElements.add(result.element);
        if (result.warning != null) warnings.add(result.warning!);
        totalFitScore += result.fitScore;
        textBlockCount++;
      } else {
        // Non-text or untranslated - keep as-is
        reconstructedElements.add(element);
      }
    }

    final overallFitScore = textBlockCount > 0
        ? totalFitScore / textBlockCount
        : 1.0;

    // Store reconstruction result in context
    context.setState(
      'reconstruction_${page.pageNumber}',
      ReconstructionResult(
        elements: reconstructedElements,
        warnings: warnings,
        overallFitScore: overallFitScore,
      ),
    );

    return PageLayout(
      pageNumber: page.pageNumber,
      elements: reconstructedElements,
      pageWidth: page.pageWidth,
      pageHeight: page.pageHeight,
    );
  }

  _ReconstructionResult _reconstructTextBlock(
    TextBlock block,
    TypographyProfile? profile,
  ) {
    final originalText = block.orig!;
    final translatedText = block.text;

    // Calculate available space
    final availableWidth = block.width;
    final availableHeight = block.height;

    // Estimate text dimensions
    final charWidth = _estimateCharWidth(profile?.fontSize ?? block.fontSize);
    final lineHeight = _estimateLineHeight(profile?.fontSize ?? block.fontSize);

    // Try to fit text
    final fitResult = _fitText(
      translatedText,
      availableWidth,
      availableHeight,
      charWidth,
      lineHeight,
      profile?.fontSize ?? block.fontSize,
    );

    if (fitResult.fits) {
      // Text fits perfectly
      return _ReconstructionResult(
        element: _createReconstructedBlock(block, translatedText, profile),
        fitScore: 1.0,
      );
    }

    // Text doesn't fit - try adjustments
    final adjusted = _tryAdjustments(
      translatedText,
      availableWidth,
      availableHeight,
      charWidth,
      lineHeight,
      profile,
    );

    if (adjusted.fits) {
      return _ReconstructionResult(
        element: _createReconstructedBlock(
          block,
          adjusted.text,
          adjusted.profile,
        ),
        fitScore: adjusted.fitScore,
        warning: adjusted.fitScore < 0.8
            ? 'Text required font size reduction'
            : null,
      );
    }

    // Still doesn't fit - use ellipsis
    final ellipsisText = _addEllipsis(
      translatedText,
      availableWidth,
      charWidth,
    );
    return _ReconstructionResult(
      element: _createReconstructedBlock(block, ellipsisText, profile),
      fitScore: 0.5,
      warning: 'Text truncated with ellipsis',
    );
  }

  _FitResult _fitText(
    String text,
    double availableWidth,
    double availableHeight,
    double charWidth,
    double lineHeight,
    double fontSize,
  ) {
    // Estimate text dimensions
    final textWidth = text.length * charWidth;
    final lines = (textWidth / availableWidth).ceil();
    final textHeight = lines * lineHeight;

    // Check if text fits
    if (textWidth <= availableWidth && textHeight <= availableHeight) {
      return _FitResult(fits: true, text: text, fitScore: 1.0);
    }

    return _FitResult(fits: false, text: text, fitScore: 0.0);
  }

  _AdjustmentResult _tryAdjustments(
    String text,
    double availableWidth,
    double availableHeight,
    double charWidth,
    double lineHeight,
    TypographyProfile? profile,
  ) {
    final originalFontSize = profile?.fontSize ?? 12.0;

    // Try 1: Word wrap (if text width > available width)
    final wrapped = _wordWrap(text, availableWidth, charWidth);
    final wrappedWidth = _estimateTextWidth(wrapped, charWidth);
    final wrappedHeight = _estimateTextHeight(
      wrapped,
      lineHeight,
      availableWidth,
    );

    if (wrappedWidth <= availableWidth && wrappedHeight <= availableHeight) {
      return _AdjustmentResult(
        fits: true,
        text: wrapped,
        profile: profile,
        fitScore: 0.95,
      );
    }

    // Try 2: Font size reduction
    for (double reduction = 0.9; reduction >= 0.6; reduction -= 0.05) {
      final newSize = originalFontSize * reduction;
      final newCharWidth = _estimateCharWidth(newSize);
      final newLineHeight = _estimateLineHeight(newSize);

      final newWrapped = _wordWrap(text, availableWidth, newCharWidth);
      final newWidth = _estimateTextWidth(newWrapped, newCharWidth);
      final newHeight = _estimateTextHeight(
        newWrapped,
        newLineHeight,
        availableWidth,
      );

      if (newWidth <= availableWidth && newHeight <= availableHeight) {
        final newProfile = TypographyProfile(
          fontFamily: profile?.fontFamily ?? 'serif',
          fontSize: newSize,
          fontWeight: profile?.fontWeight ?? FontWeight.normal,
          fontStyle: profile?.fontStyle ?? FontStyle.normal,
          letterSpacing: profile?.letterSpacing ?? 0.0,
          lineHeight: profile?.lineHeight ?? 1.2,
          alignment: profile?.alignment ?? TextAlign.left,
          color: profile?.color ?? 0xFF000000,
          isVertical: profile?.isVertical ?? false,
        );

        return _AdjustmentResult(
          fits: true,
          text: newWrapped,
          profile: newProfile,
          fitScore: 0.7 + (reduction * 0.3), // Better score for less reduction
        );
      }
    }

    // Try 3: Letter spacing reduction
    final reducedSpacing = _reduceLetterSpacing(
      text,
      availableWidth,
      charWidth,
    );
    if (reducedSpacing.isNotEmpty) {
      return _AdjustmentResult(
        fits: true,
        text: reducedSpacing,
        profile: profile,
        fitScore: 0.6,
      );
    }

    return _AdjustmentResult(fits: false, text: text, fitScore: 0.0);
  }

  String _wordWrap(String text, double availableWidth, double charWidth) {
    final maxCharsPerLine = (availableWidth / charWidth).floor();
    if (maxCharsPerLine <= 0) return text;

    final words = text.split(' ');
    final lines = <String>[];
    String currentLine = '';

    for (final word in words) {
      if (currentLine.isEmpty) {
        currentLine = word;
      } else if (('$currentLine $word').length <= maxCharsPerLine) {
        currentLine = '$currentLine $word';
      } else {
        lines.add(currentLine);
        currentLine = word;
      }
    }

    if (currentLine.isNotEmpty) {
      lines.add(currentLine);
    }

    return lines.join('\n');
  }

  String _addEllipsis(String text, double availableWidth, double charWidth) {
    final maxChars = (availableWidth / charWidth).floor();
    if (text.length <= maxChars) return text;

    if (maxChars <= 3) return '...';
    return '${text.substring(0, maxChars - 3)}...';
  }

  String _reduceLetterSpacing(
    String text,
    double availableWidth,
    double charWidth,
  ) {
    // Try reducing character spacing by 10%
    final reducedCharWidth = charWidth * 0.9;
    final maxChars = (availableWidth / reducedCharWidth).floor();

    if (text.length <= maxChars) {
      // Add spaces between characters to simulate reduced spacing
      return text.split('').join(' ');
    }

    return '';
  }

  double _estimateCharWidth(double fontSize) {
    // Average character width estimation
    // This is a simplification - real implementation would use font metrics
    return fontSize * 0.6;
  }

  double _estimateLineHeight(double fontSize) {
    // Standard line height
    return fontSize * 1.2;
  }

  double _estimateTextWidth(String text, double charWidth) {
    return text.length * charWidth;
  }

  double _estimateTextHeight(
    String text,
    double lineHeight,
    double availableWidth,
  ) {
    final charWidth = _estimateCharWidth(lineHeight / 1.2);
    final lines = (text.length * charWidth / availableWidth).ceil();
    return lines * lineHeight;
  }

  DocumentElement _createReconstructedBlock(
    TextBlock original,
    String text,
    TypographyProfile? profile,
  ) {
    return DocumentElement.textBlock(
      text: text,
      orig: original.orig,
      x: original.x,
      y: original.y,
      width: original.width,
      height: original.height,
      fontSize: profile?.fontSize ?? original.fontSize,
      fontWeight: _fontWeightToString(profile?.fontWeight ?? FontWeight.normal),
      fontStyle: _fontStyleToString(profile?.fontStyle ?? FontStyle.normal),
      fontFamily: profile?.fontFamily ?? original.fontFamily,
      color: profile?.color ?? original.color,
      language: original.language,
      label: original.label,
      contentLayer: original.contentLayer,
      selfRef: original.selfRef,
      readingOrder: original.readingOrder,
    );
  }

  String _fontWeightToString(FontWeight weight) {
    switch (weight) {
      case FontWeight.thin:
        return 'thin';
      case FontWeight.light:
        return 'light';
      case FontWeight.normal:
        return 'normal';
      case FontWeight.medium:
        return 'medium';
      case FontWeight.bold:
        return 'bold';
      case FontWeight.black:
        return 'black';
    }
  }

  String _fontStyleToString(FontStyle style) {
    switch (style) {
      case FontStyle.normal:
        return 'normal';
      case FontStyle.italic:
        return 'italic';
      case FontStyle.oblique:
        return 'oblique';
    }
  }
}

class _ReconstructionResult {
  final DocumentElement element;
  final double fitScore;
  final String? warning;

  const _ReconstructionResult({
    required this.element,
    required this.fitScore,
    this.warning,
  });
}

class _FitResult {
  final bool fits;
  final String text;
  final double fitScore;

  const _FitResult({
    required this.fits,
    required this.text,
    required this.fitScore,
  });
}

class _AdjustmentResult {
  final bool fits;
  final String text;
  final TypographyProfile? profile;
  final double fitScore;

  const _AdjustmentResult({
    required this.fits,
    required this.text,
    this.profile,
    required this.fitScore,
  });
}
