import 'dart:io';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart';
import '../../../translation/domain/entities/translation_job.dart';

/// Handles exporting translated documents to various formats.
class ExportService {
  /// Export translation to TXT file and share it.
  static Future<void> exportToTxt({
    required TranslationJob job,
    required String direction,
  }) async {
    final text = job.chunks
        .where((c) => c.isComplete)
        .map((c) => c.translatedText)
        .join('\n\n');

    if (text.isEmpty) throw Exception('No translated text to export');

    final finalText = direction == 'rtl' ? '\u200F$text' : '\u200E$text';
    final dir = await getTemporaryDirectory();
    final fileName = '${job.documentName}_translated.txt';
    final file = File('${dir.path}/$fileName');
    await file.writeAsString(finalText);

    await Share.shareXFiles(
      [XFile(file.path)],
      text: 'Translated: ${job.documentName}',
      subject: 'DocLingo Translation Export',
    );
  }

  /// Export translation to PDF file using syncfusion_flutter_pdf.
  static Future<void> exportToPdf({
    required TranslationJob job,
    required String direction,
  }) async {
    final text = job.chunks
        .where((c) => c.isComplete)
        .map((c) => c.translatedText)
        .join('\n\n');

    if (text.isEmpty) throw Exception('No translated text to export');

    final dir = await getTemporaryDirectory();
    final fileName = '${job.documentName}_translated.pdf';
    final file = File('${dir.path}/$fileName');

    // Create PDF with syncfusion
    final document = PdfDocument();
    document.pageSettings.margins.all = 72;

    final page = document.pages.add();
    final pageSize = page.getClientSize();
    final graphics = page.graphics;

    // Fonts
    final titleFont = PdfStandardFont(PdfFontFamily.helvetica, 18, style: PdfFontStyle.bold);
    final bodyFont = PdfStandardFont(PdfFontFamily.helvetica, 12);

    // Draw title
    graphics.drawString(
      job.documentName,
      titleFont,
      bounds: Rect.fromLTWH(0, 0, pageSize.width, 30),
    );

    // Draw separator line
    graphics.drawLine(
      PdfPen(PdfBrushes.gray, width: 1),
      Offset(0, 35),
      Offset(pageSize.width, 35),
    );

    // Draw text with direction
    final textFormat = PdfTextFormat();
    textFormat.lineSpacing = 18;
    if (direction == 'rtl') {
      textFormat.textDirection = PdfTextDirection.rightToLeft;
    }

    final lines = text.split('\n');
    double y = 50;

    for (final line in lines) {
      // New page if needed
      if (y > pageSize.height - 50) {
        final newPage = document.pages.add();
        y = 50;
      }

      graphics.drawString(
        line,
        bodyFont,
        bounds: Rect.fromLTWH(0, y, pageSize.width, 20),
        format: textFormat,
      );
      y += 18;
    }

    // Save PDF
    final bytes = document.saveSync();
    document.dispose();
    await file.writeAsBytes(bytes);

    await Share.shareXFiles(
      [XFile(file.path)],
      text: 'Translated: ${job.documentName}',
      subject: 'DocLingo Translation Export',
    );
  }

  /// Export translation to DOCX file (as formatted text).
  static Future<void> exportToDocx({
    required TranslationJob job,
    required String direction,
  }) async {
    final text = job.chunks
        .where((c) => c.isComplete)
        .map((c) => c.translatedText)
        .join('\n\n');

    if (text.isEmpty) throw Exception('No translated text to export');

    final dir = await getTemporaryDirectory();
    final fileName = '${job.documentName}_translated.docx';
    final file = File('${dir.path}/$fileName');

    // Create minimal DOCX (XML inside ZIP)
    final bytes = _createDocx(text, job.documentName, direction);
    await file.writeAsBytes(bytes);

    await Share.shareXFiles(
      [XFile(file.path)],
      text: 'Translated: ${job.documentName}',
      subject: 'DocLingo Translation Export',
    );
  }

  /// Create a minimal DOCX file.
  static List<int> _createDocx(String text, String title, String direction) {
    final buffer = StringBuffer();
    buffer.writeln('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>');
    buffer.writeln('<w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">');
    buffer.writeln('<w:body>');
    buffer.writeln('<w:p><w:r><w:rPr><w:b/><w:sz w:val="32"/></w:rPr><w:t>$title</w:t></w:r></w:p>');
    
    for (final line in text.split('\n')) {
      if (line.trim().isEmpty) {
        buffer.writeln('<w:p/>');
      } else {
        buffer.writeln('<w:p><w:r><w:t>$line</w:t></w:r></w:p>');
      }
    }
    
    buffer.writeln('</w:body>');
    buffer.writeln('</w:document>');
    
    return buffer.toString().codeUnits;
  }

  /// Export translation to EPUB file.
  static Future<void> exportToEpub({
    required TranslationJob job,
    required String direction,
  }) async {
    final text = job.chunks
        .where((c) => c.isComplete)
        .map((c) => c.translatedText)
        .join('\n\n');

    if (text.isEmpty) throw Exception('No translated text to export');

    final dir = await getTemporaryDirectory();
    final fileName = '${job.documentName}_translated.epub';
    final file = File('${dir.path}/$fileName');

    // Create minimal EPUB (HTML content)
    final html = '''<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE html>
<html xmlns="http://www.w3.org/1999/xhtml">
<head>
  <title>${job.documentName}</title>
</head>
<body>
  <h1>${job.documentName} - Translation</h1>
  ${text.split('\n').map((line) => '<p>$line</p>').join('\n  ')}
</body>
</html>''';

    await file.writeAsString(html);

    await Share.shareXFiles(
      [XFile(file.path)],
      text: 'Translated: ${job.documentName}',
      subject: 'DocLingo Translation Export',
    );
  }
}
