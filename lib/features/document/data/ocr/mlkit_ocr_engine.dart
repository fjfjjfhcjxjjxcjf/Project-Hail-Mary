import 'dart:io';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:logger/logger.dart';
import 'ocr_engine.dart';

/// ML Kit-based OCR engine for on-device text recognition.
/// Supports multiple languages including vertical Japanese/Chinese.
class MlKitOcrEngine implements OcrEngine {
  final Logger _logger = Logger(printer: PrettyPrinter(methodCount: 0));
  TextRecognizer? _recognizer;
  final TextRecognitionScript _script;
  
  /// Create ML Kit OCR engine.
  /// [script] determines which language model to use:
  /// - TextRecognitionScript.latin — English, French, etc.
  /// - TextRecognitionScript.chinese — Chinese, Japanese, Korean
  /// - TextRecognitionScript.devanagari — Hindi, etc.
  /// - TextRecognitionScript.japanese — Japanese
  /// - TextRecognitionScript.korean — Korean
  MlKitOcrEngine({TextRecognitionScript script = TextRecognitionScript.latin})
      : _script = script;
  
  @override
  String get name => 'Google ML Kit';
  
  @override
  bool get isAvailable => true; // ML Kit works on all Flutter platforms
  
  @override
  Future<void> initialize() async {
    _recognizer = TextRecognizer(script: _script);
    _logger.i('ML Kit OCR initialized with script: $_script');
  }
  
  @override
  Future<OcrResult> recognizeFromFile(String imagePath) async {
    if (_recognizer == null) await initialize();
    
    final inputImage = InputImage.fromFilePath(imagePath);
    final recognizedText = await _recognizer!.processImage(inputImage);
    
    return _convertResult(recognizedText);
  }
  
  @override
  Future<OcrResult> recognizeFromBytes(List<int> imageBytes, {String? mimeType}) async {
    if (_recognizer == null) await initialize();
    
    final inputImage = InputImage.fromBytes(
      bytes: imageBytes,
      metadata: InputImageMetadata(
        size: Size.zero,
        rotation: InputImageRotation.rotation0deg,
        format: InputImageFormat.yuv420,
        bytesPerRow: 0,
      ),
    );
    final recognizedText = await _recognizer!.processImage(inputImage);
    
    return _convertResult(recognizedText);
  }
  
  OcrResult _convertResult(RecognizedText recognizedText) {
    final text = recognizedText.text;
    final confidence = recognizedText.blocks.isEmpty
        ? 0.0
        : recognizedText.blocks.map((b) {
            double blockConf = 0;
            for (final line in b.lines) {
              for (final element in line.elements) {
                blockConf += element.confidence ?? 0.8;
              }
            }
            return blockConf / (b.lines.isEmpty ? 1 : b.lines.length);
          }).reduce((a, b) => a + b) / recognizedText.blocks.length;
    
    final ocrBlocks = recognizedText.blocks.map((block) {
      return OcrBlock(
        text: block.text,
        confidence: block.blocks.isEmpty ? 0.8 : 0.8,
        x: block.boundingBox.left,
        y: block.boundingBox.top,
        width: block.boundingBox.width,
        height: block.boundingBox.height,
      );
    }).toList();
    
    final ocrLines = <OcrLine>[];
    for (final block in recognizedText.blocks) {
      for (final line in block.lines) {
        final isVertical = line.boundingBox.width < line.boundingBox.height;
        ocrLines.add(OcrLine(
          text: line.text,
          confidence: 0.8,
          x: line.boundingBox.left,
          y: line.boundingBox.top,
          width: line.boundingBox.width,
          height: line.boundingBox.height,
          isVertical: isVertical,
        ));
      }
    }
    
    return OcrResult(
      text: text,
      confidence: confidence,
      blocks: ocrBlocks,
      lines: ocrLines,
    );
  }
  
  @override
  Future<void> close() async {
    _recognizer?.close();
    _recognizer = null;
  }
}
