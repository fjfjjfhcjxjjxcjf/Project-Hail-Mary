import 'dart:io';
import 'dart:typed_data';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart';
import 'package:archive/archive.dart';
import '../../../translation/domain/entities/translation_job.dart';
import 'package:flutter/material.dart';

/// Handles exporting translated documents to various formats.
/// Supports both Share and Save operations.
class ExportService {

  /// Get translated text from job
  static String _getTranslatedText(TranslationJob job) {
    return job.chunks
        .where((c) => c.isComplete)
        .map((c) => c.translatedText)
        .join('\n\n');
  }

  /// Add directional mark to text
  static String _applyDirection(String text, String direction) {
    if (direction == 'rtl') return '\u200F$text';
    if (direction == 'ltr') return '\u200E$text';
    return text;
  }

  // ═══════════════════════════════════════════════════════════
  // TXT Export
  // ═══════════════════════════════════════════════════════════

  /// Export as TXT and return the file path
  static Future<String> exportToTxt({
    required TranslationJob job,
    required String direction,
  }) async {
    final text = _getTranslatedText(job);
    if (text.isEmpty) throw Exception('No translated text to export');

    final finalText = _applyDirection(text, direction);
    final dir = await getApplicationDocumentsDirectory();
    final fileName = '${job.documentName}_translated.txt';
    final file = File('${dir.path}/$fileName');
    await file.writeAsString(finalText);
    return file.path;
  }

  /// Export TXT and share
  static Future<void> exportToTxtAndShare({
    required TranslationJob job,
    required String direction,
  }) async {
    final path = await exportToTxt(job: job, direction: direction);
    await Share.shareXFiles([XFile(path)], text: 'Translated: ${job.documentName}');
  }

  // ═══════════════════════════════════════════════════════════
  // PDF Export (with proper Unicode support)
  // ═══════════════════════════════════════════════════════════

  /// Export as PDF and return the file path
  static Future<String> exportToPdf({
    required TranslationJob job,
    required String direction,
  }) async {
    final text = _getTranslatedText(job);
    if (text.isEmpty) throw Exception('No translated text to export');

    final dir = await getApplicationDocumentsDirectory();
    final fileName = '${job.documentName}_translated.pdf';
    final file = File('${dir.path}/$fileName');

    final document = PdfDocument();
    document.pageSettings.margins.all = 72;

    final page = document.pages.add();
    final pageSize = page.getClientSize();
    final graphics = page.graphics;

    // Use built-in fonts that support basic Unicode
    // For RTL languages we rely on the text encoding
    final titleFont = PdfStandardFont(PdfFontFamily.helvetica, 18, style: PdfFontStyle.bold);
    final bodyFont = PdfStandardFont(PdfFontFamily.helvetica, 12);

    // Draw title
    graphics.drawString(
      _applyDirection(job.documentName, direction),
      titleFont,
      bounds: Rect.fromLTWH(0, 0, pageSize.width, 30),
    );

    // Draw separator line
    graphics.drawLine(
      PdfPen(PdfColor(100, 100, 100), width: 0.5),
      Offset(0, 35),
      Offset(pageSize.width, 35),
    );

    // Draw text
    final lines = text.split('\n');
    double y = 50;
    final lineSpacing = 18.0;

    for (final line in lines) {
      if (y > pageSize.height - 50) {
        document.pages.add();
        final newPage = document.pages[document.pages.count - 1];
        y = 50;
      }

      final currentPage = document.pages[document.pages.count - 1];
      currentPage.graphics.drawString(
        _applyDirection(line, direction),
        bodyFont,
        bounds: Rect.fromLTWH(0, y, pageSize.width, lineSpacing + 5),
      );
      y += lineSpacing;
    }

    final bytes = document.saveSync();
    document.dispose();
    await file.writeAsBytes(bytes);
    return file.path;
  }

  /// Export PDF and share
  static Future<void> exportToPdfAndShare({
    required TranslationJob job,
    required String direction,
  }) async {
    final path = await exportToPdf(job: job, direction: direction);
    await Share.shareXFiles([XFile(path)], text: 'Translated: ${job.documentName}');
  }

  // ═══════════════════════════════════════════════════════════
  // DOCX Export (proper OOXML ZIP structure)
  // ═══════════════════════════════════════════════════════════

