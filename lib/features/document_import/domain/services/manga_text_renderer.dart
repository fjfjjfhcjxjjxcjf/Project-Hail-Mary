import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'smart_text_fitter.dart';

/// Manga text renderer.
class MangaTextRenderer {
  static TextPainter createPainter({
    required String text,
    required double fontSize,
    Color color = Colors.black,
  }) {
    final fit = SmartTextFitter.fitText(
      text: text,
      targetWidth: 200,
      targetHeight: 100,
    );

    return TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontSize: fit.fontSize,
          color: color,
        ),
      ),
      textDirection: TextDirection.ltr,
    );
  }
}
