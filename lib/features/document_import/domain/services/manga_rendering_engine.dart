import 'dart:io';
import 'dart:ui' as ui;

import 'package:image/image.dart' as img;

import '../models/manga_architecture.dart';

/// Independent rendering engine that consumes MangaRegion objects
/// and produces RenderedPage outputs.
class MangaRenderingEngine {
  MangaRenderingEngine();

  /// Renders a single page with all its regions
  Future<RenderedPage> renderPage({
    required String imagePath,
    required List<MangaRegion> regions,
    required int pageNumber,
  }) async {
    final imageBytes = await File(imagePath).readAsBytes();
    final image = img.decodeImage(imageBytes);
    if (image == null) throw Exception('Failed to load image');

    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);

    for (final region in regions) {
      if (region.type == RegionType.speechBubble) {
        _renderSpeechBubble(canvas, region);
      }
    }

    final picture = recorder.endRecording();
    final renderedImage = await picture.toImage(image.width, image.height);

    final outputPath =
        '${Directory.systemTemp.path}/rendered_page_$pageNumber.png';
    final pngBytes = await renderedImage.toByteData(
      format: ui.ImageByteFormat.png,
    );
    if (pngBytes == null) throw Exception('Failed to encode PNG');
    await File(outputPath).writeAsBytes(pngBytes.buffer.asUint8List());

    return RenderedPage(
      pageNumber: pageNumber,
      imagePath: outputPath,
      regions: regions,
    );
  }

  /// Renders a single speech bubble with proper text layout
  void _renderSpeechBubble(ui.Canvas canvas, MangaRegion region) {
    final textPainter = ui.ParagraphBuilder(
      ui.ParagraphStyle(
        textDirection: ui.TextDirection.rtl,
        fontSize: 24.0,
        fontFamily: 'NotoSansArabic',
        maxLines: null,
      ),
    )..addText(region.translatedText);

    final paragraph = textPainter.build();
    paragraph.layout(ui.ParagraphConstraints(width: region.width));

    canvas.save();
    canvas.translate(region.x, region.y);
    if (region.isSlanted) {
      canvas.rotate(region.rotationAngle);
    }
    canvas.drawParagraph(paragraph, ui.Offset.zero);
    canvas.restore();
  }
}
