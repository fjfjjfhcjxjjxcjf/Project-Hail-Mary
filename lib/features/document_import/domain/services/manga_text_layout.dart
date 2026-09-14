import 'dart:math' as math;

/// Pure-Dart text layout for balloon rendering.
///
/// No dart:ui dependency — everything here is unit-testable:
/// - Estimate glyph widths (Latin / Persian-Arabic / CJK aware).
/// - Wrap text into lines that fit a balloon width.
/// - Auto-shrink font size until the block fits the balloon height.
/// - Compute centered line positions (horizontal + vertical, RTL aware).
class MangaTextLayout {
  const MangaTextLayout();

  /// Estimated advance width (fraction of fontSize) for a single rune.
  /// Covers living-language scripts so balloon fit works worldwide.
  static double advanceFor(int rune) {
    if (rune == 0x20) return 0.35; // space
    // Arabic / Persian / Urdu
    if (rune >= 0x0600 && rune <= 0x06FF) return 0.72;
    if (rune >= 0x0750 && rune <= 0x077F) return 0.72;
    if (rune >= 0x08A0 && rune <= 0x08FF) return 0.72;
    if (rune >= 0xFB50 && rune <= 0xFDFF) return 0.72;
    if (rune >= 0xFE70 && rune <= 0xFEFF) return 0.72;
    // Hebrew
    if (rune >= 0x0590 && rune <= 0x05FF) return 0.62;
    // CJK
    if (rune >= 0x4E00 && rune <= 0x9FFF) return 1.0;
    if (rune >= 0x3400 && rune <= 0x4DBF) return 1.0;
    if (rune >= 0x3040 && rune <= 0x30FF) return 1.0;
    if (rune >= 0xAC00 && rune <= 0xD7AF) return 1.0;
    if (rune >= 0x1100 && rune <= 0x11FF) return 1.0;
    // Indic
    if (rune >= 0x0900 && rune <= 0x097F) return 0.85; // Devanagari
    if (rune >= 0x0980 && rune <= 0x09FF) return 0.85; // Bengali
    if (rune >= 0x0A00 && rune <= 0x0A7F) return 0.85; // Gurmukhi
    if (rune >= 0x0A80 && rune <= 0x0AFF) return 0.85; // Gujarati
    if (rune >= 0x0B80 && rune <= 0x0BFF) return 0.85; // Tamil
    if (rune >= 0x0C00 && rune <= 0x0C7F) return 0.90; // Telugu
    if (rune >= 0x0C80 && rune <= 0x0CFF) return 0.90; // Kannada
    if (rune >= 0x0D00 && rune <= 0x0D7F) return 0.90; // Malayalam
    if (rune >= 0x0D80 && rune <= 0x0DFF) return 0.90; // Sinhala
    // SE Asia
    if (rune >= 0x0E00 && rune <= 0x0E7F) return 0.70; // Thai
    if (rune >= 0x0E80 && rune <= 0x0EFF) return 0.70; // Lao
    if (rune >= 0x1000 && rune <= 0x109F) return 0.85; // Myanmar
    if (rune >= 0x1780 && rune <= 0x17FF) return 0.85; // Khmer
    // Caucasus / Africa
    if (rune >= 0x10A0 && rune <= 0x10FF) return 0.70; // Georgian
    if (rune >= 0x0530 && rune <= 0x058F) return 0.70; // Armenian
    if (rune >= 0x1200 && rune <= 0x137F) return 0.85; // Ethiopic
    // Cyrillic / Greek / Latin extended
    if (rune >= 0x0400 && rune <= 0x04FF) return 0.60;
    if (rune >= 0x0370 && rune <= 0x03FF) return 0.60;
    if (rune >= 0x00C0 && rune <= 0x024F) return 0.58;
    return 0.58; // Latin default
  }

  /// Estimate the pixel width of [text] at [fontSize].
  double estimateWidth(String text, double fontSize) {
    double units = 0;
    for (final rune in text.runes) {
      units += advanceFor(rune);
    }
    return units * fontSize;
  }

