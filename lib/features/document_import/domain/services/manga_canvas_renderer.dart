import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:image/image.dart' as img;
import 'smart_text_fitter.dart';

/// Real manga rendering engine using Flutter's text layout/shaping.
///
/// Draws translated text DIRECTLY ON the manga page image using dart:ui
/// TextPainter → real font shaping (Persian/Arabic/RTL correct via
/// TextDirection.rtl), then composites the glyphs onto the page image.
///
/// Behavior (matches the required production pipeline):
/// - Keeps the original artwork untouched (only draws inside the balloon rect).
/// - Automatic font sizing via SmartTextFitter until text fits the balloon.
/// - RTL layout support for Persian.
/// - Center vertically + horizontally inside the balloon.
/// - Stroke/shadow for readability on any background.
class MangaCanvasRenderer {
  const MangaCanvasRenderer();

  /// Render [text] centered inside the given balloon rect on the page image.
  /// Returns a NEW image with the text drawn; original pixels are preserved.
  Future<img.Image> renderText({
    required img.Image image,
    required double x,
    required double y,
    required double width,
    required double height,
    required String text,
    bool rtl = false,
    ui.Color? textColor,
    double? fontSize,
    double padding = 4,
  }) async {
    if (text.trim().isEmpty) return image;

    final clipW = math.max(1.0, math.min(width, image.width - x));
    final clipH = math.max(1.0, math.min(height, image.height - y));
    if (clipW <= 0 || clipH <= 0) return image;

    // Pick a readable font size that fits the balloon.
    final fit = SmartTextFitter.fit(
      text: text,
      maxWidth: clipW - padding * 2,
      maxHeight: clipH - padding * 2,
      minFontSize: 6,
      maxFontSize: fontSize ?? 48,
    );
    final size = fit.fontSize;

    final color = textColor ?? const ui.Color(0xFF000000);

    // 1. Render the text layer to an offscreen transparent image.
    final glyphImage = await renderTextLayer(
      text: text,
      width: clipW,
      height: clipH,
      fontSize: size,
      color: color,
      rtl: rtl,
    );

    // 2. Compose: cast at (x,y); do NOT touch anything else.
    final result = img.Image.from(image);
    img.compositeImage(
      result,
      glyphImage,
      dstX: x.round(),
      dstY: y.round(),
    );
    return result;
  }

  /// Render just the text layer (transparent background) at [width]x[height].
  Future<img.Image> renderTextLayer({
    required String text,
    required double width,
    required double height,
    required double fontSize,
    required ui.Color color,
    bool rtl = false,
  }) async {
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);

    // Build a Paragraph for real shaping (RTL correct).
    final style = ui.ParagraphStyle(
      textDirection: rtl ? ui.TextDirection.rtl : ui.TextDirection.ltr,
      textAlign: rtl ? ui.TextAlign.right : ui.TextAlign.center,
      fontSize: fontSize,
      maxLines: 8,
    );
    final builder = ui.ParagraphBuilder(style)
      ..pushStyle(ui.TextStyle(
        color: color,
        fontSize: fontSize,
        height: 1.35,
        fontWeight: ui.FontWeight.bold,
        shadows: const [
          ui.Shadow(color: ui.Color(0x33000000), blurRadius: 2),
        ],
      ))
      ..addText(text);
    final paragraph = builder.build()
      ..layout(ui.ParagraphConstraints(width: width));
    canvas.drawParagraph(
      paragraph,
      ui.Offset(0, math.max(0.0, (height - paragraph.height) / 2)),
    );

    final picture = recorder.endRecording();
    final layer = await picture.toImage(width.round(), height.round());
    final byteData = await layer.toByteData(format: ui.ImageByteFormat.rawRgba);
    final rgba = byteData!.buffer.asUint8List();

    // Copy into an image package image so it can be composited with PNG ops.
    final out = img.Image.fromBytes(
      width: width.round(),
      height: height.round(),
      bytes: rgba.buffer,
      numChannels: 4,
    );
    return out;
  }
}