import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import '../../../core/services/persian_typography_engine.dart'
    show PersianTypographyEngine;
import '../domain/models/manga_models.dart';

/// Stage 4: Full-resolution Flutter Canvas RTL/LTR comic auto-typesetter.
/// Renders typography directly onto the cleaned base image using
/// `ui.PictureRecorder`, binary-search font fitting, rotation, and two-layer stroke/fill.
class MangaTypesetterService {
  /// Minimum readable font size enforced for narrow or dense speech balloons.
  static const double minReadableFontSize = 8.0;

  /// Comfortable, spacious line height used for multi-line English text.
  static const double multiLineEnglishLineHeight = 1.15;

  /// Minimum contrasting outline width drawn around `sfx`, `floating`, and `title` text.
  static const double minOutlineStrokeWidth = 3.5;

  /// Normalizes Arabic letter variants (`ك` -> `ک`, `ي` -> `ی`, `ة` -> `ه`, `ى` -> `ی`)
  /// on translated text so proper nouns and dialogue stay uniform across pages.
  static String normalizePersianCharacters(String text) =>
      PersianTypographyEngine.normalizeArabicToPersian(text);

  /// Renders all translated regions onto [baseImageBytes] at exact native resolution,
  /// adapting text direction (`rtl` vs `ltr`) and font families to [targetLanguage].
  /// Completes in <100ms for instant live bubble edits without re-calling any API.
  Future<Uint8List> renderPage({
    required Uint8List baseImageBytes,
    required List<MangaTextRegion> regions,
    String targetLanguage = 'Persian',
  }) async {
    final bool isRtl = MangaLanguages.isRtlLanguage(targetLanguage);
    final TextDirection textDirection =
        isRtl ? TextDirection.rtl : TextDirection.ltr;
    final String primaryFontFamily =
        MangaLanguages.fontFamilyForLanguage(targetLanguage);
    final List<String> fallbackFamilies =
        MangaLanguages.fallbackFontFamiliesForLanguage(targetLanguage);
    final codec = await ui.instantiateImageCodec(baseImageBytes);
    final frame = await codec.getNextFrame();
    final ui.Image baseImage = frame.image;
    final imgW = baseImage.width.toDouble();
    final imgH = baseImage.height.toDouble();

    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder, ui.Rect.fromLTWH(0, 0, imgW, imgH));

    // 1. Base cleaned artwork layer
    canvas.drawImage(baseImage, ui.Offset.zero, ui.Paint());

