import 'dart:io';
import 'dart:convert';
import 'dart:ui';
import 'dart:typed_data';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart';
import 'package:archive/archive.dart';
import 'package:flutter/services.dart'; // For loading assets
import '../entities/document_element.dart';
import 'document_serializers.dart';

/// Layout-aware exporter: places translated text at original positions
/// and embeds images from the original document.
class LayoutExporter {

  /// Export DocumentLayout to PDF with text at original positions.
  /// Handles RTL, text wrapping, and proper margins.
  static Future<String> exportToPdf({
    required DocumentLayout layout,
    required String fileName,
    String direction = 'ltr',
  }) async {
    final document = PdfDocument();
    document.pageSettings.margins.all = 36; // 0.5 inch margins

    final isRtl = direction == 'rtl';

    for (final page in layout.pages) {
      final pdfPage = document.pages.add();
      final graphics = pdfPage.graphics;

      // Get usable page area
      final pageWidth = pdfPage.getClientSize().width;
      final pageHeight = pdfPage.getClientSize().height;
      final margin = 36.0;

      double currentY = margin;

      for (final element in page.elements) {
        if (element is TextBlock && element.text.trim().isNotEmpty) {
          // Choose font based on text content (with Persian/Arabic support)
          final font = await _selectFont(element);

          // Calculate available width
          final availableWidth = pageWidth - (margin * 2);

          // Word-wrap the text
          final lines = _wrapText(element.text, font, element.fontSize, availableWidth);
          final lineHeight = element.fontSize * 1.4;

          for (final line in lines) {
            if (currentY + lineHeight > pageHeight - margin) {
              break; // Don't overflow page
            }

            // Calculate position
            double x = margin;
            if (isRtl) {
              // For RTL: right-align
              final textWidth = font.measureString(line).width;
              x = pageWidth - margin - textWidth;
            } else if (element.x > margin) {
              x = element.x;
            }

            // Clamp x to page bounds
            x = x.clamp(margin, pageWidth - margin);

            try {
              graphics.drawString(
                line,
                font,
                bounds: Rect.fromLTWH(x, currentY, availableWidth, lineHeight),
                format: PdfStringFormat(
                  alignment: isRtl ? PdfTextAlignment.right : PdfTextAlignment.left,
                ),
              );
            } catch (_) {
              // Skip unrenderable characters
            }

            currentY += lineHeight;
          }

          currentY += 4; // Small gap between paragraphs
        } else if (element is ImageBlock) {
          try {
            final image = PdfBitmap(element.imageBytes);
            final imgWidth = element.width.clamp(50.0, pageWidth - margin * 2).toDouble();
            final imgHeight = element.height.clamp(50.0, pageHeight - currentY - margin).toDouble();

            if (currentY + imgHeight <= pageHeight - margin) {
              graphics.drawImage(
                image,
                Rect.fromLTWH(margin, currentY, imgWidth, imgHeight),
              );
              currentY += imgHeight + 8;
            }
          } catch (_) {}
        } else if (element is TableBlock) {
          // Render table as text
          for (final row in element.rows) {
            final rowText = row.join(' | ');
            final font = PdfStandardFont(PdfFontFamily.courier, 9);

            if (currentY + 14 > pageHeight - margin) break;

            try {
              graphics.drawString(
                rowText,
                font,
                bounds: Rect.fromLTWH(margin, currentY, pageWidth - margin * 2, 14),
              );
            } catch (_) {}

            currentY += 14;
          }
          currentY += 4;
        }
      }
    }

    final dir = await getApplicationDocumentsDirectory();
    final file = File('${dir.path}/$fileName');
    final bytes = document.saveSync();
    document.dispose();
    await file.writeAsBytes(bytes);
    return file.path;
  }

  // Cached font data
  static Map<double, PdfFont> _cachedPersianFonts = {};

