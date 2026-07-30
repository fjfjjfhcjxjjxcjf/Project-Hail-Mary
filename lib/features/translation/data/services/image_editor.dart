import 'dart:io';
import 'dart:math';
import 'dart:typed_data';
import 'package:image/image.dart' as img;
import 'package:flutter/services.dart';

/// Advanced image editing for manga/comic translation.
/// Handles text removal (inpainting) and translated text placement.
class ImageEditor {
  // Cached font data for custom fonts
  static Uint8List? _cachedFontBytes;

  /// Load custom font from assets (for manga text placement).
  static Future<Uint8List> _loadFontBytes() async {
    if (_cachedFontBytes != null) return _cachedFontBytes!;
    try {
      final data = await rootBundle.load('assets/fonts/NotoSansArabic-Regular.ttf');
      _cachedFontBytes = data.buffer.asUint8List();
    } catch (_) {
      // Fallback: no custom font available
    }
    return _cachedFontBytes ?? Uint8List(0);
  }

  /// Remove text from a specific region using edge-aware inpainting.
  /// Samples colors from the border and fills with gradient blend.
  static void _removeTextRegion(img.Image image, TextRegion region) {
    final top = max(0, min(region.top, image.height - 1));
    final left = max(0, min(region.left, image.width - 1));
    final right = min(region.right, image.width);
    final bottom = min(region.bottom, image.height);

    if (right <= left || bottom <= top) return;

    // Sample border colors (top, bottom, left, right edges)
    final topColors = _sampleEdge(image, left, right, top, 'top');
    final bottomColors = _sampleEdge(image, left, right, bottom, 'bottom');
    final leftColors = _sampleEdge(image, left, right, top, 'left');
    final rightColors = _sampleEdge(image, left, right, top, 'right');

    // Fill region with gradient blend from edges
    for (int y = top; y < bottom; y++) {
      final yRatio = (y - top) / max(1, bottom - top);
      for (int x = left; x < right; x++) {
        final xRatio = (x - left) / max(1, right - left);

        // Blend top-bottom gradient
        final tbColor = _lerpColor(
          topColors[0],
          bottomColors[0],
          yRatio,
        );

        // Blend left-right gradient
        final lrColor = _lerpColor(
          leftColors[0],
          rightColors[0],
          xRatio,
        );

        // Final blend: 60% vertical + 40% horizontal
        final finalColor = _lerpColor(tbColor, lrColor, 0.4);

        // Add slight noise for natural look
        final noise = Random().nextInt(5) - 2;
        final r = (finalColor.r + noise).clamp(0, 255);
        final g = (finalColor.g + noise).clamp(0, 255);
        final b = (finalColor.b + noise).clamp(0, 255);

        image.setPixel(x, y, img.ColorRgb8(r, g, b));
      }
    }
  }

  /// Sample colors from a region edge.
  static List<img.ColorRgb8> _sampleEdge(
    img.Image image, int left, int right, int pos, String edge) {
    final colors = <img.ColorRgb8>[];
    int r = 0, g = 0, b = 0, count = 0;

    final sampleWidth = min(right - left, 20);
    for (int i = 0; i < sampleWidth; i++) {
      int x, y;
      switch (edge) {
        case 'top':
          x = left + i;
          y = max(0, pos - 1);
          break;
        case 'bottom':
          x = left + i;
          y = min(image.height - 1, pos);
          break;
        case 'left':
          x = max(0, left - 1);
          y = pos + i;
          break;
        case 'right':
          x = min(image.width - 1, right);
          y = pos + i;
          break;
        default:
          continue;
      }

      if (x >= 0 && x < image.width && y >= 0 && y < image.height) {
        final pixel = image.getPixel(x, y);
        r += pixel.r.toInt();
        g += pixel.g.toInt();
        b += pixel.b.toInt();
        count++;
        colors.add(img.ColorRgb8(pixel.r.toInt(), pixel.g.toInt(), pixel.b.toInt()));
      }
    }

    if (count > 0) {
      return [img.ColorRgb8(r ~/ count, g ~/ count, b ~/ count)];
    }
    return [img.ColorRgb8(255, 255, 255)];
  }

