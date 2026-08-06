import 'dart:io';
import 'package:image/image.dart' as img;
import 'manga_architecture.dart';
import 'interfaces.dart';
import 'manga_rendering_engine.dart';

/// Complete manga translation pipeline
class MangaTranslationPipeline {
  final MangaRenderingEngine _renderer;
  final InpaintingEngine _inpainter;
  final OcrBackend _ocr;

  MangaTranslationPipeline({
    MangaRenderingEngine? renderer,
    InpaintingEngine? inpainter,
    OcrBackend? ocr,
  })  : _renderer = renderer ?? MangaRenderingEngine(),
        _inpainter = inpainter ?? OpenCVInpainter(),
        _ocr = ocr ?? MLKitOcrEngine();

  /// Processes a manga page through the full pipeline
  Future<RenderedPage> processPage(String imagePath) async {
    // 1. Detect regions
    final regionsData = await _ocr.detectRegions(imagePath);

    // 2. Clean regions
    for (final region in regionsData) {
      await _inpainter.cleanRegion(
        imagePath: imagePath,
        x: region['box'][0],
        y: region['box'][1],
        width: region['box'][2],
        height: region['box'][3],
      );
    }

    // 3. Render
    return await _renderer.renderPage(
      imagePath: imagePath,
      regions: regionsData.map((r) => MangaRegion.fromJson(r)).toList(),
      pageNumber: 1,
    );
  }
}
