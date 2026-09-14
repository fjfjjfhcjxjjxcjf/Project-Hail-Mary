import 'dart:io';

import 'package:logger/logger.dart';

import '../../domain/entities/document_block.dart';
import '../../domain/entities/document_page.dart';
import 'ocr_engine.dart';
import 'mlkit_ocr_engine.dart';

/// High-level OCR service that processes document pages.
class OcrService {
  final OcrEngine _engine;
  final Logger _logger = Logger(printer: PrettyPrinter(methodCount: 0));

  OcrService({OcrEngine? engine}) : _engine = engine ?? MlKitOcrEngine();

  /// Process a page image and return OCR results as DocumentBlocks.
  Future<List<DocumentBlock>> processPage({
    required String imagePath,
    required int pageNumber,
    required String sourceFormat,
  }) async {
    _logger.i('OCR processing page $pageNumber: $imagePath');

    final result = await _engine.recognizeFromFile(imagePath);

    final blocks = <DocumentBlock>[];
    int order = 0;

    for (final ocrBlock in result.blocks) {
      blocks.add(
        DocumentBlock(
          id: 'ocr-$pageNumber-${order}',
          type: _classifyBlockType(ocrBlock.text),
          role: BlockRole.text,
          text: ocrBlock.text,
          originalText: ocrBlock.text,
          boundingBox: BoundingBox(
            x: ocrBlock.x,
            y: ocrBlock.y,
            width: ocrBlock.width,
            height: ocrBlock.height,
          ),
          confidence: _mapConfidence(ocrBlock.confidence),
          readingOrder: order++,
          pageNumber: pageNumber,
        ),
      );
    }

    _logger.i('OCR found ${blocks.length} blocks on page $pageNumber');
    return blocks;
  }

  BlockType _classifyBlockType(String text) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return BlockType.unknown;
    // Very short text might be a caption or title
    if (trimmed.length < 30 && !trimmed.contains(' ')) return BlockType.title;
    return BlockType.paragraph;
  }

  ConfidenceLevel _mapConfidence(double confidence) {
    if (confidence >= 0.9) return ConfidenceLevel.high;
    if (confidence >= 0.7) return ConfidenceLevel.medium;
    if (confidence >= 0.5) return ConfidenceLevel.low;
    return ConfidenceLevel.none;
  }

  /// Initialize the underlying OCR engine
  Future<void> initialize() => _engine.initialize();

  /// Close the underlying OCR engine
  Future<void> close() => _engine.close();
}
