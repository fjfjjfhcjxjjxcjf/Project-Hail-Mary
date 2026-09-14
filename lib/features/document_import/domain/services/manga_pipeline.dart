import 'dart:io';

import 'package:image/image.dart' as img;

import '../models/manga_architecture.dart';
import 'interfaces.dart';
import 'manga_rendering_engine.dart';
import 'opencv_inpainter.dart';
import 'mlkit_ocr_engine.dart';
import 'hybrid_ocr_engine.dart';

/// Complete manga translation pipeline
class MangaTranslationPipeline {
  final MangaRenderingEngine _renderer;
  final InpaintingEngine _inpainter;
  final OcrBackend _ocr;

  MangaTranslationPipeline({
    MangaRenderingEngine? renderer,
    InpaintingEngine? inpainter,
    OcrBackend? ocr,
  }) : _renderer = renderer ?? MangaRenderingEngine(),
       _inpainter = inpainter ?? OpenCVInpainter(),
       _ocr =
           ocr ??
           HybridOcrAdapter(
             onDeviceOcr: (path) => MLKitOcrEngine().detectRegions(path),
           );

  /// Processes a manga page through the full pipeline
  Future<RenderedPage> processPage(String imagePath) async {
    // 1. Detect regions
    final regionsData = await _ocr.detectRegions(imagePath);

    // 2. Clean regions
    for (final region in regionsData) {
      final box = region['box'] as List<dynamic>;
      await _inpainter.cleanRegion(
        imagePath: imagePath,
        x: (box[0] as num).toDouble(),
        y: (box[1] as num).toDouble(),
        width: (box[2] as num).toDouble(),
        height: (box[3] as num).toDouble(),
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
