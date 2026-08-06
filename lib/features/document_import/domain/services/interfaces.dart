/// Interface for inpainting regions (e.g., removing text).
/// Backend-agnostic: could be implemented via OpenCV, TFLite, or simple filling.
abstract class InpaintingEngine {
  Future<String> cleanRegion({
    required String imagePath,
    required double x,
    required double y,
    required double width,
    required double height,
  });
}

/// Interface for OCR/Balloon detection.
/// Backend-agnostic: could be MLKit, TFLite, or API-based.
abstract class OcrBackend {
  Future<List<Map<String, dynamic>>> detectRegions(String imagePath);
}