    // 2. Typeset each translated region in reading order
    final lowerTarget =
        targetLanguage.trim().toLowerCase().split(RegExp(r'[-_]')).first;
    final isPersianTarget =
        lowerTarget == 'persian' || lowerTarget == 'fa' || lowerTarget == 'farsi';
    for (final region in regions) {
      final rawText = region.translatedText.trim();
      if (rawText.isEmpty) continue;
      final text =
          isPersianTarget ? normalizePersianCharacters(rawText) : rawText;

      final rect = region.toPixelRect(imgW, imgH);
      final isOval = region.type == TextRegionType.bubble;
      final maxWidth = rect.width * (isOval ? 0.86 : 0.92);
      final maxHeight = rect.height * 0.88;
      if (maxWidth < 8 || maxHeight < 8) continue;

      final bool useOutline =
          region.type.needsArtworkInpaint || region.needsStrongOutline;

      final fontWeight = _resolveFontWeight(region);
      final fontStyle = region.isWhisper ? FontStyle.italic : FontStyle.normal;
      final bool isEnglish =
          targetLanguage.trim().toLowerCase() == 'english' ||
              targetLanguage.trim().toLowerCase() == 'en' ||
              (!isRtl && RegExp(r'[A-Za-z]').hasMatch(text));
      final double baseLineHeight = (region.isShout || region.isBold)
          ? 1.12
          : (isEnglish ? multiLineEnglishLineHeight : 1.25);

      final textColor = region.isInvertedDarkBubble
          ? const Color(0xFFFFFFFF)
          : MangaTextRegion.parseHexColor(
              region.textColorHex,
              fallback: region.type.needsArtworkInpaint
                  ? const Color(0xFFFFFFFF)
                  : const Color(0xFF111111),
            );
      final parsedStroke = MangaTextRegion.parseHexColor(
        region.strokeColorHex,
        fallback: resolveContrastingOutline(textColor),
      );
      final bool lowStrokeContrast =
          (_relativeLuminance(textColor) - _relativeLuminance(parsedStroke))
                  .abs() <
              0.35;
      final strokeColor = region.isInvertedDarkBubble
          ? const Color(0xFF000000)
          : (region.needsStrongOutline || lowStrokeContrast)
              ? resolveContrastingOutline(textColor)
              : parsedStroke;

      // Binary search for the largest font size >= 8.0pt that fits cleanly inside
      // the bubble/box, using multi-line balancing & soft hyphenation on narrow boxes.
      const double baseMin = minReadableFontSize;
      final double baseMax = math.max(
        14.0,
        math.min(
          region.isWhisper ? rect.height * 0.28 : rect.height * 0.55,
          (region.type == TextRegionType.sfx ||
                  region.type == TextRegionType.title)
              ? 110.0
              : 64.0,
        ),
      );
      final double maxAllowedSize =
          math.max(minReadableFontSize, baseMax * 1.8);

      String workingText = text;
      double fittedSize = _binarySearchFontSize(
        text: workingText,
        maxWidth: maxWidth,
        maxHeight: maxHeight,
        minSize: baseMin,
        maxSize: baseMax,
        fontWeight: fontWeight,
        fontStyle: fontStyle,
        lineHeight: baseLineHeight,
        fontFamily: primaryFontFamily,
        fallbackFamilies: fallbackFamilies,
        textDirection: textDirection,
      );

      // Apply multi-line balancing when text wraps across 2+ lines in narrow balloons
      if (!workingText.contains('\n')) {
        final balanced = balanceMultiLineWords(
          text: workingText,
          maxWidth: maxWidth,
          fontSize: fittedSize,
          fontWeight: fontWeight,
          fontStyle: fontStyle,
          lineHeight: baseLineHeight,
          fontFamily: primaryFontFamily,
          fallbackFamilies: fallbackFamilies,
          textDirection: textDirection,
        );
        if (balanced != workingText) {
          final balancedSize = _binarySearchFontSize(
            text: balanced,
            maxWidth: maxWidth,
            maxHeight: maxHeight,
            minSize: baseMin,
            maxSize: baseMax,
            fontWeight: fontWeight,
            fontStyle: fontStyle,
            lineHeight: baseLineHeight,
            fontFamily: primaryFontFamily,
            fallbackFamilies: fallbackFamilies,
            textDirection: textDirection,
          );
          if (balancedSize >= fittedSize) {
            workingText = balanced;
            fittedSize = balancedSize;
          }
        }
      }

      double finalFontSize = (fittedSize * region.fontScaleOverride)
          .clamp(minReadableFontSize, maxAllowedSize);
      while (finalFontSize > minReadableFontSize &&
          !allWordsFitOnSingleLine(
            text: workingText,
            maxWidth: maxWidth,
            fontSize: finalFontSize,
            fontWeight: fontWeight,
            fontStyle: fontStyle,
            lineHeight: baseLineHeight,
            fontFamily: primaryFontFamily,
            fallbackFamilies: fallbackFamilies,
            textDirection: textDirection,
          )) {
        finalFontSize = math.max(minReadableFontSize, finalFontSize - 0.5);
      }

      // If any word still exceeds maxWidth at >= 8.0pt in a narrow balloon, apply
      // syllable-aware soft hyphenation instead of shrinking into illegible text.
      if (!allWordsFitOnSingleLine(
        text: workingText,
        maxWidth: maxWidth,
        fontSize: finalFontSize,
        fontWeight: fontWeight,
        fontStyle: fontStyle,
        lineHeight: baseLineHeight,
        fontFamily: primaryFontFamily,
        fallbackFamilies: fallbackFamilies,
        textDirection: textDirection,
      )) {
        final hyphenated = hyphenateOversizedWords(
          text: workingText,
          maxWidth: maxWidth,
          fontSize: finalFontSize,
          fontWeight: fontWeight,
          fontStyle: fontStyle,
          lineHeight: baseLineHeight,
          fontFamily: primaryFontFamily,
          fallbackFamilies: fallbackFamilies,
          textDirection: textDirection,
        );
        if (hyphenated != workingText) {
          workingText = hyphenated;
          final reFitted = _binarySearchFontSize(
            text: workingText,
            maxWidth: maxWidth,
            maxHeight: maxHeight,
            minSize: baseMin,
            maxSize: baseMax,
            fontWeight: fontWeight,
            fontStyle: fontStyle,
            lineHeight: baseLineHeight,
            fontFamily: primaryFontFamily,
            fallbackFamilies: fallbackFamilies,
            textDirection: textDirection,
          );
          finalFontSize = (reFitted * region.fontScaleOverride)
              .clamp(minReadableFontSize, maxAllowedSize);
        }
      }

      final double lineHeight = resolveLineHeight(
        text: workingText,
        isEnglish: isEnglish,
        isShoutOrBold: region.isShout || region.isBold,
        maxWidth: maxWidth,
        fontSize: finalFontSize,
        fontWeight: fontWeight,
        fontStyle: fontStyle,
        fontFamily: primaryFontFamily,
        fallbackFamilies: fallbackFamilies,
        textDirection: textDirection,
      );

      final cx = rect.center.dx;
      final cy = rect.center.dy;
      final hasRotation = region.angleDeg.abs() >= 0.5;

      canvas.save();
      if (hasRotation) {
        canvas.translate(cx, cy);
        canvas.rotate(region.angleDeg * math.pi / 180.0);
        canvas.translate(-cx, -cy);
      }

      if (useOutline) {
        final double strokeWidth = resolveOutlineStrokeWidth(
          finalFontSize,
          strong: region.needsStrongOutline,
        );

        final strokePaint = Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = strokeWidth
          ..strokeJoin = StrokeJoin.round
          ..strokeCap = StrokeCap.round
          ..color = strokeColor;

        final strokePainter = TextPainter(
          text: TextSpan(
            text: workingText,
            style: TextStyle(
              fontFamily: primaryFontFamily,
              fontFamilyFallback: fallbackFamilies,
              fontSize: finalFontSize,
              fontWeight: fontWeight,
              fontStyle: fontStyle,
              height: lineHeight,
              foreground: strokePaint,
            ),
          ),
          textDirection: textDirection,
          textAlign: TextAlign.center,
        )..layout(maxWidth: maxWidth);

        final dx = cx - strokePainter.width / 2.0;
        final dy = cy - strokePainter.height / 2.0;
        strokePainter.paint(canvas, Offset(dx, dy));
      }

      final fillPainter = TextPainter(
        text: TextSpan(
          text: workingText,
          style: TextStyle(
            fontFamily: primaryFontFamily,
            fontFamilyFallback: fallbackFamilies,
            fontSize: finalFontSize,
            fontWeight: fontWeight,
            fontStyle: fontStyle,
            height: lineHeight,
            color: textColor,
          ),
        ),
        textDirection: textDirection,
        textAlign: TextAlign.center,
      )..layout(maxWidth: maxWidth);

      final dx = cx - fillPainter.width / 2.0;
      final dy = cy - fillPainter.height / 2.0;
      fillPainter.paint(canvas, Offset(dx, dy));

      canvas.restore();
    }

