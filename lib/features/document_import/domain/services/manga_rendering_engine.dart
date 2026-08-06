import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:image/image.dart' as img;
import 'manga_architecture.dart';

/// Independent rendering engine that consumes MangaRegion objects
/// and produces RenderedPage outputs.
class MangaRenderingEngine {
  final ui.ParagraphBuilder _paragraphBuilder;
  final ui.ParagraphStyle _paragraphStyle;

  MangaRenderingEngine()
      : _paragraphBuilder = ui.ParagraphBuilder(
          ui.ParagraphStyle(
            textDirection: ui.TextDirection.rtl,
            fontSize: 24.0,
            fontFamily: 'NotoSansArabic',
          )),
        _paragraphStyle = ui.ParagraphStyle(
          textDirection: ui.TextDirection.rtl,
          fontSize: 24.0,
          fontFamily: 'NotoSansArabic',
        );

  /// Renders a single page with all its regions
  Future<RenderedPage> renderPage({
    required String imagePath,
    required List<MangaRegion> regions,
    required int pageNumber,
  }) async {
    // 1. Load the base image
    final imageBytes = await File(imagePath).readAsBytes();
    final image = img.decodeImage(imageBytes);
    if (image == null) throw Exception('Failed to load image');

    // 2. Create a canvas for rendering
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);

    // 3. Render each region
    for (final region in regions) {
      if (region.type == RegionType.speechBubble) {
        _renderSpeechBubble(canvas, region);
      }
    }

    // 4. Finalize and save
    final picture = recorder.endRecording();
    final renderedImage = await picture.toImage(
      image.width,
      image.height,
    );

    final outputPath = '${Directory.systemTemp.path}/rendered_page_$pageNumber.png';
    final pngBytes = await renderedImage.toByteData(format: ui.ImageByteFormat.png);
    await File(outputPath).writeAsBytes(pngBytes!.buffer.asUint8List());

    return RenderedPage(
      pageNumber: pageNumber,
      imagePath: outputPath,
      regions: regions,
    );
  }

  /// Renders a single speech bubble with proper text layout
  void _renderSpeechBubble(ui.Canvas canvas, MangaRegion region) {
    // 1. Create paragraph with RTL text
    _paragraphBuilder.clear();
    _paragraphBuilder.pushStyle(_paragraphStyle);
    _paragraphBuilder.addText(region.translatedText);
    final paragraph = _paragraphBuilder.build();

    // 2. Layout the text
    paragraph.layout(ui.ParagraphConstraints(width: region.width));

    // 3. Draw the text
    canvas.save();
    canvas.translate(region.x, region.y);
    if (region.isSlanted) {
      canvas.rotate(region.rotationAngle);
    }
    canvas.drawParagraph(paragraph, ui.Offset.zero);
    canvas.restore();
  }
}
