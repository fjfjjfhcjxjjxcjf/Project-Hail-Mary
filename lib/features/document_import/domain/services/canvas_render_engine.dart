import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/services.dart' show rootBundle, FontLoader;
import 'package:image/image.dart' as img;
import 'manga_text_layout.dart';
import 'text_render_engine.dart';

/// Production rendering engine backed by dart:ui text shaping.
///
/// Bundled Noto fonts cover living-language scripts used worldwide:
/// Latin/Cyrillic/Greek, Arabic/Persian, CJK (JP/KR/SC), major Indic,
/// SE-Asian, Hebrew, Georgian, Armenian, Ethiopic — with automatic
/// per-script font selection at render time.
///
/// NOTE: rasterization (Picture.toImage) requires a running Flutter engine
/// (device or flutter_tester); it is NOT available in pure `dart` CLI.
class CanvasRenderEngine implements TextRenderEngine {
  const CanvasRenderEngine();

  static const _fontAssets = <String, String>{
    'NotoSans': 'assets/fonts/NotoSans.ttf',
    'NotoSansArabic': 'assets/fonts/NotoSansArabic-Regular.ttf',
    'NotoSansJP': 'assets/fonts/NotoSansJP.ttf',
    'NotoSansKR': 'assets/fonts/NotoSansKR.ttf',
    'NotoSansSC': 'assets/fonts/NotoSansSC.ttf',
    'NotoSansDevanagari': 'assets/fonts/NotoSansDevanagari.ttf',
    'NotoSansBengali': 'assets/fonts/NotoSansBengali.ttf',
    'NotoSansGujarati': 'assets/fonts/NotoSansGujarati.ttf',
    'NotoSansGurmukhi': 'assets/fonts/NotoSansGurmukhi.ttf',
    'NotoSansTamil': 'assets/fonts/NotoSansTamil.ttf',
    'NotoSansTelugu': 'assets/fonts/NotoSansTelugu.ttf',
    'NotoSansKannada': 'assets/fonts/NotoSansKannada.ttf',
    'NotoSansMalayalam': 'assets/fonts/NotoSansMalayalam.ttf',
    'NotoSansSinhala': 'assets/fonts/NotoSansSinhala.ttf',
    'NotoSansThai': 'assets/fonts/NotoSansThai.ttf',
    'NotoSansLao': 'assets/fonts/NotoSansLao.ttf',
    'NotoSansMyanmar': 'assets/fonts/NotoSansMyanmar.ttf',
    'NotoSansKhmer': 'assets/fonts/NotoSansKhmer.ttf',
    'NotoSansHebrew': 'assets/fonts/NotoSansHebrew.ttf',
    'NotoSansGeorgian': 'assets/fonts/NotoSansGeorgian.ttf',
    'NotoSansArmenian': 'assets/fonts/NotoSansArmenian.ttf',
    'NotoSansEthiopic': 'assets/fonts/NotoSansEthiopic.ttf',
  };

  static final Set<String> _loadedFamilies = {};
  static bool _registeredOnce = false;

  /// Register all bundled fonts with the Flutter engine (idempotent).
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

  /// Whether [rune] is in any of the inclusive ranges.
  static bool _inAny(int rune, List<(int, int)> ranges) {
    for (final r in ranges) {
      if (rune >= r.$1 && rune <= r.$2) return true;
    }
    return false;
  }