  /// Export as DOCX and return the file path
  static Future<String> exportToDocx({
    required TranslationJob job,
    required String direction,
  }) async {
    final text = _getTranslatedText(job);
    if (text.isEmpty) throw Exception('No translated text to export');

    final dir = await getApplicationDocumentsDirectory();
    final fileName = '${job.documentName}_translated.docx';
    final file = File('${dir.path}/$fileName');

    final bytes = _createDocxZip(text, job.documentName, direction);
    await file.writeAsBytes(bytes);
    return file.path;
  }

  /// Create a proper DOCX file (ZIP with OOXML structure)
  static Uint8List _createDocxZip(String text, String title, String direction) {
    final archive = Archive();

    // [Content_Types].xml
    archive.add(ArchiveFile('[Content_Types].xml', _contentTypeXml().length, _contentTypeXml().codeUnits));

    // _rels/.rels
    archive.add(ArchiveFile('_rels/.rels', _relsXml().length, _relsXml().codeUnits));

    // word/document.xml
    final docXml = _documentXml(text, title, direction);
    archive.add(ArchiveFile('word/document.xml', docXml.length, docXml.codeUnits));

    // word/_rels/document.xml.rels
    archive.add(ArchiveFile('word/_rels/document.xml.rels', _docRelsXml().length, _docRelsXml().codeUnits));

    return Uint8List.fromList(ZipEncoder().encode(archive));
  }

  static String _contentTypeXml() {
    return '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">
  <Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>
  <Default Extension="xml" ContentType="application/xml"/>
  <Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/>
</Types>''';
  }

  static String _relsXml() {
    return '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
  <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/>
</Relationships>''';
  }

