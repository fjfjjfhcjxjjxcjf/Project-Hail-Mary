import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import '../domain/models/manga_models.dart';

/// Stage 4: Full-resolution Flutter Canvas RTL/LTR comic auto-typesetter.
/// Renders typography directly onto the cleaned base image using
/// `ui.PictureRecorder`, binary-search font fitting, rotation, and two-layer stroke/fill.
class MangaTypesetterService {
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
    for (final region in regions) {
      final text = region.translatedText.trim();
      if (text.isEmpty) continue;

      final rect = region.toPixelRect(imgW, imgH);
      final isOval = region.type == TextRegionType.bubble;
      final maxWidth = rect.width * (isOval ? 0.86 : 0.92);
      final maxHeight = rect.height * 0.88;
      if (maxWidth < 8 || maxHeight < 8) continue;

      final bool useOutline = region.type == TextRegionType.sfx ||
          region.type == TextRegionType.floating ||
          region.needsStrongOutline;

      final fontWeight = _resolveFontWeight(region);
      final fontStyle = region.isWhisper ? FontStyle.italic : FontStyle.normal;
      final lineHeight = (region.isShout || region.isBold) ? 1.12 : 1.25;

      final textColor = region.isInvertedDarkBubble
          ? const Color(0xFFFFFFFF)
          : MangaTextRegion.parseHexColor(
              region.textColorHex,
              fallback: region.type.needsArtworkInpaint
                  ? const Color(0xFFFFFFFF)
                  : const Color(0xFF111111),
            );
      final strokeColor = region.isInvertedDarkBubble
          ? const Color(0xFF000000)
          : MangaTextRegion.parseHexColor(
              region.strokeColorHex,
              fallback: _contrastingOutline(textColor),
            );

      // Binary search for the largest font size that fits cleanly inside the bubble/box
      // WITHOUT breaking any single word mid-word across lines (`Unders/tood`).
      final double baseMin = 5.5;
      final double baseMax = math.max(
        14.0,
        math.min(
          region.isWhisper ? rect.height * 0.28 : rect.height * 0.55,
          region.type == TextRegionType.sfx ? 110.0 : 64.0,
        ),
      );
      final double fittedSize = _binarySearchFontSize(
        text: text,
        maxWidth: maxWidth,
        maxHeight: maxHeight,
        minSize: baseMin,
        maxSize: baseMax,
        fontWeight: fontWeight,
        fontStyle: fontStyle,
        lineHeight: lineHeight,
        fontFamily: primaryFontFamily,
        fallbackFamilies: fallbackFamilies,
        textDirection: textDirection,
      );
      double finalFontSize = (fittedSize * region.fontScaleOverride)
          .clamp(baseMin, baseMax * 1.8);
      while (finalFontSize > 5.0 &&
          !allWordsFitOnSingleLine(
            text: text,
            maxWidth: maxWidth,
            fontSize: finalFontSize,
            fontWeight: fontWeight,
            fontStyle: fontStyle,
            lineHeight: lineHeight,
            fontFamily: primaryFontFamily,
            fallbackFamilies: fallbackFamilies,
            textDirection: textDirection,
          )) {
        finalFontSize = math.max(5.0, finalFontSize - 0.5);
      }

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
        final double strokeWidth = region.needsStrongOutline
            ? math.max(4.0, finalFontSize * 0.16)
            : math.max(2.6, finalFontSize * 0.13);

        final strokePaint = Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = strokeWidth
          ..strokeJoin = StrokeJoin.round
          ..strokeCap = StrokeCap.round
          ..color = strokeColor;

        final strokePainter = TextPainter(
          text: TextSpan(
            text: text,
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
          text: text,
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
    if (region.type == TextRegionType.sfx ||
        region.type == TextRegionType.floating) {
      return FontWeight.w800;
    }
    if (region.isWhisper) return FontWeight.w300;
    return FontWeight.w600;
  }

  Color _contrastingOutline(Color fill) {
    final luminance = (0.299 * fill.red + 0.587 * fill.green + 0.114 * fill.blue) / 255.0;
    return luminance > 0.55 ? const Color(0xFF000000) : const Color(0xFFFFFFFF);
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
