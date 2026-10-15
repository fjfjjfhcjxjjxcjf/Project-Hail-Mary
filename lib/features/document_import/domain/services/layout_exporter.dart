import 'dart:convert';
import 'dart:developer' as dev;
import 'dart:io';
import 'dart:ui';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart' hide PdfDocument;
import 'package:pdf/widgets.dart' as pw;
import 'package:syncfusion_flutter_pdf/pdf.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import '../entities/document_element.dart';
import '../entities/document_content.dart';
import '../../../translation/domain/entities/translation_job.dart';

class LayoutExporter {
  static final Map<String, pw.Font> _fontCache = {};
  static final Map<String, String> _langToFont = {
    'fa': 'assets/fonts/NotoSansArabic-Regular.ttf',
    'ar': 'assets/fonts/NotoSansArabic-Regular.ttf',
    'he': 'assets/fonts/NotoSansHebrew.ttf',
    'ur': 'assets/fonts/NotoSansArabic-Regular.ttf',
    'ja': 'assets/fonts/NotoSansJP.ttf',
    'ko': 'assets/fonts/NotoSansKR.ttf',
    'zh': 'assets/fonts/NotoSansSC.ttf',
  };
  static final RegExp _footnoteRegex = RegExp(
    r'\[FOOTNOTE:\s*(.*?)\s*-\s*(.*?)\]',
  );
  static final RegExp _markdownBoldRegex = RegExp(r'\*\*(.*?)\*\*');
  static final RegExp _markdownItalicRegex = RegExp(r'\*(.*?)\*');
  static final RegExp _markdownHeaderRegex = RegExp(r'^#{1,6}\s+(.*)');

  /// Checks if text contains RTL characters (Arabic, Persian, Hebrew, etc.)
  static bool _containsRtl(String text) {
    return RegExp(
      r'[\u0600-\u06FF\u0750-\u077F\u08A0-\u08FF\uFB50-\uFDFF\uFE70-\uFEFF]',
    ).hasMatch(text);
  }

  /// Returns the font asset path for a given language code.
  static String _fontPathForLanguage(String languageCode) {
    final lower = languageCode.toLowerCase();
    if (_langToFont.containsKey(lower)) {
      return _langToFont[lower]!;
    }
    // Check if any stored key contains this language
    for (final entry in _langToFont.entries) {
      if (entry.key.contains(lower) || lower.contains(entry.key)) {
        return entry.value;
      }
    }
    return 'assets/fonts/Lora-Regular.ttf';
  }

  /// Loads a font from assets, caching by asset path.
  static Future<pw.Font> _loadFont(String assetPath) async {
    if (_fontCache.containsKey(assetPath)) {
      return _fontCache[assetPath]!;
    }
    try {
      final data = await rootBundle.load(assetPath);
      final font = pw.Font.ttf(data);
      _fontCache[assetPath] = font;
      return font;
    } catch (e, st) {
      dev.log('Failed to load font $assetPath: $e\n$st', level: 900);
      // Fallback to Lora for Latin glyphs
      final fallbackPath = 'assets/fonts/Lora-Regular.ttf';
      if (assetPath == fallbackPath) rethrow;
      return _loadFont(fallbackPath);
    }
  }

  /// Resolves appropriate fonts based on layout content and language.
  /// Returns (primaryFont, latinFallbackFont).
  static Future<(pw.Font primary, pw.Font fallback)> _resolveFonts(
    DocumentLayout layout,
    String? aiForeword,
  ) async {
    // Determine the dominant language from layout or foreword
    String primaryLang = 'en';
    if (layout.defaultDirection == 'rtl') {
      primaryLang = 'fa';
    }
    if (aiForeword != null && _containsRtl(aiForeword)) {
      primaryLang = 'fa';
    }
    // Check first few text blocks for language hint
    for (final block in layout.allTextBlocks.take(5)) {
      if (block.language.isNotEmpty &&
          _langToFont.containsKey(block.language.toLowerCase())) {
        primaryLang = block.language.toLowerCase();
        break;
      }
    }

    final fontAsset = _fontPathForLanguage(primaryLang);
    final primaryFont = await _loadFont(fontAsset);
    final latinFont = await _loadFont('assets/fonts/Lora-Regular.ttf');
    return (primaryFont, latinFont);
  }

