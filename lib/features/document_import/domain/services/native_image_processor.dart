import 'package:flutter/services.dart';

/// MethodChannel interface for native high-performance image processing.
class NativeImageProcessor {
  static const _channel = MethodChannel('com.holkimanyus.manga/processor');

  /// Requests the native layer (Kotlin/Android) to perform inpainting 
  /// using OpenCV for superior speed and quality.
  static Future<void> inpaintRegion({
    required String imagePath,
    required List<int> box, // [ymin, xmin, ymax, xmax]
  }) async {
    try {
      await _channel.invokeMethod('inpaint', {
        'path': imagePath,
        'box': box,
      });
    } on PlatformException catch (e) {
      print("Native Inpainting failed: ${e.message}");
      throw Exception("Native processing error: ${e.message}");
    }
  }
}
