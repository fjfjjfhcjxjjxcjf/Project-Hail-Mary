import 'dart:convert';
import 'dart:developer' as dev;
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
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
  /// Shares the resulting file via system share sheet.
  static Future<String> exportToPdf({
    required DocumentLayout layout,
    required String fileName,
    String direction = 'ltr',
    String? aiForeword,
    bool share = true,
  }) async {
    // Respect layout.defaultDirection over passed direction
    final effectiveDirection =
        (layout.defaultDirection == 'rtl' ||
            (aiForeword != null && _containsRtl(aiForeword)))
            ? 'rtl'
            : direction;
    final isRtl = effectiveDirection == 'rtl';

    // Load fonts upfront — Arabic font for RTL text, Lora for Latin fallback
    final (arabicFont, latinFont) = await _resolveFonts(layout, aiForeword);

    // Build all pages as widgets for MultiPage
    final pages = <pw.Widget>[];

    // Optional foreword page
    if (aiForeword != null && aiForeword.trim().isNotEmpty) {
      pages.add(_buildForewordPage(aiForeword, isRtl, arabicFont, latinFont));
    }

    // Content pages — merge paragraphs per page
    for (final page in layout.pages) {
      pages.add(_buildContentPage(page, isRtl, arabicFont, latinFont));
    }

    // Create document with metadata
    final document = pw.Document(
      title: layout.title,
      author: layout.author,
    );

    document.addPage(
      pw.MultiPage(
        theme: pw.ThemeData.withFont(
          base: arabicFont,
          fontFallback: [latinFont],
        ),
        build: (pw.Context context) => pages,
      ),
    );

    final bytes = await document.save();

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

  /// Builds a foreword page widget.
  static pw.Widget _buildForewordPage(
    String foreword,
    bool isRtl,
    pw.Font arabicFont,
    pw.Font latinFont,
  ) {
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Center(
          child: pw.Text(
            isRtl ? 'پیشگفتار' : 'Foreword',
            style: pw.TextStyle(
              font: arabicFont,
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
              font: arabicFont,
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
    pw.Font arabicFont,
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
            font: arabicFont,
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
              style: pw.TextStyle(font: arabicFont, fontSize: 9),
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

  /// Shares a file using the share_plus package.
  static Future<void> shareFile(String filePath, String fileName) async {
    await Share.shareXFiles([XFile(filePath)], subject: fileName);
  }

  /// Exports to Docx format (placeholder - requires additional dependencies).
  static Future<String> exportToDocx({
    required DocumentLayout layout,
    required String fileName,
    String direction = 'ltr',
  }) async {
    final html = toHtml(layout);
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/$fileName');
    await file.writeAsString(html);
    return file.path;
  }

  /// Exports to EPUB 3 format — proper ZIP archive with manifest, spine, NCX, and XHTML content.
  static Future<String> exportToEpub({
    required DocumentLayout layout,
    required String fileName,
  }) async {
    final archive = Archive();

    // mimetype must be first entry, stored uncompressed
    archive.add(ArchiveFile('mimetype', 20, 'application/epub+zip'.codeUnits));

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

    final bytes = ZipEncoder().encode(archive)!;
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/$fileName');
    await file.writeAsBytes(bytes);
    return file.path;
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