  /// Paragraph-style merge: groups consecutive TextBlock elements that share
  /// identical font size and boldness into one combined string.
  static List<_ParaGroup> _mergeParagraphs(List<DocumentElement> elements) {
    final result = <_ParaGroup>[];
    String? lastKey;
    StringBuffer? buf;
    double? lastSize;
    bool? lastBold;

    for (final element in elements) {
      if (element is! TextBlock || element.text.trim().isEmpty) continue;

      final isBold = _markdownBoldRegex.hasMatch(element.text);
      final key = '${element.fontSize}_${isBold}';

      if (lastKey != key || lastSize != element.fontSize || lastBold != isBold) {
        if (buf != null) {
          result.add(_ParaGroup(lastKey!, buf.toString()));
        }
        lastKey = key;
        lastSize = element.fontSize;
        lastBold = isBold;
        buf = StringBuffer(element.text);
      } else {
        buf!.write('\n${element.text}');
      }
    }
    if (buf != null) {
      result.add(_ParaGroup(lastKey!, buf.toString()));
    }
    return result;
  }

  /// Exports a DocumentLayout to PDF using the pdf package with MultiPage.
  /// Respects layout.defaultDirection for RTL/LTR layout.
  /// When share is true, opens the system share sheet after saving.
  /// Saves to [getTemporaryDirectory]; use exportPdfBytes + FilePicker for
  /// user-chosen save locations.
  static Future<String> exportToPdf({
    required DocumentLayout layout,
    required String fileName,
    String direction = 'ltr',
    String? aiForeword,
    bool share = true,
  }) async {
    final bytes = await exportPdfBytes(
      layout: layout,
      direction: direction,
      aiForeword: aiForeword,
    );

    // Write to temporary directory for reliable sharing on Android
    final dir = await getTemporaryDirectory();
    final filePath = '${dir.path}/$fileName';
    final file = File(filePath);
    await file.writeAsBytes(bytes);

    if (share) {
      await Share.shareXFiles([XFile(filePath)],
          subject: fileName, text: 'Translated: ${layout.title}');
    }

    return filePath;
  }

