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
    return TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontSize: fontSize,
          color: color,
        ),
      ),
      textDirection: TextDirection.ltr,
    );
  }

  /// Calculate the optimal font size to fit [text] inside [maxWidth]x[maxHeight].
  static double fitFontSize({
    required String text,
    required double maxWidth,
    required double maxHeight,
  }) {
    return SmartTextFitter.fitFontSize(
      text: text,
      maxWidth: maxWidth,
      maxHeight: maxHeight,
    );
  }
}