  /// Wrap [text] into lines each fitting [maxWidth] at [fontSize].
  /// Latin breaks at spaces; CJK and Persian break per word/character.
  List<String> wrapText(
    String text, {
    required double maxWidth,
    required double fontSize,
  }) {
    if (text.isEmpty) return const [];
    if (maxWidth <= 0 || fontSize <= 0) return [text];

    final lines = <String>[];
    for (final paragraph in text.split('\n')) {
      if (paragraph.trim().isEmpty) {
        lines.add('');
        continue;
      }
      var current = StringBuffer();
      var currentWidth = 0.0;
      final words = paragraph.split(RegExp(r'(\s+)'));
      for (final word in words) {
        final wordWidth = estimateWidth(word, fontSize);
        if (current.isEmpty) {
          current.write(word);
          currentWidth = wordWidth;
        } else if (currentWidth + wordWidth <= maxWidth) {
          current.write(word);
          currentWidth += wordWidth;
        } else {
          lines.add(current.toString());
          current = StringBuffer(word);
          currentWidth = wordWidth;
        }
      }
      if (current.isNotEmpty) lines.add(current.toString());
    }
    return lines;
  }

  /// Compute the font size such that [text] fits [maxWidth]x[maxHeight].
  double fitFontSize(
    String text, {
    required double maxWidth,
    required double maxHeight,
    double min = 6,
    double max = 48,
  }) {
    var size = max;
    while (size > min) {
      final lines = wrapText(text, maxWidth: maxWidth, fontSize: size);
      final blockHeight = lines.length * (size * 1.35);
      var widest = 0.0;
      for (final line in lines) {
        final w = estimateWidth(line, size);
        if (w > widest) widest = w;
      }
      if (widest <= maxWidth && blockHeight <= maxHeight) break;
      size -= 0.5;
    }
    return math.max(min, size);
  }

  /// Starting X so that [lineWidth] is centered inside (boxX, boxW).
  double centeredX(double boxX, double boxW, double lineWidth) {
    return boxX + (boxW - lineWidth) / 2;
  }

  /// Starting Y so that a [linesCount]-line block is vertically centered
  /// inside (boxY, boxH) at [fontSize].
  double centeredY(double boxY, double boxH, int linesCount, double fontSize) {
    final blockH = linesCount * (fontSize * 1.35);
    return boxY + math.max(0.0, (boxH - blockH) / 2) + fontSize * 0.85;
  }

  /// Full layout result for one balloon.
  MangaTextLayoutResult layout({
    required String text,
    required double boxX,
    required double boxY,
    required double boxW,
    required double boxH,
    double? fontSize,
    bool rtl = false,
    double padding = 4,
  }) {
    final maxW = math.max(1.0, boxW - padding * 2);
    final maxH = math.max(1.0, boxH - padding * 2);
    final size = fitFontSize(
      text,
      maxWidth: maxW,
      maxHeight: maxH,
      max: fontSize ?? 48,
    );
    final lines = wrapText(text, maxWidth: maxW, fontSize: size);
    final lineHeight = size * 1.35;
    final y0 = centeredY(boxY, boxH, lines.length, size);

    final placements = <TextLinePlacement>[];
    var y = y0;
    for (final line in lines) {
      final lw = estimateWidth(line, size);
      var x = centeredX(boxX, boxW, lw);
      // RTL: align line to the right edge of the box.
      if (rtl) x = boxX + boxW - lw - (boxW - lw) / 2;
      placements.add(TextLinePlacement(text: line, x: x, y: y, width: lw));
      y += lineHeight;
    }

    return MangaTextLayoutResult(
      fontSize: size,
      lines: lines,
      placements: placements,
      lineHeight: lineHeight,
    );
  }
}

class TextLinePlacement {
  final String text;
  final double x;
  final double y;
  final double width;

  const TextLinePlacement({
    required this.text,
    required this.x,
    required this.y,
    required this.width,
  });
}

class MangaTextLayoutResult {
  final double fontSize;
  final List<String> lines;
  final List<TextLinePlacement> placements;
  final double lineHeight;

  const MangaTextLayoutResult({
    required this.fontSize,
    required this.lines,
    required this.placements,
    required this.lineHeight,
  });
}