  /// Pick the font family for [text] based on the dominant script.
  static String? fontFamilyFor(String text) {
    final scores = <String, int>{
      for (final k in _fontAssets.keys) k: 0,
    };

    for (final rune in text.runes) {
      if (_inAny(rune, const [
        (0x0600, 0x06FF),
        (0x0750, 0x077F),
        (0x08A0, 0x08FF),
        (0xFB50, 0xFDFF),
        (0xFE70, 0xFEFF),
      ])) {
        scores['NotoSansArabic'] = scores['NotoSansArabic']! + 1;
      } else if (_inAny(rune, const [(0x3040, 0x30FF)]) ||
          rune == 0x3005 ||
          rune == 0x3006) {
        scores['NotoSansJP'] = scores['NotoSansJP']! + 1;
      } else if (_inAny(rune, const [(0xAC00, 0xD7AF), (0x1100, 0x11FF)])) {
        scores['NotoSansKR'] = scores['NotoSansKR']! + 1;
      } else if (_inAny(rune, const [
        (0x4E00, 0x9FFF),
        (0x3400, 0x4DBF),
      ])) {
        // Shared CJK ideographs — JP font covers most manga usage.
        scores['NotoSansJP'] = scores['NotoSansJP']! + 1;
      } else if (_inAny(rune, const [(0x0900, 0x097F)])) {
        scores['NotoSansDevanagari'] = scores['NotoSansDevanagari']! + 1;
      } else if (_inAny(rune, const [(0x0980, 0x09FF)])) {
        scores['NotoSansBengali'] = scores['NotoSansBengali']! + 1;
      } else if (_inAny(rune, const [(0x0A00, 0x0A7F)])) {
        scores['NotoSansGurmukhi'] = scores['NotoSansGurmukhi']! + 1;
      } else if (_inAny(rune, const [(0x0A80, 0x0AFF)])) {
        scores['NotoSansGujarati'] = scores['NotoSansGujarati']! + 1;
      } else if (_inAny(rune, const [(0x0B80, 0x0BFF)])) {
        scores['NotoSansTamil'] = scores['NotoSansTamil']! + 1;
      } else if (_inAny(rune, const [(0x0C00, 0x0C7F)])) {
        scores['NotoSansTelugu'] = scores['NotoSansTelugu']! + 1;
      } else if (_inAny(rune, const [(0x0C80, 0x0CFF)])) {
        scores['NotoSansKannada'] = scores['NotoSansKannada']! + 1;
      } else if (_inAny(rune, const [(0x0D00, 0x0D7F)])) {
        scores['NotoSansMalayalam'] = scores['NotoSansMalayalam']! + 1;
      } else if (_inAny(rune, const [(0x0D80, 0x0DFF)])) {
        scores['NotoSansSinhala'] = scores['NotoSansSinhala']! + 1;
      } else if (_inAny(rune, const [(0x0E00, 0x0E7F)])) {
        scores['NotoSansThai'] = scores['NotoSansThai']! + 1;
      } else if (_inAny(rune, const [(0x0E80, 0x0EFF)])) {
        scores['NotoSansLao'] = scores['NotoSansLao']! + 1;
      } else if (_inAny(rune, const [(0x1000, 0x109F), (0xA9E0, 0xA9FF)])) {
        scores['NotoSansMyanmar'] = scores['NotoSansMyanmar']! + 1;
      } else if (_inAny(rune, const [(0x1780, 0x17FF), (0x19E0, 0x19FF)])) {
        scores['NotoSansKhmer'] = scores['NotoSansKhmer']! + 1;
      } else if (_inAny(rune, const [(0x0590, 0x05FF)])) {
        scores['NotoSansHebrew'] = scores['NotoSansHebrew']! + 1;
      } else if (_inAny(rune, const [(0x10A0, 0x10FF), (0x1C90, 0x1CBF)])) {
        scores['NotoSansGeorgian'] = scores['NotoSansGeorgian']! + 1;
      } else if (_inAny(rune, const [(0x0530, 0x058F), (0xFB13, 0xFB17)])) {
        scores['NotoSansArmenian'] = scores['NotoSansArmenian']! + 1;
      } else if (_inAny(rune, const [(0x1200, 0x137F), (0x1380, 0x139F), (0x2D80, 0x2DDF)])) {
        scores['NotoSansEthiopic'] = scores['NotoSansEthiopic']! + 1;
      } else if (_inAny(rune, const [
        // Latin extended, Cyrillic, Greek, Vietnamese diacritics
        (0x00C0, 0x024F),
        (0x0370, 0x03FF),
        (0x0400, 0x04FF),
        (0x0500, 0x052F),
        (0x1E00, 0x1EFF),
        (0x2C60, 0x2C7F),
      ])) {
        scores['NotoSans'] = scores['NotoSans']! + 1;
      }
    }

    String? best;
    var bestScore = 0;
    scores.forEach((family, score) {
      if (score > bestScore) {
        best = family;
        bestScore = score;
      }
    });
    // Pure Latin ASCII → NotoSans for consistent metrics; empty → null.
    if (bestScore == 0) {
      final hasLatin = text.runes.any((r) =>
          (r >= 0x41 && r <= 0x5A) || (r >= 0x61 && r <= 0x7A));
      return hasLatin ? 'NotoSans' : null;
    }
    return best;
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

    final fontFamily = fontFamilyFor(options.text);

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
    final w = math.max(1, options.maxWidth.ceil());
    final h = math.max(1, options.maxHeight.ceil());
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
