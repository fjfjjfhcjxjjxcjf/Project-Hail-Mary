import 'package:image/image.dart' as img;

/// A rendered text layer result: an RGBA image + placement info.
class RenderedTextLayer {
  final img.Image image;
  final double width;
  final double height;

  const RenderedTextLayer({
    required this.image,
    required this.width,
    required this.height,
  });
}

/// Options for a single text rendering operation.
class RenderTextOptions {
  final String text;
  final double maxWidth;
  final double maxHeight;
  final double fontSize;
  final bool rtl;
  final String? direction;
  final int colorValue;
  final double padding;

  const RenderTextOptions({
    required this.text,
    required this.maxWidth,
    required this.maxHeight,
    required this.fontSize,
    this.rtl = false,
    this.direction,
    this.colorValue = 0xFF000000,
    this.padding = 4,
  });
}

/// Abstract rendering engine. Business logic (fit, wrap, placement) lives
/// here and is fully testable without dart:ui. Implementations only rasterize.
abstract class TextRenderEngine {
  /// Render [text] into a transparent RGBA image layer of at most
  /// [maxWidth]x[maxHeight], wrapped and sized so it fits.
  Future<RenderedTextLayer> renderTextLayer(RenderTextOptions options);

  /// Render [text] centered inside (x, y, w, h) directly on [image]
  /// and return the composited result.
  ///
  /// [direction] ∈ {'horizontal','vertical','rtl'}: vertical renders
  /// top-to-bottom columns (Japanese tategaki); rtl right-aligns.
  Future<img.Image> renderTextOnImage({
    required img.Image image,
    required double x,
    required double y,
    required double width,
    required double height,
    required String text,
    bool rtl = false,
    String direction = 'horizontal',
    double? fontSize,
    int colorValue = 0xFF000000,
    double padding = 4,
  });
}
