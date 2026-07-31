import 'dart:io';
import 'dart:math';
import 'dart:typed_data';
import 'package:image/image.dart' as img;
import 'package:flutter/services.dart';

/// Advanced image editing for manga/comic translation.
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
    final top = max(0, min(region.top, image.height - 1));
    final left = max(0, min(region.left, image.width - 1));
    final right = min(region.right, image.width);
    final bottom = min(region.bottom, image.height);
    if (right <= left || bottom <= top) return;

    final topColor = _sampleEdgeColor(image, left, right, top, true);
    final bottomColor = _sampleEdgeColor(image, left, right, bottom, true);
    final leftColor = _sampleEdgeColor(image, left, right, top, false);
    final rightColor = _sampleEdgeColor(image, left, right, top, false);

    for (int y = top; y < bottom; y++) {
      final yRatio = (y - top) / max(1, bottom - top);
      for (int x = left; x < right; x++) {
        final xRatio = (x - left) / max(1, right - left);
        final tb = _lerpColor(topColor, bottomColor, yRatio);
        final lr = _lerpColor(leftColor, rightColor, xRatio);
        final c = _lerpColor(tb, lr, 0.4);
        final noise = Random().nextInt(5) - 2;
        image.setPixel(x, y, img.ColorRgb8(
          (c.r.toInt() + noise).clamp(0, 255),
          (c.g.toInt() + noise).clamp(0, 255),
          (c.b.toInt() + noise).clamp(0, 255),
        ));
      }
    }
  }

  static img.ColorRgb8 _sampleEdgeColor(img.Image image, int left, int right, int pos, bool horizontal) {
    int r = 0, g = 0, b = 0, count = 0;
    final sampleCount = min(right - left, 20);
    for (int i = 0; i < sampleCount; i++) {
      final x = horizontal ? left + i : max(0, left - 1);
      final y = horizontal ? max(0, pos - 1) : pos + i;
      if (x >= 0 && x < image.width && y >= 0 && y < image.height) {
        final px = image.getPixel(x, y);
        r += px.r.toInt();
        g += px.g.toInt();
        b += px.b.toInt();
        count++;
      }
    }
    if (count > 0) return img.ColorRgb8(r ~/ count, g ~/ count, b ~/ count);
    return img.ColorRgb8(255, 255, 255);
  }

  static img.ColorRgb8 _lerpColor(img.ColorRgb8 a, img.ColorRgb8 b, double t) {
    final r = (a.r.toInt() + ((b.r.toInt() - a.r.toInt()) * t)).toInt().clamp(0, 255);
    final g = (a.g.toInt() + ((b.g.toInt() - a.g.toInt()) * t)).toInt().clamp(0, 255);
    final bv = (a.b.toInt() + ((b.b.toInt() - a.b.toInt()) * t)).toInt().clamp(0, 255);
    return img.ColorRgb8(r, g, bv);
  }

  /// Add translated text with outline for readability.
  static void _addTranslatedText(img.Image image, TextRegion region, String text) {
    if (text.trim().isEmpty) return;
    final calculatedFontSize = (region.height * 0.6).clamp(10.0, 32.0).toInt();
    final bgColor = _getDominantBackgroundColor(image, region);
    final brightness = (bgColor.r.toInt() * 299 + bgColor.g.toInt() * 587 + bgColor.b.toInt() * 114) / 1000;
    final textColor = brightness > 128 ? img.ColorRgb8(30, 30, 30) : img.ColorRgb8(240, 240, 240);
    final outlineColor = brightness > 128 ? img.ColorRgb8(200, 200, 200) : img.ColorRgb8(50, 50, 50);
    final approxCharWidth = calculatedFontSize * 0.6;
    final textWidth = text.length * approxCharWidth;
    final textX = region.left + max(0, (region.width - textWidth) ~/ 2);
    final textY = region.top + max(0, (region.height - calculatedFontSize) ~/ 2);

    // Outline
    for (int dx = -1; dx <= 1; dx++) {
      for (int dy = -1; dy <= 1; dy++) {
        if (dx == 0 && dy == 0) continue;
        try {
          img.drawString(image, text, font: img.arial24, x: max(0, (textX + dx).toInt()), y: max(0, (textY + dy).toInt()), color: outlineColor);
        } catch (_) {}
      }
    }
    // Main text
    try {
      img.drawString(image, text, font: img.arial24, x: max(0, textX.toInt()), y: max(0, textY.toInt()), color: textColor);
    } catch (_) {}
  }

  static img.ColorRgb8 _getDominantBackgroundColor(img.Image image, TextRegion region) {
    int r = 0, g = 0, b = 0, count = 0;
    final sampleSize = 10;
    final xStart = max(0, region.left - sampleSize);
    final yStart = max(0, region.top - sampleSize);
    final xEnd = min(image.width, region.right + sampleSize);
    final yEnd = min(image.height, region.bottom + sampleSize);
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
  }) async {
    final bytes = await File(imagePath).readAsBytes();
    final image = img.decodeImage(bytes);
    if (image == null) throw Exception('Failed to load image');
    for (int i = 0; i < textRegions.length && i < translatedTexts.length; i++) {
      _removeTextRegion(image, textRegions[i]);
      _addTranslatedText(image, textRegions[i], translatedTexts[i]);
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
