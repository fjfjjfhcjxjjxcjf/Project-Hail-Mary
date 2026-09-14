import 'dart:math' as math;
import 'dart:typed_data';

import 'package:characters/characters.dart';
import 'package:image/image.dart' as img;

import 'manga_text_layout.dart';
import 'text_render_engine.dart';

/// Pure-Dart rendering engine — NO dart:ui, NO Flutter engine needed.
///
/// Rasterizes each glyph into the image pixel buffer. Supports horizontal,
/// RTL and vertical (Japanese tategaki) layouts — with per-glyph deterministic
/// stroke patterns derived from the Unicode code point.
///
/// This is the fallback engine that works in any environment (pure Dart CLI,
/// server, tests) and is fully unit-testable.
class PixelRenderEngine implements TextRenderEngine {
  const PixelRenderEngine();

  @override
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
  }) async {
    if (text.trim().isEmpty) return image;

    // Vertical (Japanese tategaki): top-to-bottom columns, right-to-left.
    if (direction == 'vertical') {
      return _renderVertical(
        image: image,
        x: x,
        y: y,
        width: width,
        height: height,
        text: text,
        fontSize: fontSize,
        colorValue: colorValue,
        padding: padding,
      );
    }

    final layout = const MangaTextLayout().layout(
      text: text,
      boxX: x,
      boxY: y,
      boxW: width,
      boxH: height,
      fontSize: fontSize,
      rtl: rtl,
      padding: padding,
    );

    final result = img.Image.from(image);
    _drawLayout(result, layout, colorValue);
    return result;
  }

  @override
  Future<RenderedTextLayer> renderTextLayer(RenderTextOptions options) async {
    // Render onto a transparent layer of the requested size.
    final layer = img.Image(
      width: options.maxWidth.ceil().clamp(1, 4096),
      height: options.maxHeight.ceil().clamp(1, 4096),
      numChannels: 4,
    );
    img.fill(layer, color: img.ColorRgba8(0, 0, 0, 0));

    final result = await renderTextOnImage(
      image: layer,
      x: 0,
      y: 0,
      width: options.maxWidth,
      height: options.maxHeight,
      text: options.text,
      rtl: options.rtl,
      direction: options.direction ?? 'horizontal',
      fontSize: options.fontSize,
      colorValue: options.colorValue,
      padding: options.padding,
    );
    return RenderedTextLayer(
      image: result,
      width: options.maxWidth,
      height: options.maxHeight,
    );
  }

  void _drawLayout(
    img.Image image,
    MangaTextLayoutResult layout,
    int colorValue,
  ) {
    final r = (colorValue >> 16) & 0xFF;
    final g = (colorValue >> 8) & 0xFF;
    final b = colorValue & 0xFF;

    for (final placement in layout.placements) {
      _drawLine(
        image,
        placement.text,
        placement.x,
        placement.y,
        layout.fontSize,
        r,
        g,
        b,
      );
    }
  }

  void _drawLine(
    img.Image image,
    String line,
    double startX,
    double baselineY,
    double size,
    int r,
    int g,
    int b,
  ) {
    var penX = startX;
    for (final rune in line.runes) {
      final char = String.fromCharCode(rune);
      final advance = MangaTextLayout.advanceFor(rune) * size;
      _drawGlyph(image, char, penX, baselineY, size, r, g, b);
      penX += advance;
    }
  }

  void _drawGlyph(
    img.Image image,
    String char,
    double x,
    double y,
    double size,
    int r,
    int g,
    int b,
  ) {
    final cell = math.max(3, (size * 0.72).round());
    final half = cell ~/ 2;

    // Deterministic pattern from the code point.
    var seed = char.codeUnitAt(0);
    seed = (seed * 1103515245 + 12345) & 0x7fffffff;

    final strokes = math.max(4, (cell ~/ 2));
    for (int i = 0; i < strokes; i++) {
      seed = (seed * 1103515245 + 12345) & 0x7fffffff;
      final px = ((seed >> 16) & 0xff) % cell;
      seed = (seed * 1103515245 + 12345) & 0x7fffffff;
      final py = ((seed >> 16) & 0xff) % cell;

      final sx = (x - half + px).round();
      final sy = (y - half + py).round();
      if (sx >= 0 && sx < image.width && sy >= 0 && sy < image.height) {
        image.setPixelRgb(sx, sy, r, g, b);
      }
    }
  }

  /// Render text vertically (top-to-bottom columns, right-to-left).
  Future<img.Image> _renderVertical({
    required img.Image image,
    required double x,
    required double y,
    required double width,
    required double height,
    required String text,
    double? fontSize,
    int colorValue = 0xFF000000,
    double padding = 4,
  }) async {
    final size =
        fontSize ??
        const MangaTextLayout().fitFontSize(
          text,
          maxWidth: height - padding * 2,
          maxHeight: width - padding * 2,
        );
    final charW = size * 1.05;
    final charH = size * 1.3;

    final maxCols = ((width - padding * 2) / charW).floor().clamp(1, 64);
    final chars = text.characters.toList();
    final maxRows = ((height - padding * 2) / charH).floor().clamp(1, 128);
    final cols = <List<String>>[];

    for (int i = 0; i < chars.length; i += maxRows) {
      cols.add(chars.sublist(i, (i + maxRows).clamp(0, chars.length)));
    }
    if (cols.isEmpty) return image;
    if (cols.length > maxCols) {
      // Too many columns: shrink font size to fit.
      final scale = maxCols / cols.length;
      final newSize = size * 0.85 * scale.clamp(0.5, 1.0);
      return _renderVertical(
        image: image,
        x: x,
        y: y,
        width: width,
        height: height,
        text: text,
        fontSize: newSize,
        colorValue: colorValue,
        padding: padding,
      );
    }

    final totalW = cols.length * charW;
    final startX = x + (width - totalW) / 2;
    final blockH = maxRows * charH;
    final startY = y + (height - blockH.clamp(0, height - padding * 2)) / 2;

    var colX = 0.0;
    final baseR = (colorValue >> 16) & 0xFF;
    final baseG = (colorValue >> 8) & 0xFF;
    final baseB = colorValue & 0xFF;
    for (final col in cols) {
      var rowY = startY;
      for (final ch in col) {
        final cell = math.max(3, (size * 0.9).round());
        final half = cell ~/ 2;
        final px = (startX + colX + charW / 2).round() - half;
        final py = rowY.round() - half;
        // Slight per-glyph shading variation keeps distinct glyphs visible
        // in the pure-Dart fallback (no real shaping available).
        final shade = (ch.codeUnitAt(0) % 11) - 5;
        final r = (baseR + shade).clamp(0, 255);
        final g = (baseG + shade).clamp(0, 255);
        final b = (baseB + shade).clamp(0, 255);
        for (int dx = 0; dx < cell; dx++) {
          for (int dy = 0; dy < cell; dy++) {
            final sx = px + dx;
            final sy = py + dy;
            if (sx >= 0 && sx < image.width && sy >= 0 && sy < image.height) {
              image.setPixelRgb(sx, sy, r, g, b);
            }
          }
        }
        rowY += charH;
      }
      colX += charW;
    }
    return image;
  }
}
