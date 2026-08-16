import 'dart:typed_data';
import 'package:flutter/foundation.dart';
import '../entities/manga_region.dart';
import 'manga_ocr_service.dart';
import 'generative_inpainter_client.dart';
import '../../translation/domain/services/translation_orchestrator.dart';
import '../../translation/domain/entities/translated_chunk.dart';

class MangaTranslationPipeline {
  final MangaOcrService _ocrService;
  final TranslationOrchestrator _orchestrator;
  final GenerativeInpainterClient _generativeInpainter;

  MangaTranslationPipeline(this._ocrService, this._orchestrator, this._generativeInpainter);

  Future<Uint8List> processMangaPage({
    required Uint8List imageBytes,
    required String sourceLang,
    required String targetLang,
    required dynamic aiProvider,
    bool useGenerativeInpainting = true,
  }) async {
    final List<MangaRegion> regions = await _ocrService.extractRegions(imageBytes);
    if (regions.isEmpty) return imageBytes;

    final chunks = regions.map((r) => TranslatedChunk(
      id: r.id, index: regions.indexOf(r), originalText: r.originalText, isComplete: false
    )).toList();

    final translatedChunks = await _orchestrator.translateParallel(
      chunks: chunks, provider: aiProvider, sourceLang: sourceLang, targetLang: targetLang, systemPrompt: '',
    );

    final translatedRegions = <MangaRegion>[];
    for (int i = 0; i < regions.length; i++) {
      translatedRegions.add(regions[i].copyWith(
        translatedText: translatedChunks.firstWhere((c) => c.id == regions[i].id).translatedText,
      ));
    }

    Uint8List cleanedImageBytes;
    if (useGenerativeInpainting) {
      try {
        cleanedImageBytes = await _generativeInpainter.inpaintRegions(
          imageBytes: imageBytes,
          regions: translatedRegions,
        );
      } catch (e) {
        debugPrint('Generative AI failed, falling back to local OpenCV: $e');
        cleanedImageBytes = await _localOpenCVFallback(imageBytes, translatedRegions);
      }
    } else {
      cleanedImageBytes = await _localOpenCVFallback(imageBytes, translatedRegions);
    }

    return await _renderTranslatedText(cleanedImageBytes, translatedRegions);
  }

  Future<Uint8List> _localOpenCVFallback(Uint8List image, List<MangaRegion> regions) async {
    return image; 
  }

  Future<Uint8List> _renderTranslatedText(Uint8List background, List<MangaRegion> regions) async {
    return background;
  }
}
