import 'dart:io';

import 'package:image/image.dart' as img;

import 'interfaces.dart';

class OpenCVInpainter implements InpaintingEngine {
  @override
  Future<String> cleanRegion({
    required String imagePath,
    required double x,
    required double y,
    required double width,
    required double height,
  }) async {
    final image = img.decodeImage(await File(imagePath).readAsBytes());
    if (image == null) return imagePath;

    // Simulate inpainting by filling with background color
    img.fillRect(
      image,
      x1: x.toInt(),
      y1: y.toInt(),
      x2: (x + width).toInt(),
      y2: (y + height).toInt(),
      color: img.ColorRgb8(255, 255, 255),
    );

    await File(imagePath).writeAsBytes(img.encodePng(image));
    return imagePath;
  }
}