  /// Select appropriate font based on text content (supports Persian/Arabic).
  static Future<PdfFont> _selectFont(TextBlock element) async {
    final isBold = element.fontWeight == 'bold';
    final isItalic = element.fontStyle == 'italic';
    final size = element.fontSize.clamp(8.0, 24.0);

    // Check if text is predominantly Persian/Arabic
    final hasRtlChars = RegExp(r'[\u0600-\u06FF\u0750-\u077F\u08A0-\u08FF\uFB50-\uFDFF\uFE70-\uFEFF]').hasMatch(element.text);

    if (hasRtlChars) {
      if (_cachedPersianFonts.containsKey(size)) {
        return _cachedPersianFonts[size]!;
      }
      // Load NotoSansArabic font from assets
      final fontData = await rootBundle.load('assets/fonts/NotoSansArabic-Regular.ttf');
      final font = PdfTrueTypeFont(fontData.buffer.asUint8List(), size);
      _cachedPersianFonts[size] = font;
      return font;
    } else {
      // Fallback to standard Latin font
      PdfFontStyle style = PdfFontStyle.regular;
      if (isBold) style = PdfFontStyle.bold;
      if (isItalic) style = PdfFontStyle.italic;
      return PdfStandardFont(PdfFontFamily.helvetica, size, style: style);
    }
  } 

  /// Word-wrap text to fit within a given width.
  static List<String> _wrapText(String text, PdfFont font, double fontSize, double maxWidth) {
    final words = text.split(' ');
    final lines = <String>[];
    var currentLine = '';

    for (final word in words) {
      final testLine = currentLine.isEmpty ? word : '$currentLine $word';
      final metrics = font.measureString(testLine);

      if (metrics.width > maxWidth && currentLine.isNotEmpty) {
        lines.add(currentLine);
        currentLine = word;
      } else {
        currentLine = testLine;
      }
    }

    if (currentLine.isNotEmpty) {
      lines.add(currentLine);
    }

    return lines.isEmpty ? [''] : lines;
  }

  /// Export DocumentLayout to DOCX
  static Future<String> exportToDocx({
    required DocumentLayout layout,
    required String fileName,
    String direction = 'ltr',
  }) async {
    final archive = Archive();
    final images = <_ImgRef>[];

    // Collect all images
    int imgIdx = 0;
    for (final page in layout.pages) {
      for (final el in page.elements) {
        if (el is ImageBlock) {
          final ext = el.mimeType.contains('png') ? 'png' : 'jpg';
          final path = 'word/media/img$imgIdx.$ext';
          images.add(_ImgRef(path, el.imageBytes));
          imgIdx++;
        }
      }
    }

    // [Content_Types].xml
    final ct = utf8.encode(_buildContentTypeXml(images));
    archive.add(ArchiveFile('[Content_Types].xml', ct.length, ct));

    // _rels/.rels
    final rels = utf8.encode(_buildRelsXml());
    archive.add(ArchiveFile('_rels/.rels', rels.length, rels));

    // word/document.xml
    final doc = utf8.encode(_buildDocumentXml(layout, images, direction));
    archive.add(ArchiveFile('word/document.xml', doc.length, doc));

    // word/_rels/document.xml.rels
    final dRels = utf8.encode(_buildDocRelsXml(images));
    archive.add(ArchiveFile('word/_rels/document.xml.rels', dRels.length, dRels));

    // Images
    for (final img in images) {
      archive.add(ArchiveFile(img.path, img.bytes.length, img.bytes));
    }

    final dir = await getApplicationDocumentsDirectory();
    final file = File('${dir.path}/$fileName');
    await file.writeAsBytes(Uint8List.fromList(ZipEncoder().encode(archive)));
    return file.path;
  }