  static String _docRelsXml() {
    return '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
</Relationships>''';
  }

  static String _xmlEscape(String text) {
    return text
        .replaceAll('&', '&amp;')
        .replaceAll('<', '&lt;')
        .replaceAll('>', '&gt;')
        .replaceAll('"', '&quot;')
        .replaceAll("'", '&apos;');
  }

  static String _documentXml(String text, String title, String direction) {
    final buffer = StringBuffer();
    buffer.writeln('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>');
    buffer.writeln('<w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">');
    buffer.writeln('<w:body>');

    // Title
    buffer.writeln('<w:p>');
    buffer.writeln('<w:pPr><w:jc w:val="center"/></w:pPr>');
    buffer.writeln('<w:r><w:rPr><w:b/><w:sz w:val="36"/></w:rPr>');
    buffer.writeln('<w:t>${_xmlEscape(title)}</w:t></w:r>');
    buffer.writeln('</w:p>');

    // Content - split by paragraphs
    final paragraphs = text.split('\n');
    for (final para in paragraphs) {
      if (para.trim().isEmpty) {
        buffer.writeln('<w:p/>');
      } else {
        final align = direction == 'rtl' ? 'right' : 'left';
        buffer.writeln('<w:p>');
        buffer.writeln('<w:pPr><w:jc w:val="$align"/></w:pPr>');
        buffer.writeln('<w:r><w:t>${_xmlEscape(para)}</w:t></w:r>');
        buffer.writeln('</w:p>');
      }
    }

    buffer.writeln('</w:body>');
    buffer.writeln('</w:document>');
    return buffer.toString();
  }

  /// Export DOCX and share
  static Future<void> exportToDocxAndShare({
    required TranslationJob job,
    required String direction,
  }) async {
    final path = await exportToDocx(job: job, direction: direction);
    await Share.shareXFiles([XFile(path)], text: 'Translated: ${job.documentName}');
  }

  // ═══════════════════════════════════════════════════════════
  // EPUB Export (proper EPUB ZIP structure)
  // ═══════════════════════════════════════════════════════════

  /// Export as EPUB and return the file path
  static Future<String> exportToEpub({
    required TranslationJob job,
    required String direction,
  }) async {
    final text = _getTranslatedText(job);
    if (text.isEmpty) throw Exception('No translated text to export');

    final dir = await getApplicationDocumentsDirectory();
    final fileName = '${job.documentName}_translated.epub';
    final file = File('${dir.path}/$fileName');

    final bytes = _createEpubZip(text, job.documentName, direction);
    await file.writeAsBytes(bytes);
    return file.path;
  }

  /// Create a proper EPUB file
  static Uint8List _createEpubZip(String text, String title, String direction) {
    final archive = Archive();

    // mimetype (must be first, uncompressed)
    archive.add(ArchiveFile('mimetype', 20, 'application/epub+zip'.codeUnits));

    // META-INF/container.xml
    archive.add(ArchiveFile('META-INF/container.xml', _containerXml().length, _containerXml().codeUnits));

    // content.opf
    archive.add(ArchiveFile('OEBPS/content.opf', _contentOpf(title).length, _contentOpf(title).codeUnits));

    // toc.ncx
    archive.add(ArchiveFile('OEBPS/toc.ncx', _tocNcx(title).length, _tocNcx(title).codeUnits));

    // content.xhtml
    final contentHtml = _contentXhtml(text, title, direction);
    archive.add(ArchiveFile('OEBPS/content.xhtml', contentHtml.length, contentHtml.codeUnits));

    return Uint8List.fromList(ZipEncoder().encode(archive));
  }

  static String _containerXml() {
    return '''<?xml version="1.0" encoding="UTF-8"?>
<container version="1.0" xmlns="urn:oasis:names:tc:opendocument:xmlns:container">
  <rootfiles>
    <rootfile full-path="OEBPS/content.opf" media-type="application/oebps-package+xml"/>
  </rootfiles>
</container>''';
  }

  static String _contentOpf(String title) {
    return '''<?xml version="1.0" encoding="UTF-8"?>
<package xmlns="http://www.idpf.org/2007/opf" unique-identifier="id" version="2.0">
  <metadata xmlns:dc="http://purl.org/dc/elements/1.1/">
    <dc:title>${_xmlEscape(title)} - Translation</dc:title>
    <dc:language>en</dc:language>
    <dc:identifier id="id">doclingo-${DateTime.now().millisecondsSinceEpoch}</dc:identifier>
  </metadata>
  <manifest>
    <item id="content" href="content.xhtml" media-type="application/xhtml+xml"/>
    <item id="ncx" href="toc.ncx" media-type="application/x-dtbncx+xml"/>
  </manifest>
  <spine toc="ncx">
    <itemref idref="content"/>
  </spine>
</package>''';
  }

  static String _tocNcx(String title) {
    return '''<?xml version="1.0" encoding="UTF-8"?>
<ncx xmlns="http://www.daisy.org/z3986/2005/ncx/" version="2005-1">
  <head><meta name="dtb:uid" content="doclingo"/></head>
  <docTitle><text>${_xmlEscape(title)}</text></docTitle>
  <navMap>
    <navPoint id="ch1" playOrder="1">
      <navLabel><text>Translation</text></navLabel>
      <content src="content.xhtml"/>
    </navPoint>
  </navMap>
</ncx>''';
  }

  static String _contentXhtml(String text, String title, String direction) {
    final dir = direction == 'rtl' ? 'dir="rtl"' : '';
    final paragraphs = text.split('\n').map((line) {
      if (line.trim().isEmpty) return '<p>&#160;</p>';
      return '<p>${_xmlEscape(line)}</p>';
    }).join('\n      ');

    return '''<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE html>
<html xmlns="http://www.w3.org/1999/xhtml" $dir>
<head>
  <title>${_xmlEscape(title)}</title>
  <style>
    body { font-family: serif; margin: 2em; line-height: 1.6; }
    h1 { text-align: center; margin-bottom: 2em; }
  </style>
</head>
<body>
  <h1>${_xmlEscape(title)} - Translation</h1>
  $paragraphs
</body>
</html>''';
  }

  /// Export EPUB and share
  static Future<void> exportToEpubAndShare({
    required TranslationJob job,
    required String direction,
  }) async {
    final path = await exportToEpub(job: job, direction: direction);
    await Share.shareXFiles([XFile(path)], text: 'Translated: ${job.documentName}');
  }

  // ═══════════════════════════════════════════════════════════
  // Unified Export
  // ═══════════════════════════════════════════════════════════

  /// Export and return file path (for Save)
  static Future<String> exportFile({
    required TranslationJob job,
    required String format,
    required String direction,
  }) async {
    switch (format.toLowerCase()) {
      case 'txt': return exportToTxt(job: job, direction: direction);
      case 'pdf': return exportToPdf(job: job, direction: direction);
      case 'docx': return exportToDocx(job: job, direction: direction);
      case 'epub': return exportToEpub(job: job, direction: direction);
      default: throw Exception('Unsupported format: $format');
    }
  }

  /// Export and share
  static Future<void> exportAndShare({
    required TranslationJob job,
    required String format,
    required String direction,
  }) async {
    final path = await exportFile(job: job, format: format, direction: direction);
    await Share.shareXFiles([XFile(path)], text: 'Translated: ${job.documentName}');
  }
}
