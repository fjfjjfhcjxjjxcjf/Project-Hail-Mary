import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

import '../models/manga_architecture.dart';

/// Enhanced OCR engine for manga pages — runs ALL free ML Kit scripts in
/// parallel (latin, chinese, devanagiri, japanese, korean) like Google Lens,
/// with orientation detection and region classification.
class MangaOcrEngine {
  final Map<TextRecognitionScript, TextRecognizer> _recognizers = {};

  MangaOcrEngine() {
    for (final script in TextRecognitionScript.values) {
      _recognizers[script] = TextRecognizer(script: script);
    }
  }

  /// Detects text regions (all scripts, deduplicated) with orientation.
  Future<List<MangaRegion>> detectTextRegions(String imagePath) async {
    final inputImage = InputImage.fromFilePath(imagePath);

    final results = await Future.wait([
      for (final recognizer in _recognizers.values)
        recognizer.processImage(inputImage),
    ]);

    final seen = <String>{};
    final regions = <MangaRegion>[];

    for (final recognized in results) {
      for (final block in recognized.blocks) {
        final rect = block.boundingBox;
        if (rect.width < 10 || rect.height < 10) continue;
        final key =
            '${rect.left ~/ 20}_${rect.top ~/ 20}_${rect.width ~/ 40}_${rect.height ~/ 40}';
        if (seen.contains(key)) continue;
        seen.add(key);

        final isSlanted = _detectOrientation(block);
        regions.add(
          MangaRegion(
            id: 'ocr_${rect.left}_${rect.top}',
            type: _classifyRegion(block.text),
            x: rect.left.toDouble(),
            y: rect.top.toDouble(),
            width: rect.width.toDouble(),
            height: rect.height.toDouble(),
            originalText: block.text.trim(),
            translatedText: '', // Will be filled by translation service
            isSlanted: isSlanted,
            rotationAngle: isSlanted ? _estimateAngle(block) : 0.0,
          ),
        );
      }
    }
    return regions;
  }

  /// Detects if text is slanted (vertical or at angle)
  bool _detectOrientation(TextBlock block) {
    return block.lines.any((line) => line.angle != 0);
  }

  /// Estimates rotation angle for slanted text
  double _estimateAngle(TextBlock block) {
    final angles = block.lines.map((line) => line.angle ?? 0.0).toList();
    if (angles.isEmpty) return 0.0;
    return angles.reduce((a, b) => a + b) / angles.length;
  }

  /// Classifies text region type (speech bubble, narration, etc.)
  RegionType _classifyRegion(String text) {
    if (text.length < 10) return RegionType.sfx;
    if (text.contains('...')) return RegionType.narration;
    return RegionType.speechBubble;
  }

  void dispose() {
    for (final recognizer in _recognizers.values) {
      recognizer.close();
    }
    _recognizers.clear();
  }
}
