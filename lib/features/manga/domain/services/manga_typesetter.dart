import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/painting.dart';

import 'dart:typed_data';

import '../entities/manga_region.dart';

class MangaTypesetter {
  /// Renders translated text onto the background image with stroke, rotation, and RTL support.
  Future<Uint8List> renderTextOnImage(
    Uint8List imageBytes,
    List<MangaRegion> regions,
  ) async {
    final ui.Image background = await decodeImageFromList(imageBytes);
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);

    // Draw original background
    canvas.drawImage(background, Offset.zero, Paint());

    for (final region in regions) {
      if (region.translatedText == null || region.translatedText!.isEmpty)
        continue;

      final rect = region.boundingBox;
      final text = region.translatedText!;
      final isRtl = _isRtlText(text);

      // Save canvas state for rotation
      canvas.save();

      // Move to the center of the bounding box
      final centerX = rect.left + (rect.width / 2);
      final centerY = rect.top + (rect.height / 2);
      canvas.translate(centerX, centerY);

      // Apply rotation (if SFX or slanted text)
      if (region.rotationAngle != 0) {
        canvas.rotate(region.rotationAngle);
      }

      // Configure text style with a Stroke (Outline) for readability on any manga background
      final fontSize = (rect.height * 0.15).clamp(
        12.0,
        72.0,
      ); // Adaptive sizing

      final TextStyle textStyle = TextStyle(
        color: Colors.black,
        fontSize: fontSize,
        fontWeight: region.fontWeight,
        fontFamily: isRtl
            ? 'Vazirmatn'
            : 'Noto Sans', // Use the fonts we loaded earlier
      );

      final TextStyle strokeStyle = textStyle.copyWith(
        foreground: Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = fontSize * 0.15
          ..color = Colors.white,
      );

      // Build TextSpan (we draw stroke first, then fill)
      final textSpanStroke = TextSpan(text: text, style: strokeStyle);
      final textSpanFill = TextSpan(text: text, style: textStyle);

      final textPainterStroke = TextPainter(
        text: textSpanStroke,
        textDirection: isRtl ? TextDirection.rtl : TextDirection.ltr,
        textAlign: TextAlign.center,
      );

      final textPainterFill = TextPainter(
        text: textSpanFill,
        textDirection: isRtl ? TextDirection.rtl : TextDirection.ltr,
        textAlign: TextAlign.center,
      );

      // Layout text within the bounding box width
      textPainterStroke.layout(maxWidth: rect.width);
      textPainterFill.layout(maxWidth: rect.width);

      // Calculate offset to center text inside the rotated context
      final textOffset = Offset(
        -textPainterStroke.width / 2,
        -textPainterStroke.height / 2,
      );

      // Paint outline then text
      textPainterStroke.paint(canvas, textOffset);
      textPainterFill.paint(canvas, textOffset);

      // Restore canvas state for the next region
      canvas.restore();
    }

    final renderedPicture = recorder.endRecording();
    final renderedImage = await renderedPicture.toImage(
      background.width,
      background.height,
    );
    final byteData = await renderedImage.toByteData(
      format: ui.ImageByteFormat.png,
    );
    return byteData!.buffer.asUint8List();
  }

  bool _isRtlText(String text) {
    return RegExp(
      r'[\u0600-\u06FF\u0750-\u077F\u08A0-\u08FF\uFB50-\uFDFF\uFE70-\uFEFF]',
    ).hasMatch(text);
  }
}
