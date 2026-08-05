import 'dart:async';
import 'dart:io';
import 'package:flutter/services.dart';
import 'package:image/image.dart' as img;
import '../../../document_import/domain/services/edge_aware_inpainter.dart';

class TextRegion {
  final int left;
  final int top;
  final int right;
  final int bottom;
  final String detectedText;
  final String regionType;

  TextRegion({
    required this.left,
    required this.top,
    required this.right,
    required this.bottom,
    required this.detectedText,
    this.regionType = 'speechBubble',
  });
}

class ImageEditor {
  static Future<void> cleanImage({
    required String imagePath,
    required List<TextRegion> textRegions,
    required String outputPath,
  }) async {
    final bytes = await File(imagePath).readAsBytes();
    final image = img.decodeImage(bytes);
    if (image == null) return;

    const inpainter = EdgeAwareInpainter();
    for (final region in textRegions) {
      inpainter.inpaint(
        image,
        _Region(region.left, region.top, region.right, region.bottom),
      );
    }

    final encoded = img.encodePng(image);
    await File(outputPath).writeAsBytes(encoded);
  }

  static Future<void> replaceTextInImage({
    required String imagePath,
    required List<TextRegion> textRegions,
    required List<String> translatedTexts,
    required String outputPath,
    bool keepSfx = false,
  }) async {
    await cleanImage(
      imagePath: imagePath,
      textRegions: textRegions,
      outputPath: outputPath,
    );
  }
}

class _Region {
  final int left, top, right, bottom;
  const _Region(this.left, this.top, this.right, this.bottom);
}
