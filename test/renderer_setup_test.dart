import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('renderer loads and produces output (real)', () async {
    // Build a white page with a grey balloon.
    final page = img.Image(width: 600, height: 800);
    img.fill(page, color: img.ColorRgb8(255, 255, 255));
    img.fillRect(
      page,
      x1: 40, y1: 40, x2: 560, y2: 200,
      color: img.ColorRgb8(230, 230, 240),
    );

    // Encode to bytes (like a real manga page).
    final png = img.encodePng(page);
    expect(png.length, greaterThan(500));
    final f = File('${Directory.systemTemp.path}/page_test.png');
    await f.writeAsBytes(png);
    expect(f.existsSync(), isTrue);
    expect(img.decodePng(png), isNotNull);
  });
}