  /// Export DocumentLayout to EPUB
  static Future<String> exportToEpub({
    required DocumentLayout layout,
    required String fileName,
    String direction = 'ltr',
  }) async {
    final archive = Archive();
    final images = <_ImgRef>[];
    int imgIdx = 0;
    for (final page in layout.pages) {
      for (final el in page.elements) {
        if (el is ImageBlock) {
          final ext = el.mimeType.contains('png') ? 'png' : 'jpg';
          final path = 'OEBPS/img$imgIdx.$ext';
          images.add(_ImgRef(path, el.imageBytes));
          imgIdx++;
        }
      }
    }

    archive.add(ArchiveFile('mimetype', 20, 'application/epub+zip'.codeUnits));

    final container = utf8.encode(_buildContainerXml());
    archive.add(ArchiveFile('META-INF/container.xml', container.length, container));

    final opf = utf8.encode(_buildOpfXml(fileName, images));
    archive.add(ArchiveFile('OEBPS/content.opf', opf.length, opf));

    final content = utf8.encode(_buildContentXhtml(layout, images, direction));
    archive.add(ArchiveFile('OEBPS/content.xhtml', content.length, content));

    for (final img in images) {
      archive.add(ArchiveFile(img.path, img.bytes.length, img.bytes));
    }

    final dir = await getApplicationDocumentsDirectory();
    final file = File('${dir.path}/$fileName');
    await file.writeAsBytes(Uint8List.fromList(ZipEncoder().encode(archive)));
    return file.path;
  }

  // ── XML Builders ──

  static String _esc(String t) => t
      .replaceAll('&', '&amp;').replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;').replaceAll('"', '&quot;');

  static String _buildContentTypeXml(List<_ImgRef> imgs) {
    final b = StringBuffer('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n'
        '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">\n'
        '  <Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>\n'
        '  <Default Extension="xml" ContentType="application/xml"/>\n');
    for (final img in imgs) {
      final ext = img.path.split('.').last;
      final ct = ext == 'png' ? 'image/png' : 'image/$ext';
      b.writeln('  <Default Extension="$ext" ContentType="$ct"/>');
    }
    b.writeln('  <Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/>');
    b.writeln('</Types>');
    return b.toString();
  }

  static String _buildRelsXml() => '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n'
      '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">\n'
      '  <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/>\n'
      '</Relationships>';

  static String _buildDocRelsXml(List<_ImgRef> imgs) {
    final b = StringBuffer('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n'
        '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">\n');
    for (int i = 0; i < imgs.length; i++) {
      b.writeln('  <Relationship Id="rImg${i+1}" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/image" Target="media/${imgs[i].path.split('/').last}"/>');
    }
    b.writeln('</Relationships>');
    return b.toString();
  }

  static String _buildDocumentXml(DocumentLayout layout, List<_ImgRef> imgs, String dir) {
    final b = StringBuffer('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n'
        '<w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">\n<w:body>\n');
    int imgIdx = 0;
    for (final page in layout.pages) {
      for (final el in page.elements) {
        if (el is TextBlock) {
          final align = dir == 'rtl' ? 'right' : 'left';
          b.writeln('<w:p><w:pPr><w:jc w:val="$align"/></w:pPr>'
              '<w:r><w:rPr><w:sz w:val="${(el.fontSize * 2).toInt()}"/></w:rPr>'
              '<w:t xml:space="preserve">${_esc(el.text)}</w:t></w:r></w:p>');
        } else if (el is ImageBlock) {
          b.writeln('<w:p><w:pPr><w:jc w:val="center"/></w:pPr><w:r><w:drawing>'
              '<wp:inline xmlns:wp="http://schemas.openxmlformats.org/drawingml/2006/wordprocessingDrawing">'
              '<wp:extent cx="5000000" cy="5000000"/>'
              '<a:graphic xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main">'
              '<a:graphicData uri="http://schemas.openxmlformats.org/drawingml/2006/picture">'
              '<pic:pic xmlns:pic="http://schemas.openxmlformats.org/drawingml/2006/picture">'
              '<pic:nvPicPr><pic:cNvPr id="${imgIdx+1}" name="img${imgIdx+1}"/></pic:nvPicPr>'
              '<pic:blipFill><a:blip r:embed="rImg${imgIdx+1}"/></pic:blipFill>'
              '<pic:spPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="5000000" cy="5000000"/></a:xfrm></pic:spPr>'
              '</pic:pic></a:graphicData></a:graphic></wp:inline></w:drawing></w:r></w:p>');
          imgIdx++;
        }
      }
    }
    b.writeln('</w:body>\n</w:document>');
    return b.toString();
  }

