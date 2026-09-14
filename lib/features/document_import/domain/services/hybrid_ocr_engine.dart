import '../../../../core/debug/debug_log.dart';
import 'google_vision_ocr_engine.dart';
import 'interfaces.dart';

/// Adapter exposing the hybrid engine through the [OcrBackend] interface,
/// so pipelines that only know [OcrBackend] also get Lens-style coverage:
/// cloud Vision when an API key is set, otherwise all 5 on-device ML Kit
/// scripts (free, no key).
class HybridOcrAdapter implements OcrBackend {
  final HybridOcrEngine _engine;

  HybridOcrAdapter({
    GoogleVisionOcrEngine? vision,
    required Future<List<Map<String, dynamic>>> Function(String path)
    onDeviceOcr,
  }) : _engine = HybridOcrEngine(vision: vision, onDeviceOcr: onDeviceOcr);

  @override
  Future<List<Map<String, dynamic>>> detectRegions(String imagePath) {
    return _engine.detectRegions(imagePath);
  }
}

/// Hybrid OCR: tries Google Cloud Vision (the engine behind Google Lens)
/// first; when no API key is configured or the network call fails, falls
/// back to the on-device ML Kit recognizer.
///
/// This mirrors how Google Lens works on-device: cloud OCR for anything
/// (handwriting, 40+ languages), local models when offline.
class HybridOcrEngine {
  final GoogleVisionOcrEngine _vision;
  final Future<List<Map<String, dynamic>>> Function(String path) _onDeviceOcr;

  HybridOcrEngine({
    GoogleVisionOcrEngine? vision,
    required Future<List<Map<String, dynamic>>> Function(String path)
    onDeviceOcr,
  }) : _vision = vision ?? GoogleVisionOcrEngine(),
       _onDeviceOcr = onDeviceOcr;

  /// Returns regions in the shared map format:
  /// {'text': String, 'box': [left, top, width, height]}
  Future<List<Map<String, dynamic>>> detectRegions(
    String imagePath, {
    List<String> languageHints = const ['ja', 'en', 'zh', 'ko', 'hi', 'fa'],
  }) async {
    final visionRegions = await _vision.detectRegions(
      imagePath,
      languageHints: languageHints,
    );

    if (visionRegions.isNotEmpty) {
      dlog(
        'HYBRID-OCR',
        'Using Google Vision (${visionRegions.length} regions)',
      );
      return visionRegions
          .map(
            (r) => {
              'text': r.text,
              'box': [r.left, r.top, r.width, r.height],
            },
          )
          .toList();
    }

    dlog('HYBRID-OCR', 'Vision unavailable/empty — falling back to ML Kit');
    return _onDeviceOcr(imagePath);
  }
}
