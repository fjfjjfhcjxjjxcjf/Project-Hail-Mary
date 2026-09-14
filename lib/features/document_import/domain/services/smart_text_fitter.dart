import 'dart:math' as math;

/// Result of fitting text into an available space.
class TextFitResult {
  final String text;
  final List<String> lines;
  final double fontSize;
  final bool fits;

  const TextFitResult({
    required this.text,
    required this.lines,
    required this.fontSize,
    required this.fits,
  });
}

/// Smart text fitting for balloon rendering (spec §14-16, Volume V).
///
/// - Language-aware line breaking (spaces for Latin, per-char for CJK).
/// - Auto font sizing: shrink until it fits, but never below minimum.
/// - Overflow detection: returns whether text actually fits.
///
/// Pure Dart — unit-testable.
class SmartTextFitter {
  /// Average character width as a fraction of font size.
  static const double _charWidthRatio = 0.6;

  /// Average line height as a fraction of font size.
  static const double _lineHeightRatio = 1.2;

  /// Estimate pixel width of [text] at [fontSize].
  static double estimateWidth(String text, double fontSize) {
    // CJK/wide chars are ~1.0×; Latin ~0.55×; spaces ~0.35×.
    double total = 0;
    for (final rune in text.runes) {
      final char = String.fromCharCode(rune);
      if (RegExp(r'[\u4E00-\u9FFF\u3040-\u30FF\uAC00-\uD7AF]').hasMatch(char)) {
        total += fontSize; // Wide glyph
      } else if (char == ' ') {
        total += fontSize * 0.35;
      } else {
        total += fontSize * 0.55;
      }
    }
    return total;
  }

  /// Break text into lines that fit [maxWidth] at [fontSize].
  /// Language-aware: CJK breaks anywhere; Latin breaks at spaces.
  static List<String> wrapText(
    String text, {
    required double maxWidth,
    required double fontSize,
  }) {
    if (text.isEmpty) return const [];

    // Pre-split by explicit newlines.
    final paragraphs = text.split('\n');
    final lines = <String>[];

    for (final paragraph in paragraphs) {
      final trimmed = paragraph.trim();
      if (trimmed.isEmpty) {
        lines.add('');
        continue;
      }

      // Check if it's CJK-heavy (per-char breaking).
      final cjkCount = trimmed.runes
          .where(
            (r) =>
                RegExp(r'[\u4E00-\u9FFF\u3040-\u30FF\uAC00-\uD7AF]')
                    .hasMatch(String.fromCharCode(r)),
          )
          .length;
      final isCjk = cjkCount > trimmed.runes.length * 0.5;

      if (isCjk) {
        lines.addAll(_wrapCjk(trimmed, maxWidth, fontSize));
      } else {
        lines.addAll(_wrapLatin(trimmed, maxWidth, fontSize));
      }
    }

    return lines;
  }

  static List<String> _wrapCjk(String text, double maxWidth, double fontSize) {
    final lines = <String>[];
    String current = '';
    for (final rune in text.runes) {
      final char = String.fromCharCode(rune);
      final test = current + char;
      if (estimateWidth(test, fontSize) <= maxWidth || current.isEmpty) {
        current = test;
      } else {
        lines.add(current);
        current = char;
      }
    }
    if (current.isNotEmpty) lines.add(current);
    return lines;
  }

  static List<String> _wrapLatin(
    String text,
    double maxWidth,
    double fontSize,
  ) {
    final words = text.split(RegExp(r'\s+'));
    final lines = <String>[];
    String current = '';
    for (final word in words) {
      final test = current.isEmpty ? word : '$current $word';
      if (estimateWidth(test, fontSize) <= maxWidth) {
        current = test;
      } else {
        if (current.isNotEmpty) lines.add(current);
        // Very long single word: hard-break.
        if (estimateWidth(word, fontSize) > maxWidth) {
          lines.addAll(_hardBreak(word, maxWidth, fontSize));
          current = '';
        } else {
          current = word;
        }
      }
    }
    if (current.isNotEmpty) lines.add(current);
    return lines;
  }

  static List<String> _hardBreak(
    String word,
    double maxWidth,
    double fontSize,
  ) {
    final lines = <String>[];
    String current = '';
    for (final rune in word.runes) {
      final char = String.fromCharCode(rune);
      if (estimateWidth(current + char, fontSize) <= maxWidth) {
        current += char;
      } else {
        lines.add(current);
        current = char;
      }
    }
    if (current.isNotEmpty) lines.add(current);
    return lines;
  }

  /// Find the largest font size that fits [text] in [maxWidth]x[maxHeight].
  /// [minFontSize] and [maxFontSize] bound the search.
  static double fitFontSize({
    required String text,
    required double maxWidth,
    required double maxHeight,
    double minFontSize = 8.0,
    double maxFontSize = 48.0,
  }) {
    if (text.isEmpty) return maxFontSize;
    if (maxWidth <= 0 || maxHeight <= 0) return minFontSize;

    double best = minFontSize;
    for (double size = maxFontSize; size >= minFontSize; size -= 0.5) {
      final lines = wrapText(text, maxWidth: maxWidth, fontSize: size);
      final totalHeight = lines.length * size * _lineHeightRatio;
      final maxLineWidth = lines.fold<double>(
        0,
        (m, l) => math.max(m, estimateWidth(l, size)),
      );
      if (maxLineWidth <= maxWidth && totalHeight <= maxHeight) {
        best = size;
        break;
      }
    }
    return best;
  }

  /// Full fit: choose font size, wrap, and report whether it fits.
  static TextFitResult fit({
    required String text,
    required double maxWidth,
    required double maxHeight,
    double minFontSize = 8.0,
    double maxFontSize = 48.0,
    double padding = 0.0,
  }) {
    final availableWidth = math.max(1.0, maxWidth - padding * 2);
    final availableHeight = math.max(1.0, maxHeight - padding * 2);

    if (text.isEmpty) {
      return TextFitResult(
        text: text,
        lines: const [],
        fontSize: maxFontSize,
        fits: true,
      );
    }

    final size = fitFontSize(
      text: text,
      maxWidth: availableWidth,
      maxHeight: availableHeight,
      minFontSize: minFontSize,
      maxFontSize: maxFontSize,
    );
    final lines = wrapText(text, maxWidth: availableWidth, fontSize: size);
    final totalHeight = lines.length * size * _lineHeightRatio;
    final maxLineWidth = lines.fold<double>(
      0,
      (m, l) => math.max(m, estimateWidth(l, size)),
    );

    return TextFitResult(
      text: text,
      lines: lines,
      fontSize: size,
      fits:
          maxLineWidth <= availableWidth + 0.5 &&
          totalHeight <= availableHeight + 0.5,
    );
  }
}
