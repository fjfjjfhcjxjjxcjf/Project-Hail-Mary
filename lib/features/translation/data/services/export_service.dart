import 'dart:io';
import 'dart:convert';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart';
import 'package:archive/archive.dart';

import '../../../translation/domain/entities/translation_job.dart';

import 'package:flutter/material.dart';

/// Handles exporting translated documents to various formats.
/// Supports both Share and Save operations.
/// Preserves images from original files when available.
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

  static String _xmlEscape(String text) {
    return text
        .replaceAll('&', '&amp;')
        .replaceAll('<', '&lt;')
        .replaceAll('>', '&gt;')
        .replaceAll('"', '&quot;')
        .replaceAll("'", '&apos;');
  }

  // ═══════════════════════════════════════════════════════════
  // TXT Export
  // ═══════════════════════════════════════════════════════════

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
    await file.writeAsString(finalText, encoding: utf8);
    return file.path;
  }

  static Future<void> exportToTxtAndShare({
    required TranslationJob job,
    required String direction,
  }) async {
    final path = await exportToTxt(job: job, direction: direction);
    await Share.shareXFiles([
      XFile(path),
    ], text: 'Translated: ${job.documentName}');
  }

  // ═══════════════════════════════════════════════════════════
  // PDF Export (with embedded Unicode font for Arabic/Persian)
  // ═══════════════════════════════════════════════════════════

  static Future<String> exportToPdf({
    required TranslationJob job,
    required String direction,
  }) async {
    final text = _getTranslatedText(job);
    if (text.isEmpty) throw Exception('No translated text to export');

    final dir = await getApplicationDocumentsDirectory();
    final fileName = '${job.documentName}_translated.pdf';
    final file = File('${dir.path}/$fileName');

    // Try to load embedded font for Arabic/Persian support
    PdfFont? customFont;
    try {
      // Try loading Noto Sans Arabic from assets
      final fontData = await _loadFont();
      if (fontData != null) {
        customFont = PdfTrueTypeFont(fontData, 12);
      }
    } catch (e) {
      debugPrint('[ExportService] Failed to load system Arabic font: $e');
    }

    final document = PdfDocument();
    document.pageSettings.margins.all = 72;

    final page = document.pages.add();
    final pageSize = page.getClientSize();
    final graphics = page.graphics;

    // Use custom font if available, otherwise fallback to Helvetica
    final titleFont =
        customFont ??
        PdfStandardFont(PdfFontFamily.helvetica, 18, style: PdfFontStyle.bold);
    final bodyFont = customFont ?? PdfStandardFont(PdfFontFamily.helvetica, 12);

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

    // Try to embed images from original file
    if (job.originalFilePath != null) {
      try {
        await _embedPdfImages(document, job.originalFilePath!);
      } catch (e) {
        debugPrint('[ExportService] Failed embedding PDF images: $e');
      }
    }

    final bytes = document.saveSync();
    document.dispose();
    await file.writeAsBytes(bytes);
    return file.path;
  }

  /// Try to load a Unicode font (Noto Sans Arabic)
  static Future<Uint8List?> _loadFont() async {
    try {
      final fontFile = File('/system/fonts/NotoSansArabic-Regular.ttf');
      if (await fontFile.exists()) {
        return await fontFile.readAsBytes();
      }
    } catch (e) {
      debugPrint('[ExportService] System font read failed: $e');
    }
    return null;
  }

  /// Embed images from original PDF into the exported PDF
  static Future<void> _embedPdfImages(
    PdfDocument document,
    String originalPath,
  ) async {
    // This is a placeholder - full implementation would parse original PDF
    // and extract/reinsert images
  }

  static Future<void> exportToPdfAndShare({
    required TranslationJob job,
    required String direction,
  }) async {
    final path = await exportToPdf(job: job, direction: direction);
    await Share.shareXFiles([
      XFile(path),
    ], text: 'Translated: ${job.documentName}');
  }

  // ═══════════════════════════════════════════════════════════
  // DOCX Export (proper OOXML ZIP with UTF-8 encoding)
  // ═══════════════════════════════════════════════════════════

  static Future<String> exportToDocx({
    required TranslationJob job,
    required String direction,
  }) async {
    final text = _getTranslatedText(job);
    if (text.isEmpty) throw Exception('No translated text to export');

    final dir = await getApplicationDocumentsDirectory();
    final fileName = '${job.documentName}_translated.docx';
    final file = File('${dir.path}/$fileName');

    // Read images from original file if available
    List<_FileEntry> images = [];
    if (job.originalFilePath != null) {
      try {
        images = await _extractDocxImages(job.originalFilePath!);
      } catch (e) {
        debugPrint('[ExportService] Failed extracting DOCX images: $e');
      }
    }

    final bytes = _createDocxZip(text, job.documentName, direction, images);
    await file.writeAsBytes(bytes);
    return file.path;
  }

  static Uint8List _createDocxZip(
    String text,
    String title,
    String direction,
    List<_FileEntry> images,
  ) {
    final archive = Archive();

    // [Content_Types].xml - UTF-8 encoded
    final contentTypeBytes = utf8.encode(_contentTypeXml(images));
    archive.add(
      ArchiveFile(
        '[Content_Types].xml',
        contentTypeBytes.length,
        contentTypeBytes,
      ),
    );

    // _rels/.rels
    final relsBytes = utf8.encode(_relsXml());
    archive.add(ArchiveFile('_rels/.rels', relsBytes.length, relsBytes));

    // word/document.xml - UTF-8 encoded
    final docXmlBytes = utf8.encode(
      _documentXml(text, title, direction, images),
    );
    archive.add(
      ArchiveFile('word/document.xml', docXmlBytes.length, docXmlBytes),
    );

    // word/_rels/document.xml.rels
    final docRelsBytes = utf8.encode(_docRelsXml(images));
    archive.add(
      ArchiveFile(
        'word/_rels/document.xml.rels',
        docRelsBytes.length,
        docRelsBytes,
      ),
    );

    // Add images
    for (final img in images) {
      archive.add(ArchiveFile(img.path, img.bytes.length, img.bytes));
    }

    return Uint8List.fromList(ZipEncoder().encode(archive));
  }

  static String _contentTypeXml(List<_FileEntry> images) {
    final buffer = StringBuffer();
    buffer.writeln('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>');
    buffer.writeln(
      '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">',
    );
    buffer.writeln(
      '  <Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>',
    );
    buffer.writeln(
      '  <Default Extension="xml" ContentType="application/xml"/>',
    );
    for (final img in images) {
      final ext = img.path.split('.').last.toLowerCase();
      final ct = ext == 'png'
          ? 'image/png'
          : ext == 'jpg' || ext == 'jpeg'
          ? 'image/jpeg'
          : 'image/$ext';
      buffer.writeln('  <Default Extension="$ext" ContentType="$ct"/>');
    }
    buffer.writeln(
      '  <Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/>',
    );
    buffer.writeln('</Types>');
    return buffer.toString();
  }

  static String _relsXml() {
    return '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
  <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/>
</Relationships>''';
  }

  static String _docRelsXml(List<_FileEntry> images) {
    final buffer = StringBuffer();
    buffer.writeln('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>');
    buffer.writeln(
      '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">',
    );
    for (int i = 0; i < images.length; i++) {
      buffer.writeln(
        '  <Relationship Id="rImg${i + 1}" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/image" Target="media/${images[i].path.split('/').last}"/>',
      );
    }
    buffer.writeln('</Relationships>');
    return buffer.toString();
  }

  static String _documentXml(
    String text,
    String title,
    String direction,
    List<_FileEntry> images,
  ) {
    final buffer = StringBuffer();
    buffer.writeln('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>');
    buffer.writeln(
      '<w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">',
    );
    buffer.writeln('<w:body>');

    // Title
    buffer.writeln('<w:p>');
    buffer.writeln('<w:pPr><w:jc w:val="center"/></w:pPr>');
    buffer.writeln('<w:r><w:rPr><w:b/><w:sz w:val="36"/></w:rPr>');
    buffer.writeln('<w:t>${_xmlEscape(title)}</w:t></w:r>');
    buffer.writeln('</w:p>');

    // Content
    final paragraphs = text.split('\n');
    for (final para in paragraphs) {
      if (para.trim().isEmpty) {
        buffer.writeln('<w:p/>');
      } else {
        final align = direction == 'rtl' ? 'right' : 'left';
        buffer.writeln('<w:p>');
        buffer.writeln('<w:pPr><w:jc w:val="$align"/></w:pPr>');
        buffer.writeln(
          '<w:r><w:t xml:space="preserve">${_xmlEscape(para)}</w:t></w:r>',
        );
        buffer.writeln('</w:p>');
      }
    }

    // Insert images at the end
    for (int i = 0; i < images.length; i++) {
      buffer.writeln('<w:p>');
      buffer.writeln('<w:pPr><w:jc w:val="center"/></w:pPr>');
      buffer.writeln('<w:r><w:drawing>');
      buffer.writeln(
        '<wp:inline xmlns:wp="http://schemas.openxmlformats.org/drawingml/2006/wordprocessingDrawing">',
      );
      buffer.writeln('<wp:extent cx="5000000" cy="5000000"/>');
      buffer.writeln(
        '<a:graphic xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main">',
      );
      buffer.writeln(
        '<a:graphicData uri="http://schemas.openxmlformats.org/drawingml/2006/picture">',
      );
      buffer.writeln(
        '<pic:pic xmlns:pic="http://schemas.openxmlformats.org/drawingml/2006/picture">',
      );
      buffer.writeln(
        '<pic:nvPicPr><pic:cNvPr id="${i + 1}" name="img${i + 1}"/></pic:nvPicPr>',
      );
      buffer.writeln(
        '<pic:blipFill><a:blip r:embed="rImg${i + 1}"/></pic:blipFill>',
      );
      buffer.writeln(
        '<pic:spPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="5000000" cy="5000000"/></a:xfrm></pic:spPr>',
      );
      buffer.writeln('</pic:pic>');
      buffer.writeln('</a:graphicData></a:graphic></wp:inline>');
      buffer.writeln('</w:drawing></w:r>');
      buffer.writeln('</w:p>');
    }

    buffer.writeln('</w:body>');
    buffer.writeln('</w:document>');
    return buffer.toString();
  }

  static Future<void> exportToDocxAndShare({
    required TranslationJob job,
    required String direction,
  }) async {
    final path = await exportToDocx(job: job, direction: direction);
    await Share.shareXFiles([
      XFile(path),
    ], text: 'Translated: ${job.documentName}');
  }

  // ═══════════════════════════════════════════════════════════
  // EPUB Export (proper EPUB ZIP with UTF-8 + images)
  // ═══════════════════════════════════════════════════════════

  static Future<String> exportToEpub({
    required TranslationJob job,
    required String direction,
  }) async {
    final text = _getTranslatedText(job);
    if (text.isEmpty) throw Exception('No translated text to export');

    final dir = await getApplicationDocumentsDirectory();
    final fileName = '${job.documentName}_translated.epub';
    final file = File('${dir.path}/$fileName');

    // Extract images from original EPUB if available
    List<_FileEntry> images = [];
    if (job.originalFilePath != null) {
      try {
        images = await _extractEpubImages(job.originalFilePath!);
      } catch (e) {
        debugPrint('[ExportService] Failed extracting EPUB images: $e');
      }
    }

    final bytes = _createEpubZip(text, job.documentName, direction, images);
    await file.writeAsBytes(bytes);
    return file.path;
  }

  static Uint8List _createEpubZip(
    String text,
    String title,
    String direction,
    List<_FileEntry> images,
  ) {
    final archive = Archive();

    // mimetype (must be first, uncompressed)
    archive.add(ArchiveFile.noCompress('mimetype', 20, 'application/epub+zip'.codeUnits));

    // META-INF/container.xml - UTF-8
    final containerBytes = utf8.encode(_containerXml());
    archive.add(
      ArchiveFile(
        'META-INF/container.xml',
        containerBytes.length,
        containerBytes,
      ),
    );

    // content.opf - UTF-8
    final opfBytes = utf8.encode(_contentOpf(title, images));
    archive.add(ArchiveFile('OEBPS/content.opf', opfBytes.length, opfBytes));

    // toc.ncx - UTF-8
    final ncxBytes = utf8.encode(_tocNcx(title));
    archive.add(ArchiveFile('OEBPS/toc.ncx', ncxBytes.length, ncxBytes));

    // content.xhtml - UTF-8
    final contentHtmlBytes = utf8.encode(
      _contentXhtml(text, title, direction, images),
    );
    archive.add(
      ArchiveFile(
        'OEBPS/content.xhtml',
        contentHtmlBytes.length,
        contentHtmlBytes,
      ),
    );

    // Add images
    for (final img in images) {
      archive.add(
        ArchiveFile('OEBPS/${img.path}', img.bytes.length, img.bytes),
      );
    }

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

  static String _contentOpf(String title, List<_FileEntry> images) {
    final buffer = StringBuffer();
    buffer.writeln('<?xml version="1.0" encoding="UTF-8"?>');
    buffer.writeln(
      '<package xmlns="http://www.idpf.org/2007/opf" unique-identifier="id" version="2.0">',
    );
    buffer.writeln('<metadata xmlns:dc="http://purl.org/dc/elements/1.1/">');
    buffer.writeln('  <dc:title>${_xmlEscape(title)} - Translation</dc:title>');
    buffer.writeln('  <dc:language>en</dc:language>');
    buffer.writeln(
      '  <dc:identifier id="id">holkimanyus-${DateTime.now().millisecondsSinceEpoch}</dc:identifier>',
    );
    buffer.writeln('</metadata>');
    buffer.writeln('<manifest>');
    buffer.writeln(
      '  <item id="content" href="content.xhtml" media-type="application/xhtml+xml"/>',
    );
    buffer.writeln(
      '  <item id="ncx" href="toc.ncx" media-type="application/x-dtbncx+xml"/>',
    );
    for (int i = 0; i < images.length; i++) {
      final ext = images[i].path.split('.').last.toLowerCase();
      final ct = ext == 'png' ? 'image/png' : 'image/$ext';
      buffer.writeln(
        '  <item id="img$i" href="${images[i].path}" media-type="$ct"/>',
      );
    }
    buffer.writeln('</manifest>');
    buffer.writeln('<spine toc="ncx">');
    buffer.writeln('  <itemref idref="content"/>');
    buffer.writeln('</spine>');
    buffer.writeln('</package>');
    return buffer.toString();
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

  static String _contentXhtml(
    String text,
    String title,
    String direction,
    List<_FileEntry> images,
  ) {
    final dir = direction == 'rtl' ? 'dir="rtl"' : '';
    final paragraphs = text
        .split('\n')
        .map((line) {
          if (line.trim().isEmpty) return '<p>&#160;</p>';
          return '<p>${_xmlEscape(line)}</p>';
        })
        .join('\n      ');

    final imageHtml = images
        .map((img) {
          return '    <p style="text-align:center"><img src="${img.path}" alt="image" style="max-width:100%"/></p>';
        })
        .join('\n');

    return '''<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE html>
<html xmlns="http://www.w3.org/1999/xhtml" $dir>
<head>
  <title>${_xmlEscape(title)}</title>
  <style>
    body { font-family: serif; margin: 2em; line-height: 1.6; }
    h1 { text-align: center; margin-bottom: 2em; }
    img { max-width: 100%; height: auto; }
  </style>
</head>
<body>
  <h1>${_xmlEscape(title)} - Translation</h1>
  $paragraphs
  $imageHtml
</body>
</html>''';
  }

  static Future<void> exportToEpubAndShare({
    required TranslationJob job,
    required String direction,
  }) async {
    final path = await exportToEpub(job: job, direction: direction);
    await Share.shareXFiles([
      XFile(path),
    ], text: 'Translated: ${job.documentName}');
  }

  // ═══════════════════════════════════════════════════════════
  // Image Extraction Helpers
  // ═══════════════════════════════════════════════════════════

  /// Extract images from a DOCX file (which is a ZIP)
  static Future<List<_FileEntry>> _extractDocxImages(String filePath) async {
    final images = <_FileEntry>[];
    try {
      final file = File(filePath);
      final bytes = await file.readAsBytes();
      final archive = ZipDecoder().decodeBytes(bytes);

      for (final file in archive) {
        if (file.isFile) {
          final name = file.name.toLowerCase();
          if (name.endsWith('.png') ||
              name.endsWith('.jpg') ||
              name.endsWith('.jpeg') ||
              name.endsWith('.gif')) {
            // Move to word/media/ path
            final newName = name.contains('/')
                ? name
                : 'word/media/${name.split('/').last}';
            images.add(_FileEntry(newName, file.content as List<int>));
          }
        }
      }
    } catch (e) {
      debugPrint('[ExportService] _extractDocxImages failed: $e');
    }
    return images;
  }

  /// Extract images from an EPUB file (which is a ZIP)
  static Future<List<_FileEntry>> _extractEpubImages(String filePath) async {
    final images = <_FileEntry>[];
    try {
      final file = File(filePath);
      final bytes = await file.readAsBytes();
      final archive = ZipDecoder().decodeBytes(bytes);

      for (final file in archive) {
        if (file.isFile) {
          final name = file.name.toLowerCase();
          if (name.endsWith('.png') ||
              name.endsWith('.jpg') ||
              name.endsWith('.jpeg') ||
              name.endsWith('.gif')) {
            // Use OEBPS/ prefix
            final newName = name.startsWith('OEBPS/')
                ? name
                : 'OEBPS/${name.split('/').last}';
            images.add(_FileEntry(newName, file.content as List<int>));
          }
        }
      }
    } catch (e) {
      debugPrint('[ExportService] _extractEpubImages failed: $e');
    }
    return images;
  }

  // ═══════════════════════════════════════════════════════════
  // Unified Export
  // ═══════════════════════════════════════════════════════════

  static Future<String> exportFile({
    required TranslationJob job,
    required String format,
    required String direction,
  }) async {
    switch (format.toLowerCase()) {
      case 'txt':
        return exportToTxt(job: job, direction: direction);
      case 'pdf':
        return exportToPdf(job: job, direction: direction);
      case 'docx':
        return exportToDocx(job: job, direction: direction);
      case 'epub':
        return exportToEpub(job: job, direction: direction);
      default:
        throw Exception('Unsupported format: $format');
    }
  }

  static Future<void> exportAndShare({
    required TranslationJob job,
    required String format,
    required String direction,
  }) async {
    final path = await exportFile(
      job: job,
      format: format,
      direction: direction,
    );
    await Share.shareXFiles([
      XFile(path),
    ], text: 'Translated: ${job.documentName}');
  }
}

/// Internal helper for file entries with path + bytes
class _FileEntry {
  final String path;
  final List<int> bytes;
  _FileEntry(this.path, this.bytes);
}
