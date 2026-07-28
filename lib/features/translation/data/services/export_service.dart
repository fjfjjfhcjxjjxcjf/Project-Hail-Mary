import 'dart:io';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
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

    // Add direction markers
    final finalText = direction == 'rtl' ? '\u200F$text' : '\u200E$text';

    // Get temporary directory
    final dir = await getTemporaryDirectory();
    final fileName = '${job.documentName}_translated.txt';
    final file = File('${dir.path}/$fileName');

    // Write file
    await file.writeAsString(finalText);

    // Share file
    await Share.shareXFiles(
      [XFile(file.path)],
      text: 'Translated: ${job.documentName}',
      subject: 'DocLingo Translation Export',
    );
  }

  /// Export translation to PDF file and share it.
  static Future<void> exportToPdf({
    required TranslationJob job,
    required String direction,
  }) async {
    final text = job.chunks
        .where((c) => c.isComplete)
        .map((c) => c.translatedText)
        .join('\n\n');

    if (text.isEmpty) throw Exception('No translated text to export');

    // Create a simple PDF with text content
    // Using syncfusion_flutter_pdf for PDF generation
    final dir = await getTemporaryDirectory();
    final fileName = '${job.documentName}_translated.pdf';
    final file = File('${dir.path}/$fileName');

    // For now, create a simple text-based PDF
    // TODO: Use syncfusion_flutter_pdf for proper formatting
    final pdfBytes = _createSimplePdf(text, direction, job.documentName);
    await file.writeAsBytes(pdfBytes);

    await Share.shareXFiles(
      [XFile(file.path)],
      text: 'Translated: ${job.documentName}',
      subject: 'DocLingo Translation Export',
    );
  }

  /// Create a simple PDF document with text content.
  static List<int> _createSimplePdf(String text, String direction, String title) {
    // Create a minimal valid PDF
    final buffer = StringBuffer();
    
    // PDF header
    buffer.writeln('%PDF-1.4');
    
    // Object 1: Catalog
    buffer.writeln('1 0 obj');
    buffer.writeln('<< /Type /Catalog /Pages 2 0 R >>');
    buffer.writeln('endobj');
    
    // Object 2: Pages
    buffer.writeln('2 0 obj');
    buffer.writeln('<< /Type /Pages /Kids [3 0 R] /Count 1 >>');
    buffer.writeln('endobj');
    
    // Object 3: Page
    buffer.writeln('3 0 obj');
    buffer.writeln('<< /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] /Contents 4 0 R /Resources << /Font << /F1 5 0 R >> >> >>');
    buffer.writeln('endobj');
    
    // Object 4: Content stream
    final content = StringBuffer();
    content.writeln('BT');
    content.writeln('/F1 12 Tf');
    content.writeln('72 720 Td');
    
    // Add title
    content.writeln('($title - Translated) Tj');
    content.writeln('0 -24 Td');
    
    // Add text content (escaped for PDF)
    final lines = text.split('\n');
    for (final line in lines) {
      final escaped = line.replaceAll('(', '\\(').replaceAll(')', '\\)');
      content.writeln('($escaped) Tj');
      content.writeln('0 -16 Td');
    }
    
    content.writeln('ET');
    
    final contentStr = content.toString();
    buffer.writeln('4 0 obj');
    buffer.writeln('<< /Length ${contentStr.length} >>');
    buffer.writeln('stream');
    buffer.write(contentStr);
    buffer.writeln('endstream');
    buffer.writeln('endobj');
    
    // Object 5: Font
    buffer.writeln('5 0 obj');
    buffer.writeln('<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>');
    buffer.writeln('endobj');
    
    // Cross-reference table
    buffer.writeln('xref');
    buffer.writeln('0 6');
    buffer.writeln('0000000000 65535 f ');
    // Add dummy offsets (would need proper offsets for real PDF)
    for (int i = 1; i <= 5; i++) {
      buffer.writeln('0000000000 00000 n ');
    }
    
    // Trailer
    buffer.writeln('trailer');
    buffer.writeln('<< /Size 6 /Root 1 0 R >>');
    buffer.writeln('startxref');
    buffer.writeln('0');
    buffer.writeln('%%EOF');
    
    return buffer.toString().codeUnits;
  }

  /// Export translation to DOCX file and share it.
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

    // Create a minimal DOCX (ZIP with XML)
    // For now, just save as plain text with .docx extension
    // TODO: Implement proper DOCX generation
    await file.writeAsString(text);

    await Share.shareXFiles(
      [XFile(file.path)],
      text: 'Translated: ${job.documentName}',
      subject: 'DocLingo Translation Export',
    );
  }

  /// Export translation to EPUB file and share it.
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

    // Create a minimal EPUB (ZIP with XHTML)
    // For now, just save as plain text with .epub extension
    // TODO: Implement proper EPUB generation
    await file.writeAsString(text);

    await Share.shareXFiles(
      [XFile(file.path)],
      text: 'Translated: ${job.documentName}',
      subject: 'DocLingo Translation Export',
    );
  }
}
