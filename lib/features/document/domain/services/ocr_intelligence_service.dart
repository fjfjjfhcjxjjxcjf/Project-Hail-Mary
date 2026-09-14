import 'dart:typed_data';

import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

import '../entities/document_block.dart';

/// OCR Intelligence Service (Vol VII).
class OcrIntelligenceService {
  /// Recognize text in a page image.
  static Future<OcrResult> recognizePage({
    required String imagePath,
    required LanguagePreference language,
  }) async {
    final inputImage = InputImage.fromFilePath(imagePath);
    final textRecognizer = TextRecognizer();
    final recognizedText = await textRecognizer.processImage(inputImage);
    textRecognizer.close();

    final blocks = <DocumentBlock>[];
    for (final block in recognizedText.blocks) {
      final rect = block.boundingBox;
      if (rect == null) continue;
      blocks.add(
        DocumentBlock(
          id: 'block-${blocks.length}',
          type: BlockType.paragraph,
          text: block.text,
          boundingBox: BoundingBox(
            x: rect.left,
            y: rect.top,
            width: rect.width,
            height: rect.height,
          ),
        ),
      );
    }

    return OcrResult(
      blocks: blocks,
      confidence: 0.9,
      language: language,
      rawText: recognizedText.text,
    );
  }
}

class OcrResult {
  final List<DocumentBlock> blocks;
  final double confidence;
  final LanguagePreference language;
  final String rawText;

  const OcrResult({
    required this.blocks,
    required this.confidence,
    required this.language,
    required this.rawText,
  });
}

enum LanguagePreference {
  english('en'),
  persian('fa'),
  arabic('ar'),
  japanese('ja'),
  chinese('zh'),
  korean('ko'),
  russian('ru'),
  unknown('unknown');

  final String code;
  const LanguagePreference(this.code);
}
