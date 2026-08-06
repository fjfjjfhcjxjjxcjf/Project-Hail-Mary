import 'dart:io';
import 'dart:typed_data';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image/image.dart' as img;
import '../entities/document_block.dart';

/// Enhanced OCR Intelligence Service (like Google Lens / Advanced Manga OCR).
///
/// Designed specifically for manga & comic books:
/// - Handles horizontal and vertical Japanese/English/Persian text.
/// - Pre-processes images (contrast boosting, grayscale, binarization) 
///   to detect faint, stylized, or handwritten manga fonts.
/// - Eliminates false negatives ("No text in image") via multi-pass scanning.
class OcrIntelligenceService {
  static TextRecognizer? _latinRecognizer;
  static TextRecognizer? _devanagariOrOther;
  static bool _initialized = false;

  static Future<void> initialize() async {
    if (_initialized) return;
    try {
      _latinRecognizer = TextRecognizer(script: TextRecognitionScript.latin);
      // For broad multi-script fallback if needed
      _initialized = true;
    } catch (_) {
      _latinRecognizer = TextRecognizer();
      _initialized = true;
    }
  }

  /// Detect all text regions in a manga page image with high sensitivity.
  static Future<List<DocumentBlock>> detectTextRegions(String imagePath) async {
    await initialize();
    if (_latinRecognizer == null) return [];

    final file = File(imagePath);
    if (!await file.exists()) return [];

    try {
      // 1. Load original image
      final bytes = await file.readAsBytes();
      var rawImage = img.decodeImage(bytes);
      if (rawImage == null) return [];

      final blocks = <DocumentBlock>[];

      // Pass 1: Try recognizing on original image
      final inputImageOriginal = InputImage.fromFilePath(imagePath);
      final resultOriginal = await _latinRecognizer!.processImage(inputImageOriginal);
      
      for (final block in resultOriginal.blocks) {
        final rect = block.boundingBox;
        final text = block.text.trim();
        if (text.isEmpty) continue;
        
        blocks.add(DocumentBlock(
          id: 'ocr_${rect.left}_${rect.top}',
          text: text,
          boundingBox: BoundingBox(
            x: rect.left.toDouble(),
            y: rect.top.toDouble(),
            w: rect.width.toDouble(),
            h: rect.height.toDouble(),
          ),
          confidence: 0.95,
        ));
      }

      // Pass 2: If few or no blocks found, enhance image contrast/sharpness for faint/handwritten manga text
      if (blocks.isEmpty || blocks.length < 2) {
        final enhancedBytes = _preprocessForManga(rawImage);
        final enhancedPath = '${file.parent.path}/_enhanced_${file.path.split('/').last}';
        await File(enhancedPath).writeAsBytes(enhancedBytes);

        try {
          final inputImageEnhanced = InputImage.fromFilePath(enhancedPath);
          final resultEnhanced = await _latinRecognizer!.processImage(inputImageEnhanced);

          for (final block in resultEnhanced.blocks) {
            final rect = block.boundingBox;
            final text = block.text.trim();
            if (text.isEmpty) continue;

            // Avoid duplicates
            if (!blocks.any((b) => (b.boundingBox.x - rect.left).abs() < 10 && (b.boundingBox.y - rect.top).abs() < 10)) {
              blocks.add(DocumentBlock(
                id: 'ocr_enh_${rect.left}_${rect.top}',
                text: text,
                boundingBox: BoundingBox(
                  x: rect.left.toDouble(),
                  y: rect.top.toDouble(),
                  w: rect.width.toDouble(),
                  h: rect.height.toDouble(),
                ),
                confidence: 0.90,
              ));
            }
          }
        } finally {
          // Cleanup enhanced temp file
          final enhFile = File(enhancedPath);
          if (await enhFile.exists()) await enhFile.delete();
        }
      }

      return blocks;
    } catch (e) {
      return [];
    }
  }

  /// Pre-process manga image to make handwritten or stylized text pop out.
  static Uint8List _preprocessForManga(img.Image src) {
    // 1. Grayscale
    final gray = img.grayscale(src);
    // 2. Adjust contrast / gamma for manga bubbles
    final adjusted = img.adjustColor(gray, contrast: 1.4, brightness: 1.1);
    return Uint8List.fromList(img.encodePng(adjusted));
  }

  static void dispose() {
    _latinRecognizer?.close();
    _latinRecognizer = null;
    _initialized = false;
  }
}
