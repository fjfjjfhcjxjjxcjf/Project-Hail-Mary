import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/services.dart' show rootBundle, FontLoader;
import 'package:image/image.dart' as img;
import 'manga_text_layout.dart';
import 'text_render_engine.dart';

/// Production rendering engine backed by dart:ui text shaping.
///
/// Uses [ui.ParagraphBuilder] for real Persian/Arabic/Devanagari/Thai/CJK
/// shaping + RTL and rasterizes the paragraph into an RGBA layer via
/// PictureRecorder.
///
/// Bundled Noto fonts cover: Arabic/Persian, Japanese, Korean, Chinese,
/// Devanagari (Hindi), Thai, Hebrew, Bengali, Tamil — plus Latin via the
/// default family. The correct font is picked per-script at render time,
/// so translated text renders in the right script for every language.
///
/// NOTE: rasterization (Picture.toImage) requires a running Flutter engine
/// (device or flutter_tester); it is NOT available in pure `dart` CLI.
class CanvasRenderEngine implements TextRenderEngine {
  const CanvasRenderEngine();

  static const _fontAssets = <String, String>{
    'NotoSansArabic': 'assets/fonts/NotoSansArabic-Regular.ttf',
    'NotoSansJP': 'assets/fonts/NotoSansJP.ttf',
    'NotoSansKR': 'assets/fonts/NotoSansKR.ttf',
    'NotoSansSC': 'assets/fonts/NotoSansSC.ttf',
    'NotoSansDevanagari': 'assets/fonts/NotoSansDevanagari.ttf',
    'NotoSansThai': 'assets/fonts/NotoSansThai.ttf',
    'NotoSansHebrew': 'assets/fonts/NotoSansHebrew.ttf',
    'NotoSansBengali': 'assets/fonts/NotoSansBengali.ttf',
    'NotoSansTamil': 'assets/fonts/NotoSansTamil.ttf',
  };

  static final Set<String> _loadedFamilies = {};
  static bool _registeredOnce = false;

  /// Register all bundled fonts with the Flutter engine (idempotent).
  /// Call once at app startup (e.g. main()).
  static Future<void> ensureFontLoaded() async {
    if (_registeredOnce) return;
    _registeredOnce = true;
    for (final entry in _fontAssets.entries) {
      try {
        if (_loadedFamilies.contains(entry.key)) continue;
        final data = await rootBundle.load(entry.value);
        final loader = FontLoader(entry.key)..addFont(Future.value(data));
        await loader.load();
        _loadedFamilies.add(entry.key);
      } catch (_) {
        // Font unavailable (e.g. headless tests) — skip silently.
      }
    }
  }

  /// Pick the font family for [text] based on the dominant script.
  static String? fontFamilyFor(String text) {
    var arabic = 0, cjkJ = 0, cjkK = 0, cjkC = 0;
    var dev = 0, thai = 0, heb = 0, ben = 0, tam = 0;
    for (final rune in text.runes) {
      if (rune >= 0x0600 && rune <= 0x06FF ||
          rune >= 0x0750 && rune <= 0x077F ||
          rune >= 0xFB50 && rune <= 0xFDFF ||
          rune >= 0xFE70 && rune <= 0xFEFF) {
        arabic++;
      } else if (rune >= 0x3040 && rune <= 0x30FF || rune == 0x3005 || rune == 0x3006) {
        cjkJ++; // Hiragana + Katakana
      } else if (rune >= 0xAC00 && rune <= 0xD7AF) {
        cjkK++; // Hangul
      } else if (rune >= 0x4E00 && rune <= 0x9FFF ||
          rune >= 0x3400 && rune <= 0x4DBF) {
        // CJK ideographs: ambiguous (shared by JP/KR/SC). Prefer JP font
        // which also contains most ideographs used in Japanese manga.
        cjkJ++;
      } else if (rune >= 0x0900 && rune <= 0x097F) {
        dev++;
      } else if (rune >= 0x0E00 && rune <= 0x0E7F) {
        thai++;
      } else if (rune >= 0x0590 && rune <= 0x05FF) {
        heb++;
      } else if (rune >= 0x0980 && rune <= 0x09FF) {
        ben++;
      } else if (rune >= 0x0B80 && rune <= 0x0BFF) {
        tam++;
      }
    }
    final scores = <String, int>{
      'NotoSansArabic': arabic,
      'NotoSansJP': cjkJ,
      'NotoSansKR': cjkK,
      'NotoSansSC': cjkC,
      'NotoSansDevanagari': dev,
      'NotoSansThai': thai,
      'NotoSansHebrew': heb,
      'NotoSansBengali': ben,
      'NotoSansTamil': tam,
    };
    String? best;
    var bestScore = 0;
    scores.forEach((family, score) {
      if (score > bestScore) {
        best = family;
        bestScore = score;
      }
    });
    return best; // null → default (Latin)
  }

  @override
  Future<img.Image> renderTextOnImage({
    required img.Image image,
    required double x,
    required double y,
    required double width,
    required double height,
    required String text,
    bool rtl = false,
    double? fontSize,
    int colorValue = 0xFF000000,
    double padding = 4,
  }) async {
    if (text.trim().isEmpty) return image;

    final layout = const MangaTextLayout().layout(
      text: text,
      boxX: x,
      boxY: y,
      boxW: width,
      boxH: height,
      fontSize: fontSize,
      rtl: rtl,
      padding: padding,
    );

    final layer = await renderTextLayer(RenderTextOptions(
      text: text,
      maxWidth: width - padding * 2,
      maxHeight: height - padding * 2,
      fontSize: layout.fontSize,
      rtl: rtl,
      colorValue: colorValue,
      padding: padding,
    ));

    final result = img.Image.from(image);
    img.compositeImage(
      result,
      layer.image,
      dstX: x.round(),
      dstY: y.round(),
    );
    return result;
  }

  @override
  Future<RenderedTextLayer> renderTextLayer(RenderTextOptions options) async {
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);

    final family = fontFamilyFor(options.text);
    final fontFamily = family;

    final style = ui.ParagraphStyle(
      textDirection: options.rtl ? ui.TextDirection.rtl : ui.TextDirection.ltr,
      textAlign: options.rtl ? ui.TextAlign.right : ui.TextAlign.center,
      fontSize: options.fontSize,
      fontFamily: fontFamily,
      maxLines: 16,
    );
    final builder = ui.ParagraphBuilder(style)
      ..pushStyle(ui.TextStyle(
        color: ui.Color(options.colorValue),
        fontSize: options.fontSize,
        height: 1.35,
        fontWeight: ui.FontWeight.bold,
        fontFamily: fontFamily,
        shadows: const [
          ui.Shadow(color: ui.Color(0x33000000), blurRadius: 2),
        ],
      ))
      ..addText(options.text);

    final paragraph = builder.build()
      ..layout(ui.ParagraphConstraints(width: options.maxWidth));
    canvas.drawParagraph(
      paragraph,
      ui.Offset(0, math.max(0.0, (options.maxHeight - paragraph.height) / 2)),
    );

    final picture = recorder.endRecording();
    final w = options.maxWidth.ceil();
    final h = options.maxHeight.ceil();
    final layer = await picture.toImage(w, h);
    final byteData = await layer.toByteData(format: ui.ImageByteFormat.rawRgba);
    final rgba = byteData!.buffer.asUint8List();

    final out = img.Image.fromBytes(
      width: w,
      height: h,
      bytes: rgba.buffer,
      numChannels: 4,
    );
    return RenderedTextLayer(image: out, width: w.toDouble(), height: h.toDouble());
  }
}