    final picture = recorder.endRecording();
    final renderedImage = await picture.toImage(
      baseImage.width,
      baseImage.height,
    );
    final byteData = await renderedImage.toByteData(
      format: ui.ImageByteFormat.png,
    );

    baseImage.dispose();
    renderedImage.dispose();
    picture.dispose();

    if (byteData == null) return baseImageBytes;
    return byteData.buffer.asUint8List();
  }

  FontWeight _resolveFontWeight(MangaTextRegion region) {
    if (region.isShout || region.isBold) return FontWeight.w900;
    if (region.type.needsArtworkInpaint) {
      return FontWeight.w800;
    }
    if (region.isWhisper) return FontWeight.w300;
    return FontWeight.w600;
  }

  static double _relativeLuminance(Color c) =>
      (0.299 * c.red + 0.587 * c.green + 0.114 * c.blue) / 255.0;

  /// Returns a crisp contrasting outline color (white for dark text / black for white/light text).
  static Color resolveContrastingOutline(Color fill) =>
      _relativeLuminance(fill) > 0.55
          ? const Color(0xFF000000)
          : const Color(0xFFFFFFFF);

  /// Computes contrasting outline width (always at least `3.5px`).
  static double resolveOutlineStrokeWidth(
    double fontSize, {
    required bool strong,
  }) =>
      strong
          ? (fontSize * 0.15).clamp(minOutlineStrokeWidth, 7.0)
          : math.max(minOutlineStrokeWidth, fontSize * 0.13);

  /// Resolves optimal line height: `1.12` for shout/bold, `1.15` for multi-line
  /// English dialogue so lines stay spacious and natural, and `1.25` otherwise.
  static double resolveLineHeight({
    required String text,
    required bool isEnglish,
    required bool isShoutOrBold,
    required double maxWidth,
    required double fontSize,
    required FontWeight fontWeight,
    required FontStyle fontStyle,
    required String fontFamily,
    required List<String> fallbackFamilies,
    required TextDirection textDirection,
  }) {
    if (isShoutOrBold) return 1.12;
    if (!isEnglish) return 1.25;
    if (text.contains('\n')) return multiLineEnglishLineHeight;
    final probe = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontFamily: fontFamily,
          fontFamilyFallback: fallbackFamilies,
          fontSize: fontSize,
          fontWeight: fontWeight,
          fontStyle: fontStyle,
          height: multiLineEnglishLineHeight,
        ),
      ),
      textDirection: textDirection,
      textAlign: TextAlign.center,
    )..layout(maxWidth: maxWidth);
    return probe.computeLineMetrics().length > 1
        ? multiLineEnglishLineHeight
        : 1.25;
  }

  static double _measureSingleLineWidth({
    required String text,
    required double fontSize,
    required FontWeight fontWeight,
    required FontStyle fontStyle,
    required double lineHeight,
    required String fontFamily,
    required List<String> fallbackFamilies,
    required TextDirection textDirection,
  }) {
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontFamily: fontFamily,
          fontFamilyFallback: fallbackFamilies,
          fontSize: fontSize,
          fontWeight: fontWeight,
          fontStyle: fontStyle,
          height: lineHeight,
        ),
      ),
      textDirection: textDirection,
      maxLines: 1,
    )..layout(maxWidth: double.infinity);
    return tp.width;
  }

  /// Balances multi-word phrases across lines so narrow bubbles avoid jagged
  /// wide lines followed by lonely single-word tails.
  static String balanceMultiLineWords({
    required String text,
    required double maxWidth,
    required double fontSize,
    required FontWeight fontWeight,
    required FontStyle fontStyle,
    required double lineHeight,
    required String fontFamily,
    required List<String> fallbackFamilies,
    required TextDirection textDirection,
  }) {
    final words = text
        .trim()
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .toList();
    if (words.length < 3 || words.length > 40) return text;

    final totalW = _measureSingleLineWidth(
      text: words.join(' '),
      fontSize: fontSize,
      fontWeight: fontWeight,
      fontStyle: fontStyle,
      lineHeight: lineHeight,
      fontFamily: fontFamily,
      fallbackFamilies: fallbackFamilies,
      textDirection: textDirection,
    );
    if (totalW <= maxWidth) return text;

    final spaceW = _measureSingleLineWidth(
      text: ' ',
      fontSize: fontSize,
      fontWeight: fontWeight,
      fontStyle: fontStyle,
      lineHeight: lineHeight,
      fontFamily: fontFamily,
      fallbackFamilies: fallbackFamilies,
      textDirection: textDirection,
    );
    final wordWidths = <double>[
      for (final w in words)
        _measureSingleLineWidth(
          text: w,
          fontSize: fontSize,
          fontWeight: fontWeight,
          fontStyle: fontStyle,
          lineHeight: lineHeight,
          fontFamily: fontFamily,
          fallbackFamilies: fallbackFamilies,
          textDirection: textDirection,
        ),
    ];

    final n = words.length;
    final dpCost = List<double>.filled(n + 1, double.infinity);
    final nextIdx = List<int>.filled(n + 1, n);
    dpCost[n] = 0.0;

    for (int i = n - 1; i >= 0; i--) {
      double lineW = 0.0;
      for (int j = i; j < n; j++) {
        lineW = j == i ? wordWidths[j] : lineW + spaceW + wordWidths[j];
        if (j > i && lineW > maxWidth) break;
        final slack = math.max(0.0, maxWidth - lineW);
        // Penalize unbalanced slack squared; lightly discourage single short widows
        final double widowPenalty =
            (j == n - 1 && i == n - 1 && n >= 3) ? maxWidth * 0.25 : 0.0;
        final double cost = slack * slack + widowPenalty + dpCost[j + 1];
        if (cost < dpCost[i]) {
          dpCost[i] = cost;
          nextIdx[i] = j + 1;
        }
      }
    }

    final lines = <String>[];
    int cur = 0;
    while (cur < n) {
      final end = nextIdx[cur] > cur ? nextIdx[cur] : cur + 1;
      lines.add(words.sublist(cur, end).join(' '));
      cur = end;
    }
    return lines.join('\n');
  }

  /// Returns candidate syllable break indices for Latin words (minimum 2 chars
  /// on each side), preferring double-consonant, consonant-cluster, and V-CV boundaries.
  static List<int> englishSyllableBreakIndices(String stem) {
    if (stem.length < 4) return const <int>[];
    const vowels = 'aeiouyAEIOUY';
    const digraphs = {'sh', 'ch', 'th', 'ph', 'wh', 'ck', 'qu', 'ng', 'gh'};
    bool isVowel(int idx) => vowels.contains(stem[idx]);
    bool hasVowel(String s) {
      for (int k = 0; k < s.length; k++) {
        if (vowels.contains(s[k])) return true;
      }
      return false;
    }

    final breaks = <int>{};
    for (int i = 2; i <= stem.length - 2; i++) {
      final pair = stem.substring(i - 1, i + 1).toLowerCase();
      if (digraphs.contains(pair)) continue;

      final prevV = isVowel(i - 1);
      final curV = isVowel(i);
      final leftPart = stem.substring(0, i);
      final rightPart = stem.substring(i);
      if (!hasVowel(leftPart) || !hasVowel(rightPart)) continue;

      // Double consonant or consonant cluster (lit-tle, Un-der, Under-stood, bas-ket)
      if (!prevV && !curV) {
        breaks.add(i);
        continue;
      }
      // V-CV: se-ri-ous-ly, every-thing (skip trailing silent 'e')
      if (prevV && !curV && i + 1 < stem.length && isVowel(i + 1)) {
        final tail = rightPart.toLowerCase();
        if (!(tail.length == 2 && tail.endsWith('e'))) {
          breaks.add(i);
        }
      }
    }
    final sorted = breaks.toList()..sort();
    return sorted;
  }

  /// Splits oversized Latin words at syllable boundaries with `-` when a word
  /// exceeds [maxWidth] at minimum readable font size (`8.0pt`). Preserves RTL/CJK words.
  static String hyphenateOversizedWords({
    required String text,
    required double maxWidth,
    required double fontSize,
    required FontWeight fontWeight,
    required FontStyle fontStyle,
    required double lineHeight,
    required String fontFamily,
    required List<String> fallbackFamilies,
    required TextDirection textDirection,
  }) {
    final wordPattern = RegExp(r'^([A-Za-z]{4,})([^A-Za-z\s]*)$');
    final inputLines = text.split('\n');
    final outputLines = <String>[];

    for (final line in inputLines) {
      final tokens = line
          .split(RegExp(r'\s+'))
          .where((t) => t.isNotEmpty)
          .toList();
      final outTokens = <String>[];

      for (final token in tokens) {
        final tokenW = _measureSingleLineWidth(
          text: token,
          fontSize: fontSize,
          fontWeight: fontWeight,
          fontStyle: fontStyle,
          lineHeight: lineHeight,
          fontFamily: fontFamily,
          fallbackFamilies: fallbackFamilies,
          textDirection: textDirection,
        );
        final match = wordPattern.firstMatch(token);
        if (tokenW <= maxWidth + 0.5 || match == null) {
          outTokens.add(token);
          continue;
        }

        String stem = match.group(1)!;
        final String suffix = match.group(2)!;
        final parts = <String>[];

        while (stem.isNotEmpty) {
          final remW = _measureSingleLineWidth(
            text: '$stem$suffix',
            fontSize: fontSize,
            fontWeight: fontWeight,
            fontStyle: fontStyle,
            lineHeight: lineHeight,
            fontFamily: fontFamily,
            fallbackFamilies: fallbackFamilies,
            textDirection: textDirection,
          );
          if (remW <= maxWidth + 0.5 || stem.length < 4) {
            parts.add('$stem$suffix');
            break;
          }

          final candidates = englishSyllableBreakIndices(stem);
          int chosenSplit = -1;
          for (final idx in candidates.reversed) {
            final chunkW = _measureSingleLineWidth(
              text: '${stem.substring(0, idx)}-',
              fontSize: fontSize,
              fontWeight: fontWeight,
              fontStyle: fontStyle,
              lineHeight: lineHeight,
              fontFamily: fontFamily,
              fallbackFamilies: fallbackFamilies,
              textDirection: textDirection,
            );
            if (chunkW <= maxWidth + 0.5) {
              chosenSplit = idx;
              break;
            }
          }

          if (chosenSplit < 0) {
            for (int idx = stem.length - 2; idx >= 2; idx--) {
              final chunkW = _measureSingleLineWidth(
                text: '${stem.substring(0, idx)}-',
                fontSize: fontSize,
                fontWeight: fontWeight,
                fontStyle: fontStyle,
                lineHeight: lineHeight,
                fontFamily: fontFamily,
                fallbackFamilies: fallbackFamilies,
                textDirection: textDirection,
              );
              if (chunkW <= maxWidth + 0.5) {
                chosenSplit = idx;
                break;
              }
            }
          }

          if (chosenSplit < 2 || chosenSplit >= stem.length) {
            parts.add('$stem$suffix');
            break;
          }
          parts.add('${stem.substring(0, chosenSplit)}-');
          stem = stem.substring(chosenSplit);
        }

        outTokens.add(parts.join('\n'));
      }
      outputLines.add(outTokens.join(' '));
    }

    return outputLines.join('\n');
  }

  /// Ensures no single space-delimited Latin/Persian word exceeds [maxWidth],
  /// preventing Flutter TextPainter from breaking words mid-word (`Unders\ntood`).
  static bool allWordsFitOnSingleLine({
    required String text,
    required double maxWidth,
    required double fontSize,
    required FontWeight fontWeight,
    required FontStyle fontStyle,
    required double lineHeight,
    required String fontFamily,
    required List<String> fallbackFamilies,
    required TextDirection textDirection,
  }) {
    final words = extractWholeWords(text);
    for (final w in words) {
      final wp = TextPainter(
        text: TextSpan(
          text: w,
          style: TextStyle(
            fontFamily: fontFamily,
            fontFamilyFallback: fallbackFamilies,
            fontSize: fontSize,
            fontWeight: fontWeight,
            fontStyle: fontStyle,
            height: lineHeight,
          ),
        ),
        textDirection: textDirection,
        maxLines: 1,
      )..layout(maxWidth: double.infinity);
      if (wp.width > maxWidth + 0.5) {
        return false;
      }
    }
    return true;
  }

  /// Extracts individual words that must never be split mid-word across lines.
  static List<String> extractWholeWords(String text) {
    return text
        .split(RegExp(r'\s+'))
        .map((w) => w.trim())
        .where((w) =>
            w.isNotEmpty &&
            w.length >= 2 &&
            RegExp(r'[A-Za-z\u0600-\u06FF]').hasMatch(w))
        .toList();
  }

  /// Binary search for the largest font size fitting within [maxWidth] x [maxHeight]
  /// with zero mid-word wrapping.
  double _binarySearchFontSize({
    required String text,
    required double maxWidth,
    required double maxHeight,
    required double minSize,
    required double maxSize,
    required FontWeight fontWeight,
    required FontStyle fontStyle,
    required double lineHeight,
    required String fontFamily,
    required List<String> fallbackFamilies,
    required TextDirection textDirection,
  }) {
    double lo = minSize;
    double hi = maxSize;
    double best = minSize;

    for (int iter = 0; iter < 14; iter++) {
      final mid = ((lo + hi) / 2.0 * 2.0).floor() / 2.0; // 0.5pt precision
      final tp = TextPainter(
        text: TextSpan(
          text: text,
          style: TextStyle(
            fontFamily: fontFamily,
            fontFamilyFallback: fallbackFamilies,
            fontSize: mid,
            fontWeight: fontWeight,
            fontStyle: fontStyle,
            height: lineHeight,
          ),
        ),
        textDirection: textDirection,
        textAlign: TextAlign.center,
      )..layout(maxWidth: maxWidth);

      final fits = tp.height <= maxHeight &&
          tp.width <= maxWidth + 0.5 &&
          allWordsFitOnSingleLine(
            text: text,
            maxWidth: maxWidth,
            fontSize: mid,
            fontWeight: fontWeight,
            fontStyle: fontStyle,
            lineHeight: lineHeight,
            fontFamily: fontFamily,
            fallbackFamilies: fallbackFamilies,
            textDirection: textDirection,
          );
      if (fits) {
        best = mid;
        lo = mid + 0.5;
      } else {
        hi = mid - 0.5;
      }
      if (hi < lo) break;
    }
    return best;
  }
}
