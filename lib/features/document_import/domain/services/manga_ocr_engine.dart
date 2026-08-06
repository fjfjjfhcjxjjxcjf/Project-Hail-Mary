import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

/// Enhanced OCR engine for manga pages with advanced orientation detection
class MangaOcrEngine {
  final TextRecognizer _recognizer;

  MangaOcrEngine()
      : _recognizer = TextRecognizer(
          script: TextRecognitionScript.latinAndJapanese,
        );

  /// Detects text regions with orientation awareness
  Future<List<MangaTextRegion>> detectTextRegions(String imagePath) async {
    final inputImage = InputImage.fromFilePath(imagePath);
    final recognizedText = await _recognizer.processImage(inputImage);

    return recognizedText.blocks.map((block) {
      final rect = block.boundingBox;
      final isSlanted = _detectOrientation(block);

      return MangaTextRegion(
        id: 'ocr_${rect.left}_${rect.top}',
        type: _classifyRegion(block.text),
        x: rect.left.toDouble(),
        y: rect.top.toDouble(),
        width: rect.width.toDouble(),
        height: rect.height.toDouble(),
        originalText: block.text,
        translatedText: '', // Will be filled by translation service
        isSlanted: isSlanted,
        rotationAngle: isSlanted ? _estimateAngle(block) : 0.0,
      );
    }).toList();
  }

  /// Detects if text is slanted (vertical or at angle)
  bool _detectOrientation(TextBlock block) {
    // Advanced orientation detection logic
    // Checks for vertical text or significant angle
    return block.lines.any((line) => line.angle != 0);
  }

  /// Estimates rotation angle for slanted text
  double _estimateAngle(TextBlock block) {
    // Calculate average angle of all lines in the block
    final angles = block.lines.map((line) => line.angle).toList();
    return angles.reduce((a, b) => a + b) / angles.length;
  }

  /// Classifies text region type (speech bubble, narration, etc.)
  RegionType _classifyRegion(String text) {
    // Simple classification based on text length and content
    if (text.length < 10) return RegionType.sfx;
    if (text.contains('...')) return RegionType.narration;
    return RegionType.speechBubble;
  }

  void dispose() {
    _recognizer.close();
  }
}
