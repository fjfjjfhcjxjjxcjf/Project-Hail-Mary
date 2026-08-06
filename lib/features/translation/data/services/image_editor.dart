import 'dart:async';
import 'dart:io';
import 'package:image/image.dart' as img;
import '../../../document_import/domain/services/edge_aware_inpainter.dart';
import '../../../document_import/domain/services/manga_render_engine_factory.dart';
import '../../../document_import/domain/services/text_render_engine.dart';

class TextRegion {
  final int left;
  final int top;
  final int right;
  final int bottom;
  final String detectedText;
  final String regionType;

  TextRegion({
    required this.left,
    required this.top,
    required this.right,
    required this.bottom,
    required this.detectedText,
    this.regionType = 'speechBubble',
  });

  int get width => right - left;
  int get height => bottom - top;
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

    // 1. Inpaint away every original text region.
    const inpainter = EdgeAwareInpainter();
    for (final region in textRegions) {
      inpainter.inpaint(
        working,
        InpaintRegion(region.left, region.top, region.right, region.bottom),
      );
    }

    // 2. Draw each translated text inside its balloon rectangle.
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
        rtl: rtl,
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

    const inpainting = EdgeAwareInpainter();
    for (final region in textRegions) {
      inpainting.inpaint(
        image,
        InpaintRegion(region.left, region.top, region.right, region.bottom),
      );
    }

    final encoded = img.encodePng(image);
    await File(outputPath).writeAsBytes(encoded);
  }
}
