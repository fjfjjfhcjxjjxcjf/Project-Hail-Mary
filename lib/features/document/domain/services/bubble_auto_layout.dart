import 'package:logger/logger.dart';
import '../entities/document_block.dart';

/// Bubble Auto Layout for manga/comics.
/// Automatically fits translated text inside speech bubbles.
class BubbleAutoLayout {
  final Logger _logger = Logger(printer: PrettyPrinter(methodCount: 0));

  /// Result of bubble layout calculation.
  class BubbleLayoutResult {
    final double fontSize;
    final double lineHeight;
    final List<String> lines;
    final bool fits;

    const BubbleLayoutResult({
      required this.fontSize,
      required this.lineHeight,
      required this.lines,
      required this.fits,
    });
  }

  /// Calculate optimal text layout for a speech bubble.
  BubbleLayoutResult calculateBubbleLayout({
    required String text,
    required double bubbleWidth,
    required double bubbleHeight,
    String fontFamily = 'Noto Sans',
    double minFontSize = 6.0,
    double maxFontSize = 24.0,
    double padding = 8.0,
  }) {
    final usableWidth = bubbleWidth - padding * 2;
    final usableHeight = bubbleHeight - padding * 2;

    // Binary search for optimal font size
    double bestFontSize = minFontSize;
    List<String> bestLines = [];

    double low = minFontSize;
    double high = maxFontSize;

    while (high - low > 0.5) {
      final mid = (low + high) / 2;
      final lineHeight = mid * 1.3;
      final lines = _wrapText(text, usableWidth, mid);
      final totalHeight = lines.length * lineHeight;

      if (totalHeight <= usableHeight && lines.isNotEmpty) {
        bestFontSize = mid;
        bestLines = lines;
        low = mid;
      } else {
        high = mid;
      }
    }

    // Final check
    final finalLines = bestLines.isNotEmpty ? bestLines : _wrapText(text, usableWidth, bestFontSize);
    final finalHeight = finalLines.length * (bestFontSize * 1.3);
    final fits = finalHeight <= usableHeight;

    return BubbleLayoutResult(
      fontSize: bestFontSize,
      lineHeight: bestFontSize * 1.3,
      lines: finalLines,
      fits: fits,
    );
  }

  /// Wrap text to fit within a given width.
  List<String> _wrapText(String text, double maxWidth, double fontSize) {
    final charWidth = fontSize * 0.6; // Approximate character width
    final maxCharsPerLine = (maxWidth / charWidth).floor();

    if (maxCharsPerLine <= 0) return [text];

    final words = text.split(RegExp(r'\s+'));
    final lines = <String>[];
    String currentLine = '';

    for (final word in words) {
      if (currentLine.isEmpty) {
        currentLine = word;
      } else if ((currentLine.length + 1 + word.length) <= maxCharsPerLine) {
        currentLine = '$currentLine $word';
      } else {
        lines.add(currentLine);
        currentLine = word;
      }
    }

    if (currentLine.isNotEmpty) {
      lines.add(currentLine);
    }

    return lines.isEmpty ? [text] : lines;
  }

  /// Adjust line spacing for better readability.
  double adjustLineSpacing({
    required int lineCount,
    required double availableHeight,
    double minSpacing = 1.2,
    double maxSpacing = 2.0,
  }) {
    if (lineCount <= 1) return minSpacing;

    final idealSpacing = availableHeight / lineCount;
    return idealSpacing.clamp(minSpacing, maxSpacing);
  }

  /// Center text lines within a bubble.
  List<double> calculateLineOffsets({
    required List<String> lines,
    required double bubbleHeight,
    required double lineHeight,
    required double padding,
  }) {
    final totalTextHeight = lines.length * lineHeight;
    final startY = (bubbleHeight - totalTextHeight) / 2;

    return lines.asMap().entries.map((entry) {
      return startY + entry.key * lineHeight;
    }).toList();
  }

  /// Process a speech bubble block and update its metadata.
  DocumentBlock processBubble(DocumentBlock block) {
    if (block.boundingBox == null) return block;
    if (block.translatedText == null || block.translatedText!.isEmpty) return block;

    final result = calculateBubbleLayout(
      text: block.translatedText!,
      bubbleWidth: block.boundingBox!.width,
      bubbleHeight: block.boundingBox!.height,
    );

    final metadata = Map<String, String>.from(block.metadata);
    metadata['bubbleFontSize'] = result.fontSize.toStringAsFixed(1);
    metadata['bubbleLineHeight'] = result.lineHeight.toStringAsFixed(1);
    metadata['bubbleLines'] = result.lines.length.toString();
    metadata['bubbleFits'] = result.fits.toString();
    metadata['bubbleWrappedText'] = result.lines.join('\n');

    return block.copyWith(metadata: metadata);
  }

  /// Process all bubble blocks in a list.
  List<DocumentBlock> processAllBubbles(List<DocumentBlock> blocks) {
    return blocks.map((block) {
      if (block.type == BlockType.speechBubble || block.metadata['regionType'] == 'speechBubble') {
        return processBubble(block);
      }
      return block;
    }).toList();
  }
}
