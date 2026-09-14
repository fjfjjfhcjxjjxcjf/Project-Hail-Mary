import '../../domain/entities/document_block.dart';

/// Result of OCR processing on a single block/region.
class OcrResult {
  final String text;
  final double confidence;
  final List<OcrBlock> blocks;
  final List<OcrLine> lines;

  const OcrResult({
    required this.text,
    required this.confidence,
    this.blocks = const [],
    this.lines = const [],
  });
}

class OcrBlock {
  final String text;
  final double confidence;
  final double x, y, width, height;

  const OcrBlock({
    required this.text,
    required this.confidence,
    required this.x,
    required this.y,
    required this.width,
    required this.height,
  });
}

class OcrLine {
  final String text;
  final double confidence;
  final double x, y, width, height;
  final bool isVertical;

  const OcrLine({
    required this.text,
    required this.confidence,
    required this.x,
    required this.y,
    required this.width,
    required this.height,
    this.isVertical = false,
  });
}

/// Abstract OCR engine interface.
/// Implementations can use ML Kit, Tesseract, or cloud APIs.
abstract class OcrEngine {
  String get name;
  bool get isAvailable;

  /// Initialize the OCR engine
  Future<void> initialize();

  /// Recognize text in an image file
  Future<OcrResult> recognizeFromFile(String imagePath);

  /// Recognize text in image bytes
  Future<OcrResult> recognizeFromBytes(
    List<int> imageBytes, {
    String? mimeType,
  });

  /// Close the engine and free resources
  Future<void> close();
}
