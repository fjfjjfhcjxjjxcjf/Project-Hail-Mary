import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

import 'interfaces.dart';

/// On-device OCR backend — runs ALL free ML Kit scripts in parallel
/// (latin, chinese, devanagiri, japanese, korean) exactly like Google Lens
/// offline, deduplicating overlapping blocks.
class MLKitOcrEngine implements OcrBackend {
  final Map<TextRecognitionScript, TextRecognizer> _recognizers = {};

  @override
  Future<List<Map<String, dynamic>>> detectRegions(String imagePath) async {
    final inputImage = InputImage.fromFilePath(imagePath);

    if (_recognizers.isEmpty) {
      for (final script in TextRecognitionScript.values) {
        _recognizers[script] = TextRecognizer(script: script);
      }
    }

    final results = await Future.wait([
      for (final recognizer in _recognizers.values)
        recognizer.processImage(inputImage),
    ]);

    final seen = <String>{};
    final regions = <Map<String, dynamic>>[];
    for (final recognized in results) {
      for (final block in recognized.blocks) {
        final rect = block.boundingBox;
        if (rect.width < 10 || rect.height < 10) continue;
        final key =
            '${rect.left ~/ 20}_${rect.top ~/ 20}_${rect.width ~/ 40}_${rect.height ~/ 40}';
        if (seen.contains(key)) continue;
        seen.add(key);
        regions.add({
          'text': block.text.trim(),
          'box': [rect.left, rect.top, rect.width, rect.height],
        });
      }
    }
    return regions;
  }

  void dispose() {
    for (final recognizer in _recognizers.values) {
      recognizer.close();
    }
    _recognizers.clear();
  }
}