  /// Linear interpolation between two colors.
  static img.ColorRgb8 _lerpColor(img.ColorRgb8 a, img.ColorRgb8 b, double t) {
    final r = (a.r + (b.r - a.r) * t).round().clamp(0, 255);
    final g = (a.g + (b.g - a.g) * t).round().clamp(0, 255);
    final bVal = (a.b + (b.b - a.b) * t).round().clamp(0, 255);
    return img.ColorRgb8(r, g, bVal);
  }

  /// Add translated text to a region with better font rendering.
  static void _addTranslatedText(img.Image image, TextRegion region, String text) {
    if (text.trim().isEmpty) return;

    // Calculate font size based on region height
    final calculatedFontSize = (region.height * 0.6).clamp(10.0, 32.0).toInt();

    // Choose text color based on background brightness
    final bgColor = _getDominantBackgroundColor(image, region);
    final brightness = (bgColor.r * 299 + bgColor.g * 587 + bgColor.b * 114) / 1000;
    final textColor = brightness > 128
        ? img.ColorRgb8(30, 30, 30)    // Dark text on light bg
        : img.ColorRgb8(240, 240, 240); // Light text on dark bg

    // Outline color for readability
    final outlineColor = brightness > 128
        ? img.ColorRgb8(200, 200, 200)
        : img.ColorRgb8(50, 50, 50);

    // Estimate text width and center it in the region
    final approxCharWidth = calculatedFontSize * 0.6;
    final textWidth = text.length * approxCharWidth;
    final textX = region.left + max(0, (region.width - textWidth) ~/ 2);
    final textY = region.top + max(0, (region.height - calculatedFontSize) ~/ 2);

    // Draw text outline for readability (simple shadow effect)
    for (int dx = -1; dx <= 1; dx++) {
      for (int dy = -1; dy <= 1; dy++) {
        if (dx == 0 && dy == 0) continue;
        try {
          img.drawString(
            image,
            text,
            font: img.arial24,
            x: max(0, textX + dx),
            y: max(0, textY + dy),
            color: outlineColor,
          );
        } catch (_) {}
      }
    }

    // Draw main text
    try {
      img.drawString(
        image,
        text,
        font: img.arial24,
        x: max(0, textX),
        y: max(0, textY),
        color: textColor,
      );
    } catch (_) {}
  }

  /// Get dominant background color around a text region.
  static img.ColorRgb8 _getDominantBackgroundColor(img.Image image, TextRegion region) {
    int r = 0, g = 0, b = 0;
    int count = 0;

    final sampleSize = 10;
    final xStart = max(0, region.left - sampleSize);
    final yStart = max(0, region.top - sampleSize);
    final xEnd = min(image.width, region.right + sampleSize);
    final yEnd = min(image.height, region.bottom + sampleSize);

    for (int y = yStart; y < yEnd; y++) {
      for (int x = xStart; x < xEnd; x++) {
        if (x < region.left || x >= region.right || y < region.top || y >= region.bottom) {
          final pixel = image.getPixel(x, y);
          r += pixel.r.toInt();
          g += pixel.g.toInt();
          b += pixel.b.toInt();
          count++;
        }
      }
    }

    if (count > 0) {
      return img.ColorRgb8(r ~/ count, g ~/ count, b ~/ count);
    }
    return img.ColorRgb8(255, 255, 255);
  }

  /// Replace text in image with translations.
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

    final editedBytes = img.encodePng(image);
    await File(outputPath).writeAsBytes(editedBytes);
  }

  /// Clean image by removing all text regions.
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

    final cleanedBytes = img.encodePng(image);
    await File(outputPath).writeAsBytes(cleanedBytes);
  }
}

/// Represents a detected text region in an image.
class TextRegion {
  final int left;
  final int top;
  final int right;
  final int bottom;
  final String? detectedText;
  final String? regionType; // 'bubble', 'name', 'narration'

  const TextRegion({
    required this.left,
    required this.top,
    required this.right,
    required this.bottom,
    this.detectedText,
    this.regionType,
  });

  int get width => right - left;
  int get height => bottom - top;
}
