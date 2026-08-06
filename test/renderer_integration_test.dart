import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:holkimanyus/features/document_import/domain/services/manga_text_layout.dart';
import 'package:holkimanyus/features/document_import/domain/services/pixel_render_engine.dart';
import 'package:holkimanyus/features/translation/data/services/image_editor.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('MangaTextLayout fits RTL Persian into a balloon', () {
    final layout = const MangaTextLayout().layout(
      text: 'سلام دنیا، این یک ترجمه است',
      boxX: 50, boxY: 50, boxW: 500, boxH: 140,
      rtl: true,
    );
    expect(layout.fontSize, greaterThan(0));
    expect(layout.lines.isNotEmpty, isTrue);
    expect(layout.placements.isNotEmpty, isTrue);
    for (final pl in layout.placements) {
      expect(pl.x, greaterThanOrEqualTo(50));
      expect(pl.width, lessThanOrEqualTo(500));
    }
  });

  test('PixelRenderEngine draws Persian text on an image (REAL output)', () async {
    final page = img.Image(width: 600, height: 800);
    img.fill(page, color: img.ColorRgb8(255, 255, 255));
    img.fillRect(
      page,
      x1: 40, y1: 40, x2: 560, y2: 200,
      color: img.ColorRgb8(230, 230, 240),
    );

    const engine = PixelRenderEngine();
    final out = await engine.renderTextOnImage(
      image: page,
      x: 50, y: 50, width: 500, height: 140,
      text: 'سلام دنیا، این یک ترجمه است',
      rtl: true,
      colorValue: 0xFF000000,
    );

    // Verify pixels inside the balloon changed (text drawn).
    int darkPixels = 0;
    for (var y = 55; y < 190; y++) {
      for (var x = 100; x < 610; x++) {
        final p = out.getPixel(x, y);
        if (p.r < 128 && p.g < 128 && p.b < 128) darkPixels++;
      }
    }
    expect(darkPixels, greaterThan(100),
        reason: 'Rendered text must produce dark pixels in the balloon');

    // Save the actual output so the user can inspect it.
    final png = img.encodePng(out);
    final f = File('/tmp/render_pixel_test.png');
    await f.writeAsBytes(png);
    expect(f.existsSync(), isTrue);
    expect(png.length, greaterThan(1500));
  });

  test('ImageEditor standalone produces a translated CBZ page', () async {
    // Build a source page image and regions.
    final page = img.Image(width: 400, height: 600);
    img.fill(page, color: img.ColorRgb8(255, 255, 255));
    // Balloon 1
    img.fillRect(page, x1: 20, y1: 30, x2: 380, y2: 120, color: img.ColorRgb8(235,235,240));
    // Balloon 2
    img.fillRect(page, x1: 20, y1: 200, x2: 380, y2: 300, color: img.ColorRgb8(235,235,240));

    final srcPath = '/tmp/test_src.png';
    await File(srcPath).writeAsBytes(img.encodePng(page));

    final outPath = '/tmp/test_translated.png';
    await ImageEditor.replaceTextInImage(
      imagePath: srcPath,
      textRegions: [
        TextRegion(left: 20, top: 30, right: 380, bottom: 120, detectedText: 'hello'),
        TextRegion(left: 20, top: 200, right: 380, bottom: 300, detectedText: 'world'),
      ],
      translatedTexts: ['سلام اول', 'سلام دوم'],
      outputPath: outPath,
      rtl: true,
    );

    final result = await File(outPath).readAsBytes();
    expect(result.length, greaterThan(1500));
    final decoded = img.decodePng(result);
    expect(decoded, isNotNull);
    expect(decoded!.width, 400);
    expect(decoded.height, 600);
  });
}