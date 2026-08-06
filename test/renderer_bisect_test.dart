import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('STAGE 1: ParagraphBuilder + build', () {
    final style = ui.ParagraphStyle(
      textDirection: ui.TextDirection.rtl,
      textAlign: ui.TextAlign.center,
      fontSize: 24,
      maxLines: 8,
    );
    final builder = ui.ParagraphBuilder(style)
      ..pushStyle(ui.TextStyle(
        color: const ui.Color(0xFF000000),
        fontSize: 24,
        fontWeight: ui.FontWeight.bold,
      ))
      ..addText('سلام دنیا');
    final para = builder.build();
    expect(para, isNotNull);
    print('STAGE1 OK');
  });

  test('STAGE 2: Paragraph.layout', () {
    final builder = ui.ParagraphBuilder(ui.ParagraphStyle(
      textDirection: ui.TextDirection.rtl,
      fontSize: 24,
    ))
      ..addText('سلام دنیا');
    final para = builder.build();
    para.layout(const ui.ParagraphConstraints(width: 300));
    expect(para.width, greaterThan(0));
    expect(para.height, greaterThan(0));
    print('STAGE2 OK width=${para.width} height=${para.height}');
  });

  testWidgets('STAGE 3: endRecording + toImage', (tester) async {
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    canvas.drawRect(
      ui.Rect.fromLTWH(0, 0, 100, 100),
      ui.Paint()..color = const ui.Color(0xFF000000),
    );
    final picture = recorder.endRecording();
    final image = await picture.toImage(100, 100);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    expect(bytes, isNotNull);
    expect(bytes!.lengthInBytes, greaterThan(0));
    print('STAGE3 OK len=${bytes.lengthInBytes}');
  });
}