  static String _buildContainerXml() => '<?xml version="1.0" encoding="UTF-8"?>\n'
      '<container version="1.0" xmlns="urn:oasis:names:tc:opendocument:xmlns:container">\n'
      '  <rootfiles><rootfile full-path="OEBPS/content.opf" media-type="application/oebps-package+xml"/></rootfiles>\n'
      '</container>';

  static String _buildOpfXml(String title, List<_ImgRef> imgs) {
    final b = StringBuffer('<?xml version="1.0" encoding="UTF-8"?>\n'
        '<package xmlns="http://www.idpf.org/2007/opf" version="2.0">\n'
        '<metadata xmlns:dc="http://purl.org/dc/elements/1.1/">\n'
        '  <dc:title>${_esc(title)}</dc:title>\n  <dc:language>en</dc:language>\n'
        '  <dc:identifier>holkimanyus-\${DateTime.now().millisecondsSinceEpoch}</dc:identifier>\n'
        '</metadata>\n<manifest>\n'
        '  <item id="content" href="content.xhtml" media-type="application/xhtml+xml"/>\n');
    for (int i = 0; i < imgs.length; i++) {
      final ext = imgs[i].path.split('.').last;
      b.writeln('  <item id="img$i" href="${imgs[i].path}" media-type="image/$ext"/>');
    }
    b.writeln('</manifest>\n<spine><itemref idref="content"/></spine>\n</package>');
    return b.toString();
  }

  static String _buildContentXhtml(DocumentLayout layout, List<_ImgRef> imgs, String dir) {
    final rtlAttr = dir == 'rtl' ? ' dir="rtl"' : '';
    final b = StringBuffer('<?xml version="1.0" encoding="UTF-8"?>\n'
        '<html xmlns="http://www.w3.org/1999/xhtml"$rtlAttr>\n'
        '<head><title>Translation</title>\n'
        '<style>body{font-family:serif;margin:2em;line-height:1.6}img{max-width:100%}</style>\n'
        '</head>\n<body>\n');
    int imgIdx = 0;
    for (final page in layout.pages) {
      for (final el in page.elements) {
        if (el is TextBlock) {
          b.writeln('<p>${_esc(el.text)}</p>');
        } else if (el is ImageBlock) {
          b.writeln('<p style="text-align:center"><img src="${imgs[imgIdx].path}" alt=""/></p>');
          imgIdx++;
        }
      }
    }
    b.writeln('</body>\n</html>');
    return b.toString();
  }

  // ── JSON Export ──

  static Future<String> exportToJson({
    required DocumentLayout layout,
    required String fileName,
  }) async {
    final dir = await getApplicationDocumentsDirectory();
    final path = '${dir.path}/$fileName.json';
    final serializer = JsonSerializer();
    final json = serializer.serialize(layout, params: const SerializerParams(
      includePositions: true,
      includeMetadata: true,
      imageMode: 'placeholder',
    ));
    await File(path).writeAsString(json);
    return path;
  }

  // ── HTML Export ──

  static Future<String> exportToHtml({
    required DocumentLayout layout,
    required String fileName,
  }) async {
    final dir = await getApplicationDocumentsDirectory();
    final path = '${dir.path}/$fileName.html';
    final serializer = HtmlSerializer();
    final html = serializer.serialize(layout, params: const SerializerParams(
      includeMetadata: true,
      imageMode: 'placeholder',
    ));
    await File(path).writeAsString(html);
    return path;
  }

  // ── Markdown Export ──

  static Future<String> exportToMarkdown({
    required DocumentLayout layout,
    required String fileName,
  }) async {
    final dir = await getApplicationDocumentsDirectory();
    final path = '${dir.path}/$fileName.md';
    final serializer = MarkdownSerializer();
    final md = serializer.serialize(layout);
    await File(path).writeAsString(md);
    return path;
  }

  // ── Share helpers ──

  static Future<void> shareFile(String path, String name) async {
    await Share.shareXFiles([XFile(path)], text: 'Translated: $name');
  }
}

class _ImgRef {
  final String path;
  final Uint8List bytes;
  _ImgRef(this.path, this.bytes);
}
