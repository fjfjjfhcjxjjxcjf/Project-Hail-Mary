import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'interfaces.dart';

class MLKitOcrEngine implements OcrBackend {
  @override
  Future<List<Map<String, dynamic>>> detectRegions(String imagePath) async {
    final inputImage = InputImage.fromFilePath(imagePath);
    final textRecognizer = TextRecognizer();
    final recognizedText = await textRecognizer.processImage(inputImage);
    textRecognizer.close();

    return recognizedText.blocks.map((block) {
      final rect = block.boundingBox;
      return {
        'text': block.text,
        'box': [rect.left, rect.top, rect.width, rect.height],
      };
    }).toList();
  }
}