  /// Generates PDF bytes using syncfusion_flutter_pdf for proper RTL/Arabic
  /// shaping support. Uses NotoSansArabic-Regular.ttf as primary font with
  /// NotoSans.ttf as fallback for Latin-only blocks. Handles pagination by
  /// adding new pages when content exceeds page bounds.
  static Future<Uint8List> exportPdfBytes({
    required DocumentLayout layout,
    String direction = 'ltr',
    String? aiForeword,
  }) async {
    final effectiveDirection =
        (layout.defaultDirection == 'rtl' ||
            (aiForeword != null && _containsRtl(aiForeword)))
        ? 'rtl'
        : direction;
    final isRtl = effectiveDirection == 'rtl';

    // Load fonts for syncfusion
    final arabicFontData = await _loadFontBytes('assets/fonts/NotoSansArabic-Regular.ttf');
    final loraFontData = await _loadFontBytes('assets/fonts/Lora-Regular.ttf');

    final arabicFont = PdfTrueTypeFont(arabicFontData, 12);

    final document = PdfDocument();
    document.pageSettings.margins.all = 72;

    // The font data contains both Arabic/Persian and Latin glyphs (Vazirmatn)

    // Add foreword page if present
    if (aiForeword != null && aiForeword.trim().isNotEmpty) {
      final page = document.pages.add();
      final pageSize = page.getClientSize();
      final graphics = page.graphics;

      const double forewordMargin = 72.0;
      final title = isRtl ? '\u067E\u06CC\u0634\u06AF\u0641\u062A\u0627\u0631' : 'Foreword';
      graphics.drawString(
        title,
        arabicFont,
        brush: PdfBrushes.black,
        bounds: Rect.fromLTWH(forewordMargin, 0, pageSize.width - forewordMargin * 2, 50),
        format: PdfStringFormat(
          textDirection: PdfTextDirection.rightToLeft,
          alignment: PdfTextAlignment.right,
        ),
      );

      final textFormat = PdfStringFormat(
        textDirection: isRtl ? PdfTextDirection.rightToLeft : PdfTextDirection.leftToRight,
      );
      graphics.drawString(
        aiForeword!,
        arabicFont,
        brush: PdfBrushes.black,
        bounds: Rect.fromLTWH(forewordMargin, 50, pageSize.width - forewordMargin * 2, pageSize.height - 60),
        format: textFormat,
      );
    }

    // Add content pages
    for (final page in layout.pages) {
      if (page.elements.isEmpty) continue;

      var pdfPage = document.pages.add();
      var pageSize = pdfPage.getClientSize();
      var graphics = pdfPage.graphics;

      final margin = 72.0;
      double yOffset = margin;

      // Group consecutive text blocks with matching styles into paragraphs
      final paraGroups = _mergeParagraphs(page.elements);

      for (final group in paraGroups) {
        final rawText = group.text;

        // Strip footnote markers from main text
        String displayText = rawText;
        for (final match in _footnoteRegex.allMatches(rawText)) {
          displayText = displayText.replaceRange(match.start, match.end, '');
        }
        displayText = displayText
            .replaceAll(_markdownBoldRegex, r'$1')
            .replaceAll(_markdownItalicRegex, r'$1')
            .replaceAll('\u200c', '')
            .replaceAll('\r', '')
            .trim();

        if (displayText.isEmpty) continue;

        // Parse the style key
        final parts = group.key.split('_');
        final fontSize = double.tryParse(parts[0] ?? '12') ?? 12.0;
        final isBold = parts.length > 1 && parts[1] == 'true';
        final isHeader = _markdownHeaderRegex.hasMatch(displayText);
        final effectiveSize = isHeader ? fontSize * 1.5 : fontSize;

        // Choose font based on whether text contains RTL characters
        final useArabic = _containsRtl(displayText);

        final scaledFont = PdfTrueTypeFont(
          useArabic ? arabicFontData : loraFontData,
          effectiveSize,
        );
        final textFormat = PdfStringFormat(
          textDirection: useArabic ? PdfTextDirection.rightToLeft : PdfTextDirection.leftToRight,
          alignment: useArabic ? PdfTextAlignment.right : PdfTextAlignment.left,
        );

        // Estimate text height for pagination
        final estimatedHeight = (effectiveSize * 1.2) *
            (displayText.length / 80.0).ceil().toDouble() + 5;

        // Fix pagination: add new page when content exceeds page bounds
        if (yOffset + estimatedHeight > pageSize.height - margin) {
          // Content exceeds current page — add a new page
          pdfPage = document.pages.add();
          pageSize = pdfPage.getClientSize();
          graphics = pdfPage.graphics;
          yOffset = margin;
        }

        graphics.drawString(
          displayText,
          scaledFont,
          brush: PdfBrushes.black,
          bounds: Rect.fromLTWH(
            margin,
            yOffset,
            pageSize.width - margin * 2,
            pageSize.height - yOffset - margin,
          ),
          format: textFormat,
        );

        yOffset += estimatedHeight + 5;

        // Extract and render footnotes separately
        for (final match in _footnoteRegex.allMatches(rawText)) {
          final footnoteText = '${match.group(1)}: ${match.group(2)}';
          final footnoteFont = PdfTrueTypeFont(arabicFontData, 9);
          final footnoteFormat = PdfStringFormat(
            textDirection: isRtl ? PdfTextDirection.rightToLeft : PdfTextDirection.leftToRight,
          );
          graphics.drawString(
            footnoteText,
            footnoteFont,
            brush: PdfBrushes.black,
            bounds: Rect.fromLTWH(margin + 16, yOffset, pageSize.width - margin * 2 - 16, pageSize.height - yOffset - margin),
            format: footnoteFormat,
          );
          yOffset += effectiveSize * 1.5 + 4;
        }
      }

      // Render image blocks
      for (final element in page.elements) {
        if (element is ImageBlock && element.imageBytes.isNotEmpty) {
          final img = PdfBitmap(element.imageBytes);
          final imgWidth = img.width.toDouble();
          final imgHeight = img.height.toDouble();

          if (yOffset + imgHeight > pageSize.height - margin) {
            pdfPage = document.pages.add();
            pageSize = pdfPage.getClientSize();
            graphics = pdfPage.graphics;
            yOffset = margin;
          }

          graphics.drawImage(
            img,
            Rect.fromLTWH(margin, yOffset, imgWidth, imgHeight),
          );
          yOffset += imgHeight + 8;
        }
      }
    }

    final List<int> rawBytes = await document.save();
    document.dispose();
    return Uint8List.fromList(rawBytes);
  }

