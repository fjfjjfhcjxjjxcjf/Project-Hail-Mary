import 'dart:async';
import 'dart:io';
import 'package:image/image.dart' as img;
import '../../../document_import/domain/services/manga_render_engine_factory.dart';
import '../../../document_import/domain/services/text_render_engine.dart';

class TextRegion {
  final int left;
  final int top;
  final int right;
  final int bottom;
  final String detectedText;
  final String regionType;

  /// Text direction: 'horizontal' (default), 'vertical' (CJK tategaki),
  /// 'rtl' (Arabic/Persian/Hebrew right-to-left).
  final String direction;

  /// Estimated dominant font size of the original text (px).
  final double estimatedFontSize;

  /// Best-guess original font family ('serif', 'sans', 'mono', or null).
  final String? fontFamily;

  TextRegion({
    required this.left,
    required this.top,
    required this.right,
    required this.bottom,
    required this.detectedText,
    this.regionType = 'speechBubble',
    this.direction = 'horizontal',
    this.estimatedFontSize = 0,
    this.fontFamily,
  });

  int get width => right - left;
  int get height => bottom - top;

  /// True when the region is substantially taller than wide — typical of
  /// vertical Japanese manga text.
  bool get isVertical => height > width * 1.4;
}

/// Draws translated manga text directly onto the original page image,
/// keeping the original artwork intact and preserving the balloon shape.
class ImageEditor {
  ImageEditor({TextRenderEngine? engine})
      : _engine = engine ?? MangaRenderEngineFactory.engine;

  final TextRenderEngine _engine;

  /// Remove original text (inpaint) then draw translated text on the image.
  static Future<void> replaceTextInImage({
    required String imagePath,
    required List<TextRegion> textRegions,
    required List<String> translatedTexts,
    required String outputPath,
    bool keepSfx = false,
    bool rtl = false,
  }) {
    return ImageEditor()._replaceTextInImage(
      imagePath: imagePath,
      textRegions: textRegions,
      translatedTexts: translatedTexts,
      outputPath: outputPath,
      keepSfx: keepSfx,
      rtl: rtl,
    );
  }

  Future<void> _replaceTextInImage({
    required String imagePath,
    required List<TextRegion> textRegions,
    required List<String> translatedTexts,
    required String outputPath,
    bool keepSfx = false,
    bool rtl = false,
  }) async {
    final bytes = await File(imagePath).readAsBytes();
    final image = img.decodeImage(bytes);
    if (image == null) return;

    var working = image;

    // 1. Inpaint away every original text region (clean white fill).
    for (final region in textRegions) {
      img.fillRect(
        working,
        x1: region.left,
        y1: region.top,
        x2: region.right,
        y2: region.bottom,
        color: img.ColorRgb8(255, 255, 255),
      );
    }

    // 2. Draw each translated text inside its balloon rectangle at the
    //    original position, direction and font size (from OCR analysis).
    for (int i = 0; i < textRegions.length; i++) {
      final region = textRegions[i];
      if (keepSfx && region.regionType.toLowerCase() == 'sfx') continue;

      final text = i < translatedTexts.length
          ? translatedTexts[i]
          : region.detectedText;
      if (text.trim().isEmpty) continue;

      working = await _engine.renderTextOnImage(
        image: working,
        x: region.left.toDouble(),
        y: region.top.toDouble(),
        width: region.width.toDouble(),
        height: region.height.toDouble(),
        text: text,
        rtl: region.direction == 'rtl' || rtl,
        direction: region.direction,
        fontSize: region.estimatedFontSize > 0
            ? region.estimatedFontSize
            : null,
      );
    }

    final encoded = img.encodePng(working);
    await File(outputPath).writeAsBytes(encoded);
  }

  /// Clean image (inpaint text regions).
  static Future<void> cleanImage({
    required String imagePath,
    required List<TextRegion> textRegions,
    required String outputPath,
  }) {
    return ImageEditor()._cleanImage(
      imagePath: imagePath,
      textRegions: textRegions,
      outputPath: outputPath,
    );
  }

  Future<void> _cleanImage({
    required String imagePath,
    required List<TextRegion> textRegions,
    required String outputPath,
  }) async {
    final bytes = await File(imagePath).readAsBytes();
    final image = img.decodeImage(bytes);
    if (image == null) return;

    for (final region in textRegions) {
      img.fillRect(
        image,
        x1: region.left,
        y1: region.top,
        x2: region.right,
        y2: region.bottom,
        color: img.ColorRgb8(255, 255, 255),
      );
    }

    final encoded = img.encodePng(image);
    await File(outputPath).writeAsBytes(encoded);
  }
}
