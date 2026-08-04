import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'package:image/image.dart' as img;
import 'package:flutter/services.dart';
import '../../../document_import/domain/services/edge_aware_inpainter.dart';
import '../../../document_import/domain/services/smart_text_fitter.dart';

/// Advanced image editing for manga/comic translation.
///
/// Upgraded per Volume X/XI of the architecture:
/// - Edge-aware inpainting (flat-fill vs gradient, controlled noise).
/// - Smart text fitting (auto font size + line breaking).
/// - Per-region SFX skip policy.
/// - Text color chosen from dominant background for readability.
class ImageEditor {
  static Uint8List? _cachedFontBytes;

  static Future<Uint8List> _loadFontBytes() async {
    if (_cachedFontBytes != null) return _cachedFontBytes!;
    try {
      final data = await rootBundle.load('assets/fonts/NotoSansArabic-Regular.ttf');
      _cachedFontBytes = data.buffer.asUint8List();
    } catch (_) {}
    return _cachedFontBytes ?? Uint8List(0);
  }

  /// Edge-aware inpainting: samples border colors and fills with gradient blend.
  static void _removeTextRegion(img.Image image, TextRegion region) {
    const inpainter = EdgeAwareInpainter();
    inpainter.inpaint(
      image,
      _Rect(region.left, region.top, region.right, region.bottom),
    );
  }

  /// Add translated text with smart fitting + outline for readability.
  static void _addTranslatedText(img.Image image, TextRegion region, String text) {
    if (text.trim().isEmpty) return;

    final bgColor = _getDominantBackgroundColor(image, region);
    final brightness = (bgColor.r.toInt() * 299 + bgColor.g.toInt() * 587 + bgColor.b.toInt() * 114) / 1000;
    final textColor = brightness > 128 ? img.ColorRgb8(30, 30, 30) : img.ColorRgb8(240, 240, 240);
    final outlineColor = brightness > 128 ? img.ColorRgb8(200, 200, 200) : img.ColorRgb8(50, 50, 50);

    // Smart fit: choose font size that fits the region.
    final fit = SmartTextFitter.fit(
      text: text,
      maxWidth: region.width.toDouble(),
      maxHeight: region.height.toDouble(),
      minFontSize: 8.0,
      maxFontSize: 32.0,
      padding: 4.0,
    );

    final calculatedFontSize = math.min(fit.fontSize, 32.0).toInt();
    final lines = fit.lines.isEmpty ? [text] : fit.lines;

    // Center each line in the region.
    final lineHeight = calculatedFontSize * 1.2;
    final totalHeight = lines.length * lineHeight;
    var yStart = region.top + math.max(0, ((region.height - totalHeight) / 2));

    for (final line in lines) {
      final approxCharWidth = calculatedFontSize * 0.6;
      final lineWidth = line.length * approxCharWidth;
      final textX = region.left + math.max(0, (region.width - lineWidth) ~/ 2);
      final textY = yStart.round();

      // Outline (8-dir ring for readability on any background).
      for (int dx = -1; dx <= 1; dx++) {
        for (int dy = -1; dy <= 1; dy++) {
          if (dx == 0 && dy == 0) continue;
          try {
            img.drawString(
              image,
              line,
              font: img.arial24,
              x: math.max(0, textX + dx),
              y: math.max(0, textY + dy),
              color: outlineColor,
            );
          } catch (_) {}
        }
      }
      // Main text.
      try {
        img.drawString(
          image,
          line,
          font: img.arial24,
          x: math.max(0, textX),
          y: math.max(0, textY),
          color: textColor,
        );
      } catch (_) {}

      yStart += lineHeight;
    }
  }

  static img.ColorRgb8 _getDominantBackgroundColor(img.Image image, TextRegion region) {
    int r = 0, g = 0, b = 0, count = 0;
    final sampleSize = 10;
    final xStart = math.max(0, region.left - sampleSize);
    final yStart = math.max(0, region.top - sampleSize);
    final xEnd = math.min(image.width, region.right + sampleSize);
    final yEnd = math.min(image.height, region.bottom + sampleSize);
    for (int y = yStart; y < yEnd; y++) {
      for (int x = xStart; x < xEnd; x++) {
        if (x < region.left || x >= region.right || y < region.top || y >= region.bottom) {
          final px = image.getPixel(x, y);
          r += px.r.toInt();
          g += px.g.toInt();
          b += px.b.toInt();
          count++;
        }
      }
    }
    if (count > 0) return img.ColorRgb8(r ~/ count, g ~/ count, b ~/ count);
    return img.ColorRgb8(255, 255, 255);
  }

  static Future<void> replaceTextInImage({
    required String imagePath,
    required List<TextRegion> textRegions,
    required List<String> translatedTexts,
    required String outputPath,
    bool keepSfx = false,
  }) async {
    final bytes = await File(imagePath).readAsBytes();
    final image = img.decodeImage(bytes);
    if (image == null) throw Exception('Failed to load image');

    for (int i = 0; i < textRegions.length && i < translatedTexts.length; i++) {
      final region = textRegions[i];
      // SFX keep policy: skip both removal and replacement.
      if (keepSfx && region.regionType == 'SFX') continue;

      _removeTextRegion(image, region);
      _addTranslatedText(image, region, translatedTexts[i]);
    }
    await File(outputPath).writeAsBytes(img.encodePng(image));
  }

  static Future<void> cleanImage({
    required String imagePath,
    required List<TextRegion> textRegions,
    required String outputPath,
  }) async {
    final bytes = await File(imagePath).readAsBytes();
    final image = img.decodeImage(bytes);
    if (image == null) throw Exception('Failed to load image');
    for (final region in textRegions) {
      _removeTextRegion(image, region);
    }
    await File(outputPath).writeAsBytes(img.encodePng(image));
  }
}

class TextRegion {
  final int left;
  final int top;
  final int right;
  final int bottom;
  final String? detectedText;
  final String? regionType;

  const TextRegion({required this.left, required this.top, required this.right, required this.bottom, this.detectedText, this.regionType});

  int get width => right - left;
  int get height => bottom - top;
}

/// Minimal rect adapter for the inpainter.
class _Rect {
  final int left, top, right, bottom;
  const _Rect(this.left, this.top, this.right, this.bottom);
}