  /// Loads font bytes from assets as Uint8List.
  static Future<Uint8List> _loadFontBytes(String assetPath) async {
    final data = await rootBundle.load(assetPath);
    return data.buffer.asUint8List();
  }

  /// Builds a foreword page widget.
  static pw.Widget _buildForewordPage(
    String foreword,
    bool isRtl,
    pw.Font primaryFont,
    pw.Font latinFont,
  ) {
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Center(
          child: pw.Text(
            isRtl ? 'پیشگفتار' : 'Foreword',
            style: pw.TextStyle(
              font: primaryFont,
              fontSize: 20,
              fontWeight: pw.FontWeight.bold,
            ),
          ),
        ),
        pw.SizedBox(height: 20),
        pw.Expanded(
          child: pw.Text(
            foreword,
            style: pw.TextStyle(
              font: primaryFont,
              fontSize: 12,
            ),
            textAlign: isRtl ? pw.TextAlign.right : pw.TextAlign.left,
          ),
        ),
      ],
    );
  }

  /// Builds a content page widget with proper pagination.
  static pw.Widget _buildContentPage(
    PageLayout page,
    bool isRtl,
    pw.Font primaryFont,
    pw.Font latinFont,
  ) {
    final widgets = <pw.Widget>[];

    // Group consecutive text blocks with matching styles into paragraphs
    final paraGroups = _mergeParagraphs(page.elements);

    for (final group in paraGroups) {
      final rawText = group.text;

      // Strip footnote markers from main text
      String displayText = rawText;
      for (final match in _footnoteRegex.allMatches(rawText)) {
        displayText = displayText.replaceRange(match.start, match.end, '');
      }
      displayText = displayText
          .replaceAll(_markdownBoldRegex, r'$1')
          .replaceAll(_markdownItalicRegex, r'$1')
          .trim();

      if (displayText.isEmpty) continue;

      // Parse the style key
      final parts = group.key.split('_');
      final fontSize = double.tryParse(parts[0] ?? '12') ?? 12.0;
      final isBold = parts.length > 1 && parts[1] == 'true';
      final isHeader = _markdownHeaderRegex.hasMatch(displayText);
      final effectiveSize = isHeader ? fontSize * 1.5 : fontSize;

      widgets.add(
        pw.Paragraph(
          text: displayText,
          style: pw.TextStyle(
            font: primaryFont,
            fontSize: effectiveSize,
            fontWeight: isBold ? pw.FontWeight.bold : pw.FontWeight.normal,
          ),
          textAlign: isRtl ? pw.TextAlign.right : pw.TextAlign.left,
        ),
      );

      // Extract and render footnotes separately
      for (final match in _footnoteRegex.allMatches(rawText)) {
        widgets.add(
          pw.Padding(
            padding: const pw.EdgeInsets.only(left: 16, bottom: 4),
            child: pw.Text(
              '${match.group(1)}: ${match.group(2)}',
              style: pw.TextStyle(font: primaryFont, fontSize: 9),
            ),
          ),
        );
      }
    }

    // Render image blocks
    for (final element in page.elements) {
      if (element is ImageBlock && element.imageBytes.isNotEmpty) {
        widgets.add(
          pw.Container(
            margin: const pw.EdgeInsets.only(bottom: 8),
            child: pw.Image(
              pw.MemoryImage(element.imageBytes),
            ),
          ),
        );
      }
    }

    return pw.Column(
      crossAxisAlignment: isRtl
          ? pw.CrossAxisAlignment.end
          : pw.CrossAxisAlignment.start,
      children: widgets,
    );
  }

  static String _mimeTypeForExtension(String ext) {
    switch (ext.toLowerCase()) {
      case 'pdf':
        return 'application/pdf';
      case 'docx':
        return 'application/vnd.openxmlformats-officedocument.wordprocessingml.document';
      case 'epub':
        return 'application/epub+zip';
      case 'json':
        return 'application/json';
      case 'html':
        return 'text/html';
      case 'md':
        return 'text/markdown';
      case 'txt':
        return 'text/plain';
      default:
        return 'application/octet-stream';
    }
  }

  /// Shares file content using the share_plus package.
  /// Uses XFile.fromData to avoid relying on the file path returned by
  /// FilePicker.platform.saveFile, which may be a synthetic Downloads path
  /// rather than the actual save location on Android SAF.
  /// The name and mimeType are passed so that receiving apps can identify
  /// the file type correctly. Note: on io platforms, cross_file's XFile.fromData
  /// ignores the name parameter (uses path instead), so we also pass mimeType
  /// for content-type identification. The subject parameter provides the name
  /// in the share sheet UI.
  static Future<void> shareFile(Uint8List bytes, String fileName) async {
    final ext = fileName.split('.').last;
    await Share.shareXFiles(
      [XFile.fromData(bytes, name: fileName, mimeType: _mimeTypeForExtension(ext))],
      subject: fileName,
    );
  }

  /// Exports to DOCX (Office Open XML) format using the archive package.
  /// Produces a genuine .docx ZIP archive containing document.xml,
  /// [Content_Types].xml, and core metadata — valid for Microsoft Word and LibreOffice.
  static Future<String> exportToDocx({
    required DocumentLayout layout,
    required String fileName,
    String direction = 'ltr',
  }) async {
    final bytes = await exportDocxBytes(
      layout: layout,
      direction: direction,
    );
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/$fileName');
    await file.writeAsBytes(bytes, flush: true);
    return file.path;
  }

  /// Generates DOCX (OOXML) bytes only — does NOT write to disk.
  /// Callers can save the returned bytes via FilePicker.platform.saveFile.
  static Future<Uint8List> exportDocxBytes({
    required DocumentLayout layout,
    String direction = 'ltr',
  }) async {
    final archive = Archive();

    // [Content_Types].xml — must be first entry, stored uncompressed
    const contentTypes = '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">
  <Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>
  <Default Extension="xml" ContentType="application/xml"/>
  <Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/>
  <Override PartName="/docProps/core.xml" ContentType="application/vnd.openxmlformats-package.core-properties+xml"/>
  <Override PartName="/docProps/app.xml" ContentType="application/vnd.openxmlformats-package.extended-properties+xml"/>
</types>''';
    archive.add(ArchiveFile.noCompress(
      '[Content_Types].xml',
      utf8.encode(contentTypes).length,
      utf8.encode(contentTypes),
    ));

    // _rels/.rels
    const relsXml = '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
  <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/>
  <Relationship Id="rId2" Type="http://schemas.openxmlformats.org/package/2006/relationships/metadata/core-properties" Target="docProps/core.xml"/>
  <Relationship Id="rId3" Type="http://schemas.openxmlformats.org/package/2006/relationships/metadata/extended-properties" Target="docProps/app.xml"/>
</Relationships>''';
    archive.add(ArchiveFile(
      '_rels/.rels',
      utf8.encode(relsXml).length,
      utf8.encode(relsXml),
    ));

    // docProps/core.xml
    final coreXml = _buildDocPropsCore(layout.title, layout.author);
    archive.add(ArchiveFile(
      'docProps/core.xml',
      utf8.encode(coreXml).length,
      utf8.encode(coreXml),
    ));

    // docProps/app.xml
    const appXml = '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Properties xmlns="http://schemas.openxmlformats.org/officeDocument/2006/extended-properties">
  <Application>Holkimanyus</Application>
  <DocSecurity>0</DocSecurity>
  <ScaleFactor>100</ScaleFactor>
  <Orientation>Portrait</Orientation>
  <PageSize>Letter</PageSize>
</Properties>''';
    archive.add(ArchiveFile(
      'docProps/app.xml',
      utf8.encode(appXml).length,
      utf8.encode(appXml),
    ));

    // word/_rels/document.xml.rels
    const docRelsXml = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"/>';
    archive.add(ArchiveFile(
      'word/_rels/document.xml.rels',
      utf8.encode(docRelsXml).length,
      utf8.encode(docRelsXml),
    ));

    // word/document.xml — the actual document content
    final documentXml = _buildDocxDocumentXml(layout, direction);
    archive.add(ArchiveFile(
      'word/document.xml',
      utf8.encode(documentXml).length,
      utf8.encode(documentXml),
    ));

    // word/fontTable.xml
    const fontTableXml = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n<fonts xmlns="http://schemas.openxmlformats.org/wordprocessingml/2006/main"/>';
    archive.add(ArchiveFile(
      'word/fontTable.xml',
      utf8.encode(fontTableXml).length,
      utf8.encode(fontTableXml),
    ));

    // word/settings.xml
    const settingsXml = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n<w:settings xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"/>';
    archive.add(ArchiveFile(
      'word/settings.xml',
      utf8.encode(settingsXml).length,
      utf8.encode(settingsXml),
    ));

    return Uint8List.fromList(ZipEncoder().encode(archive)!);
  }

  static String _buildDocPropsCore(String title, String? author) {
    final now = DateTime.now().toUtc().toIso8601String();
    return '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n'
        '<cp:coreProperties xmlns:cp="http://schemas.openxmlformats.org/package/2006/metadata/core-properties" xmlns:dc="http://purl.org/dc/elements/1.1/" xmlns:dcterms="http://purl.org/dc/terms/" xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance">'
        '  <dc:title>${_xmlEscape(title)}</dc:title>\n'
        '  <dc:creator>${_xmlEscape(author ?? "")}</dc:creator>\n'
        '  <dcterms:created xsi:type="dcterms:dateTime">${now}</dcterms:created>\n'
        '  <dcterms:modified xsi:type="dcterms:dateTime">${now}</dcterms:modified>\n'
        '</cp:coreProperties>';
  }

  static String _buildDocxDocumentXml(DocumentLayout layout, String direction) {
    final isRtl = direction == 'rtl' || layout.defaultDirection == 'rtl';
    final dirAttr = isRtl ? ' w:bidiVisual="1"' : '';

    final buffer = StringBuffer();
    buffer.writeln('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>');
    buffer.writeln('<w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"$dirAttr>');
    buffer.writeln('  <w:body>');

    for (final page in layout.pages) {
      if (layout.pages.length > 1) {
        buffer.writeln('    <w:p>');
        buffer.writeln('      <w:r>');
        buffer.writeln('        <w:t>--- Page ${page.pageNumber} ---</w:t>');
        buffer.writeln('      </w:r>');
        buffer.writeln('    </w:p>');
      }
      for (final element in page.elements) {
        if (element is TextBlock && element.text.trim().isNotEmpty) {
          final lines = element.text.split('\n');
          for (final line in lines) {
            final trimmed = line.trim();
            if (trimmed.isEmpty) continue;

            final headerMatch = _markdownHeaderRegex.firstMatch(trimmed);
            if (headerMatch != null) {
              final level = headerMatch.group(0)!.indexOf('#') + 1;
              final heading = trimmed.replaceAll(RegExp(r'^#{1,6}\s*'), '');
              buffer.writeln('    <w:p>');
              buffer.writeln('      <w:pPr><w:pStyle w:val="Heading$level"/></w:pPr>');
              buffer.writeln('      <w:r>');
              buffer.writeln('        <w:t>${_xmlEscape(heading)}</w:t>');
              buffer.writeln('      </w:r>');
              buffer.writeln('    </w:p>');
            } else {
              var text = trimmed;
              final isBold = _markdownBoldRegex.hasMatch(text);
              final isItalic = _markdownItalicRegex.hasMatch(text);
              text = text.replaceAll(_markdownBoldRegex, r'$1');
              text = text.replaceAll(_markdownItalicRegex, r'$1');

              buffer.writeln('    <w:p>');
              buffer.writeln('      <w:r>');
              if (isBold) buffer.writeln('        <w:rPr><w:b/></w:rPr>');
              if (isItalic) buffer.writeln('        <w:rPr><w:i/></w:rPr>');
              buffer.writeln('        <w:t>${_xmlEscape(text)}</w:t>');
              buffer.writeln('      </w:r>');
              buffer.writeln('    </w:p>');
            }
          }
        }
      }
    }

    buffer.writeln('  </w:body>');
    buffer.writeln('</w:document>');
    return buffer.toString();
  }

  /// Exports to EPUB 3 format — proper ZIP archive with manifest, spine, NCX, and XHTML content.
  static Future<String> exportToEpub({
    required DocumentLayout layout,
    required String fileName,
  }) async {
    final bytes = await exportEpubBytes(layout: layout);
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/$fileName');
    await file.writeAsBytes(bytes);
    return file.path;
  }

  /// Generates EPUB 3 bytes only — does NOT write to disk.
  /// Callers can save the returned bytes via FilePicker.platform.saveFile.
  static Future<Uint8List> exportEpubBytes({
    required DocumentLayout layout,
  }) async {
    final archive = Archive();

    // mimetype must be first entry, stored uncompressed
    archive.add(ArchiveFile.noCompress('mimetype', 20, 'application/epub+zip'.codeUnits));

    // META-INF/container.xml
    const containerXml = '''<?xml version="1.0" encoding="UTF-8"?>
<container version="1.0" xmlns="urn:oasis:names:tc:opendocument:xmlns:container">
  <rootfiles>
    <rootfile full-path="OEBPS/content.opf" media-type="application/oebps-package+xml"/>
  </rootfiles>
</container>''';
    archive.add(ArchiveFile(
      'META-INF/container.xml',
      utf8.encode(containerXml).length,
      utf8.encode(containerXml),
    ));

    // Collect text blocks page by page as XHTML files
    final chapters = <String>[];
    for (int pi = 0; pi < layout.pages.length; pi++) {
      final page = layout.pages[pi];
      final pageHtml = _buildPageXhtml(layout.title, page, pi);
      final pageBytes = utf8.encode(pageHtml);
      final pageNum = pi + 1;
      archive.add(ArchiveFile('OEBPS/chapter_$pageNum.xhtml', pageBytes.length, pageBytes));
      chapters.add('chapter_$pageNum.xhtml');
    }

    // content.opf
    final opfContent = _buildOpf(layout.title, layout.author, chapters);
    archive.add(ArchiveFile('OEBPS/content.opf', utf8.encode(opfContent).length, utf8.encode(opfContent)));

    // toc.ncx
    const ncxContent = '''<?xml version="1.0" encoding="UTF-8"?>
<ncx xmlns="http://www.daisy.org/z3986/2005/ncx/" version="2005-1">
  <head><meta name="dtb:uid" content="holkimanyus"/></head>
  <docTitle><text>Translation</text></docTitle>
  <navMap></navMap>
</ncx>''';
    archive.add(ArchiveFile('OEBPS/toc.ncx', utf8.encode(ncxContent).length, utf8.encode(ncxContent)));

    return Uint8List.fromList(ZipEncoder().encode(archive)!);
  }

  static String _buildPageXhtml(String title, PageLayout page, int pageNum) {
    final hasRtl = _containsRtl(page.elements.expand((e) => e is TextBlock ? [e.text] : []).join(''));
    final dirAttr = hasRtl ? ' dir="rtl"' : '';
    final langAttr = hasRtl ? ' lang="fa"' : '';

    final buffer = StringBuffer();
    buffer.writeln('<?xml version="1.0" encoding="UTF-8"?>');
    buffer.writeln('<!DOCTYPE html>');
    buffer.writeln('<html xmlns="http://www.w3.org/1999/xhtml"$dirAttr$langAttr>');
    buffer.writeln('<head>');
    buffer.writeln('  <title>Page $pageNum</title>');
    buffer.writeln('  <style>');
    buffer.writeln('    body { font-family: serif; margin: 1em; line-height: 1.6; }');
    buffer.writeln('    h1 { text-align: center; margin-bottom: 1em; }');
    if (hasRtl) {
      buffer.writeln('    p { direction: rtl; text-align: right; }');
    }
    buffer.writeln('  </style>');
    buffer.writeln('</head>');
    buffer.writeln('<body>');
    if (pageNum == 1 && title.isNotEmpty) {
      buffer.writeln('  <h1>${_xmlEscape(title)}</h1>');
    }
    for (final element in page.elements) {
      if (element is TextBlock && element.text.trim().isNotEmpty) {
        buffer.writeln('  <p>${_xmlEscape(element.text)}</p>');
      }
    }
    buffer.writeln('</body>');
    buffer.writeln('</html>');
    return buffer.toString();
  }

  static String _buildOpf(String title, String author, List<String> chapters) {
    final buffer = StringBuffer();
    buffer.writeln('<?xml version="1.0" encoding="UTF-8"?>');
    buffer.writeln('<package xmlns="http://www.idpf.org/2007/opf" unique-identifier="id" version="3.0">');
    buffer.writeln('  <metadata xmlns:dc="http://purl.org/dc/elements/1.1/">');
    buffer.writeln('    <dc:title>${_xmlEscape(title)} - Translation</dc:title>');
    if (author.isNotEmpty) {
      buffer.writeln('    <dc:creator>${_xmlEscape(author)}</dc:creator>');
    }
    buffer.writeln('    <dc:language>en</dc:language>');
    buffer.writeln('    <dc:identifier id="id">holkimanyus-${DateTime.now().millisecondsSinceEpoch}</dc:identifier>');
    buffer.writeln('  </metadata>');
    buffer.writeln('  <manifest>');
    buffer.writeln('    <item id="content" href="content.opf" media-type="application/oebps-package+xml" properties="nav"/>');
    for (int i = 0; i < chapters.length; i++) {
      buffer.writeln('    <item id="chap$i" href="${chapters[i]}" media-type="application/xhtml+xml"/>');
    }
    buffer.writeln('  </manifest>');
    buffer.writeln('  <spine>');
    for (int i = 0; i < chapters.length; i++) {
      buffer.writeln('    <itemref idref="chap$i"/>');
    }
    buffer.writeln('  </spine>');
    buffer.writeln('</package>');
    return buffer.toString();
  }

  /// Exports to JSON format.
  static Future<String> exportToJson({
    required DocumentLayout layout,
    required String fileName,
  }) async {
    final data = <String, dynamic>{
      'title': layout.title,
      'author': layout.author,
      'pages': layout.pages
          .map(
            (p) => <String, dynamic>{
              'pageNumber': p.pageNumber,
              'elements': p.elements
                  .map(
                    (e) => e is TextBlock
                        ? <String, dynamic>{'type': 'text', 'text': e.text}
                        : <String, dynamic>{'type': 'image'},
                  )
                  .toList(),
            },
          )
          .toList(),
    };
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/$fileName.json');
    await file.writeAsString(jsonEncode(data));
    return file.path;
  }

  /// Extracts text from a DocumentLayout as Markdown.
  static String toMarkdown(DocumentLayout layout) {
    final buffer = StringBuffer();
    if (layout.title.isNotEmpty) {
      buffer.writeln('# ${layout.title}');
      buffer.writeln();
    }
    for (final page in layout.pages) {
      for (final element in page.elements) {
        if (element is TextBlock && element.text.isNotEmpty) {
          buffer.writeln(element.text);
          buffer.writeln();
        }
      }
    }
    return buffer.toString();
  }

  /// Extracts text from a DocumentLayout as HTML.
  static String toHtml(DocumentLayout layout) {
    final buffer = StringBuffer();
    buffer.writeln('<!DOCTYPE html>');
    buffer.writeln(
      '<html><head><meta charset="UTF-8"><title>${layout.title}</title></head><body>',
    );
    if (layout.title.isNotEmpty) {
      buffer.writeln('<h1>${layout.title}</h1>');
    }
    for (final page in layout.pages) {
      for (final element in page.elements) {
        if (element is TextBlock && element.text.isNotEmpty) {
          buffer.writeln('<p>${element.text}</p>');
        }
      }
    }
    buffer.writeln('</body></html>');
    return buffer.toString();
  }

  static String _xmlEscape(String text) {
    return text
        .replaceAll('&', '&amp;')
        .replaceAll('<', '&lt;')
        .replaceAll('>', '&gt;')
        .replaceAll('"', '&quot;')
        .replaceAll("'", '&apos;');
  }
}

/// Helper class for grouped paragraph data.
class _ParaGroup {
  final String key;
  final String text;
  const _ParaGroup(this.key, this.text);
}
