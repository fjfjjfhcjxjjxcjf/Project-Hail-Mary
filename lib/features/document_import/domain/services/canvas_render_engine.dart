import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/services.dart' show rootBundle, FontLoader;
import 'package:image/image.dart' as img;
import 'manga_text_layout.dart';
import 'text_render_engine.dart';

/// Production rendering engine backed by dart:ui text shaping.
///
/// Uses [ui.ParagraphBuilder] for real Persian/Arabic shaping + RTL and
/// rasterizes the paragraph into an RGBA layer via PictureRecorder.
///
/// Uses the bundled NotoSansArabic font (assets/fonts) for correct
/// Persian/Arabic glyphs. Falls back to the default font family when the
/// font has not been loaded yet (first frame).
///
/// NOTE: rasterization (Picture.toImage) requires a running Flutter engine
/// (device or flutter_tester); it is NOT available in pure `dart` CLI.
class CanvasRenderEngine implements TextRenderEngine {
  const CanvasRenderEngine();

  static const _arabicFontFamily = 'NotoSansArabic';
  static const _arabicFontAsset = 'assets/fonts/NotoSansArabic-Regular.ttf';
  static bool _fontRegistered = false;

  /// Register the bundled Arabic font with the Flutter engine (idempotent).
  /// Call once at app startup (e.g. main()).
  static Future<void> ensureFontLoaded() async {
    if (_fontRegistered) return;
    try {
      final data = await rootBundle.load(_arabicFontAsset);
      final loader = FontLoader(_arabicFontFamily)
        ..addFont(Future.value(data));
      await loader.load();
      _fontRegistered = true;
    } catch (_) {
      // Font unavailable (e.g. in headless tests) — fall back silently.
    }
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

    final fontFamily = _fontRegistered ? _arabicFontFamily : null;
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
