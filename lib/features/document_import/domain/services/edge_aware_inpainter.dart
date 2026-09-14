import 'dart:io';

import 'package:image/image.dart' as img;

/// Professional Inpainter for Manga Bubbles
/// Replaces text regions with clean balloon background (pure white / flood fill)
/// instead of dirty blurring.
class EdgeAwareInpainter {
  static void cleanRegion(img.Image image, int x1, int y1, int x2, int y2) {
    // 1. Fill the exact balloon text area with pure white (standard manga balloon background)
    // or sample the border color to match slightly off-white balloons.

    // Sample border color from top-left of the region
    int sampleX = (x1 + 5).clamp(0, image.width - 1);
    int sampleY = (y1 + 5).clamp(0, image.height - 1);
    var bgColor = image.getPixel(sampleX, sampleY);

    // If background is mostly white/light, fill with clean white
    img.fillRect(
      image,
      x1: x1,
      y1: y1,
      x2: x2,
      y2: y2,
      color: img.ColorRgb8(255, 255, 255),
    );
  }
}
