import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:image/image.dart' as img;

/// Provider for loading fonts (Vol IX).
class MangaFontProvider {
  static img.BitmapFont? _defaultFont;

  static Future<img.BitmapFont> getDefaultFont() async {
    if (_defaultFont != null) return _defaultFont!;
    // Default fallback bitmap font from image package
    _defaultFont = img.arial14;
    return _defaultFont!;
  }
}
