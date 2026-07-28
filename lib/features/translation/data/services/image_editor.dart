import 'dart:io';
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

      // Remove the original text region (paint over with background color)
      _removeTextRegion(image, region);

      // Add the translated text
      _addTranslatedText(image, region, translatedText);
    }

    // Save the edited image
    final editedBytes = img.encodePng(image);
    await File(outputPath).writeAsBytes(editedBytes);
  }

  /// Remove text from a specific region by painting over it.
  static void _removeTextRegion(img.Image image, TextRegion region) {
    // Simple approach: fill the region with white (background)
    // More advanced: use inpainting to reconstruct the background
    for (int y = region.top; y < region.bottom && y < image.height; y++) {
      for (int x = region.left; x < region.right && x < image.width; x++) {
        // Set pixel to white (background)
        image.setPixel(x, y, img.ColorRgb8(255, 255, 255));
      }
    }
  }

  /// Add translated text to a specific region.
  static void _addTranslatedText(img.Image image, TextRegion region, String text) {
    // Calculate font size based on region height
    final fontSize = (region.height * 0.6).clamp(8.0, 24.0);
    
    // Choose text color based on background (simple heuristic)
    final textColor = _getContrastColor(image, region);
    
    // Draw text centered in the region
    final textWidth = text.length * (fontSize * 0.6);
    final textX = region.left + (region.width - textWidth) ~/ 2;
    final textY = region.top + (region.height - fontSize) ~/ 2;
    
    // Draw the text (simplified - would use proper font rendering in production)
    img.drawString(
      image,
      text,
      font: img.arial24,
      x: textX.round(),
      y: textY.round(),
      color: textColor,
    );
  }

  /// Get a contrasting text color for the background.
  static img.ColorRgb8 _getContrastColor(img.Image image, TextRegion region) {
    // Sample the background color around the region
    int r = 0, g = 0, b = 0;
    int count = 0;
    
    // Sample pixels around the border
    for (int x = region.left; x < region.right; x += 5) {
      for (int y = region.top; y < region.bottom; y += 5) {
        if (x >= 0 && x < image.width && y >= 0 && y < image.height) {
          final pixel = image.getPixel(x, y);
          r += pixel.r.toInt();
          g += pixel.g.toInt();
          b += pixel.b.toInt();
          count++;
        }
      }
    }
    
    if (count > 0) {
      r ~/= count;
      g ~/= count;
      b ~/= count;
    }
    
    // Return black or white based on brightness
    final brightness = (r * 299 + g * 587 + b * 114) / 1000;
    return brightness > 128 ? img.ColorRgb8(0, 0, 0) : img.ColorRgb8(255, 255, 255);
  }

  /// Clean up an image by removing all text regions.
  /// Used for manga/comic pages where we want to remove all text before adding translations.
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

  const TextRegion({
    required this.left,
    required this.top,
    required this.right,
    required this.bottom,
    this.detectedText,
  });

  int get width => right - left;
  int get height => bottom - top;
}
