import 'dart:io';
import 'dart:math';
import 'dart:typed_data';
import 'package:image/image.dart' as img;

/// Handles editing images to replace original text with translated text.
/// Used for manga, comics, and other image-based documents.
class ImageEditor {
  /// Remove text from an image and replace it with translated text.
  ///
  /// [imagePath] - Path to the original image file
  /// [textRegions] - List of regions where text was detected
  /// [translatedTexts] - List of translated texts corresponding to each region
  /// [outputPath] - Path to save the edited image
  static Future<void> replaceTextInImage({
    required String imagePath,
    required List<TextRegion> textRegions,
    required List<String> translatedTexts,
    required String outputPath,
  }) async {
    // Load the image
    final bytes = await File(imagePath).readAsBytes();
    final image = img.decodeImage(bytes);
    if (image == null) throw Exception('Failed to load image');

    // Process each text region
    for (int i = 0; i < textRegions.length && i < translatedTexts.length; i++) {
      final region = textRegions[i];
      final translatedText = translatedTexts[i];

      // Step 1: Remove the original text region (paint over with sampled background)
      _removeTextRegion(image, region);

      // Step 2: Add the translated text
      _addTranslatedText(image, region, translatedText);
    }

    // Save the edited image
    final editedBytes = img.encodePng(image);
    await File(outputPath).writeAsBytes(editedBytes);
  }

  /// Remove text from a specific region by painting over it
  /// with a sampled dominant background color.
  static void _removeTextRegion(img.Image image, TextRegion region) {
    final bgColor = _getDominantBackgroundColor(image, region);
    final top = min(region.top, image.height - 1);
    final left = min(region.left, image.width - 1);
    final right = min(region.right, image.width);
    final bottom = min(region.bottom, image.height);
    for (int y = top; y < bottom; y++) {
      for (int x = left; x < right; x++) {
        image.setPixel(x, y, bgColor);
      }
    }
  }

  /// Add translated text to a specific region.
  /// Calculates font size based on region height, selects contrasting color.
  static void _addTranslatedText(img.Image image, TextRegion region, String text) {
    if (text.trim().isEmpty) return;

    // Calculate font size based on region height
    final calculatedFontSize = (region.height * 0.6).clamp(8.0, 24.0).toInt();

    // Choose text color based on background brightness
    final bgColor = _getDominantBackgroundColor(image, region);
    final brightness = (bgColor.r.toDouble() * 299 + bgColor.g.toDouble() * 587 + bgColor.b.toDouble() * 114) / 1000;
    final textColor = brightness > 128
        ? img.ColorRgb8(0, 0, 0)      // Dark text on light bg
        : img.ColorRgb8(255, 255, 255); // Light text on dark bg

    // Estimate text width and center it in the region
    final approxCharWidth = calculatedFontSize * 0.6;
    final textWidth = text.length * approxCharWidth;
    final textX = region.left + max(0, (region.width - textWidth) ~/ 2);
    final textY = region.top + max(0, (region.height - calculatedFontSize) ~/ 2);

    // Draw text using the built-in default font
    img.drawString(
      image,
      text,
      font: img.arial24,
      x: max(0, textX).toInt(),
      y: max(0, textY).toInt(),
      color: textColor,
    );
  }

  /// Get the dominant background color around a text region.
  /// Samples pixels from a border around the region to determine
  /// what color fills the region when text is removed.
  static img.ColorRgb8 _getDominantBackgroundColor(img.Image image, TextRegion region) {
    int r = 0, g = 0, b = 0;
    int count = 0;

    // Sample pixels from a border around the region
    final sampleSize = 10;
    final xStart = max(0, region.left - sampleSize);
    final yStart = max(0, region.top - sampleSize);
    final xEnd = min(image.width, region.right + sampleSize);
    final yEnd = min(image.height, region.bottom + sampleSize);

    for (int y = yStart; y < yEnd; y++) {
      for (int x = xStart; x < xEnd; x++) {
        // Only sample OUTSIDE the text region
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
    return img.ColorRgb8(255, 255, 255); // Fallback to white
  }

  /// Clean up an image by removing all text regions.
  /// Used for manga/comic pages where we want to remove all text
  /// before adding translations.
  static Future<void> cleanImage({
    required String imagePath,
    required List<TextRegion> textRegions,
    required String outputPath,
  }) async {
    final bytes = await File(imagePath).readAsBytes();
    final image = img.decodeImage(bytes);
    if (image == null) throw Exception('Failed to load image');

    // Remove all text regions
    for (final region in textRegions) {
      _removeTextRegion(image, region);
    }

    // Save the cleaned image
    final cleanedBytes = img.encodePng(image);
    await File(outputPath).writeAsBytes(cleanedBytes);
  }
}

/// Represents a region in an image where text was detected.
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
