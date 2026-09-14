import 'dart:io';
import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:xml/xml.dart';

import '../../domain/entities/document_element.dart';
import '../../domain/entities/layout_parser.dart';

/// DOCX parser that extracts text with formatting + inline images.
class DocxLayoutParser implements LayoutParser {
  @override
  List<String> get supportedExtensions => ['.docx'];

  int _readingOrder = 0;

  @override
  Future<DocumentLayout> parseLayout(String filePath) async {
    _readingOrder = 0;
    final file = File(filePath);
    final bytes = await file.readAsBytes();
    final archive = ZipDecoder().decodeBytes(bytes);

    // Find document.xml
    final docXmlFile = archive.firstWhere(
      (f) => f.name == 'word/document.xml',
      orElse: () => throw Exception('Not a valid DOCX file'),
    );

    final docXml = utf8.decode(docXmlFile.content as List<int>);
    final document = XmlDocument.parse(docXml);

    // Find media files
    final mediaFiles = <String, Uint8List>{};
    for (final file in archive) {
      if (file.name.startsWith('word/media/')) {
        mediaFiles[file.name] = Uint8List.fromList(file.content as List<int>);
      }
    }

    // Find relationship mappings (rId -> media path)
    final relsMap = <String, String>{};
    try {
      final relsFile = archive.firstWhere(
        (f) => f.name == 'word/_rels/document.xml.rels',
      );
      final relsXml = utf8.decode(relsFile.content as List<int>);
      final relsDoc = XmlDocument.parse(relsXml);
      for (final rel in relsDoc.findAllElements('Relationship')) {
        final id = rel.getAttribute('Id') ?? '';
        final target = rel.getAttribute('Target') ?? '';
        if (target.startsWith('media/')) {
          relsMap[id] = 'word/$target';
        }
      }
    } catch (_) {}

    final pages = <PageLayout>[];
    final elements = <DocumentElement>[];
    double currentY = 0;

    // Parse body
    final body = document.findAllElements('w:body').firstOrNull;
    if (body == null) {
      return DocumentLayout(pages: [PageLayout(pageNumber: 1, elements: [])]);
    }

    // Extract tables (cell-by-cell)
    for (final table in body.findAllElements('w:tbl')) {
      final rows = <List<String>>[];
      int rowIdx = 0;
      for (final tr in table.findAllElements('w:tr')) {
        final cells = <String>[];
        for (final tc in tr.findAllElements('w:tc')) {
          final cellText = StringBuffer();
          for (final p in tc.findAllElements('w:p')) {
            for (final t in p.findAllElements('w:t')) {
              cellText.write(t.innerText);
            }
          }
          cells.add(cellText.toString().trim());
        }
        if (cells.isNotEmpty) rows.add(cells);
        rowIdx++;
      }
      if (rows.isNotEmpty) {
        elements.add(
          DocumentElement.tableBlock(
            rows: rows,
            y: currentY,
            label: DocItemLabel.table,
          ),
        );
        currentY += rows.length * 24.0;
      }
    }

    // Parse paragraphs
    for (final paragraph in body.findAllElements('w:p')) {
      final runs = <_TextRun>[];
      String? imageRelId;
      XmlElement? drawingElement; // Save the run for DrawingML extraction

      for (final run in paragraph.findAllElements('w:r')) {
        // Check for image
        final drawing = run.findAllElements('a:blip').firstOrNull;
        if (drawing != null) {
          imageRelId = drawing.getAttribute('r:embed');
          drawingElement = run; // Save reference to the run element
          continue;
        }

        // Text run
        final textEl = run.findAllElements('w:t').firstOrNull;
        if (textEl != null) {
          final text = textEl.innerText;
          if (text.isEmpty) continue;

          // Get formatting
          final rPr = run.findAllElements('w:rPr').firstOrNull;
          final bold = rPr?.findAllElements('w:b').firstOrNull != null;
          final italic = rPr?.findAllElements('w:i').firstOrNull != null;
          final fontSize = _parseFontSize(rPr);
          final fontFamily = _parseFontFamily(rPr);

          runs.add(
            _TextRun(
              text: text,
              bold: bold,
              italic: italic,
              fontSize: fontSize,
              fontFamily: fontFamily,
            ),
          );
        }
      }

      if (imageRelId != null) {
        // Image paragraph - extract dimensions from DrawingML
        final mediaPath = relsMap[imageRelId];
        if (mediaPath != null && mediaFiles.containsKey(mediaPath)) {
          double imgWidth = 400;
          double imgHeight = 300;

          // Try to extract cx/cy from wp:extent in DrawingML
          try {
            final extent = drawingElement
                ?.findAllElements('wp:extent')
                .firstOrNull;
            if (extent != null) {
              // EMU (English Metric Units) to points: 1 pt = 12700 EMU
              final cx = int.tryParse(extent.getAttribute('cx') ?? '') ?? 0;
              final cy = int.tryParse(extent.getAttribute('cy') ?? '') ?? 0;
              if (cx > 0) imgWidth = cx / 12700.0;
              if (cy > 0) imgHeight = cy / 12700.0;
            }
          } catch (_) {}

          final mimeType = mediaPath.toLowerCase().endsWith('.png')
              ? 'image/png'
              : 'image/jpeg';

          elements.add(
            DocumentElement.imageBlock(
              imageBytes: mediaFiles[mediaPath]!,
              x: 0,
              y: currentY,
              width: imgWidth,
              height: imgHeight,
              mimeType: mimeType,
              altText: mediaPath.split('/').last,
              label: DocItemLabel.picture,
              selfRef: '#/images/${elements.whereType<ImageBlock>().length}',
              readingOrder: _readingOrder++,
            ),
          );
          currentY += imgHeight + 10;
        }
      } else if (runs.isNotEmpty) {
        // Text paragraph
        final text = runs.map((r) => r.text).join();
        final isBold = runs.any((r) => r.bold);
        final isItalic = runs.any((r) => r.italic);
        final fontSize = runs.first.fontSize;
        final fontFamily = runs.first.fontFamily;

        // Check paragraph alignment
        final pPr = paragraph.findAllElements('w:pPr').firstOrNull;
        final jc =
            pPr?.findAllElements('w:jc').firstOrNull?.getAttribute('w:val') ??
            'left';

        final label = fontSize >= 16
            ? DocItemLabel.sectionHeader
            : DocItemLabel.text;

        elements.add(
          DocumentElement.textBlock(
            text: text,
            x: jc == 'center' ? 100 : 0,
            y: currentY,
            width: 400,
            height: 20,
            fontSize: fontSize,
            fontWeight: isBold ? 'bold' : 'normal',
            fontStyle: isItalic ? 'italic' : 'normal',
            fontFamily: fontFamily,
            label: label,
            selfRef: '#/texts/${elements.length}',
            readingOrder: _readingOrder++,
          ),
        );
        currentY += 24;
      }
    }

    pages.add(
      PageLayout(
        pageNumber: 1,
        elements: elements,
        pageWidth: 612,
        pageHeight: currentY + 100,
      ),
    );

    return DocumentLayout(
      pages: pages,
      title: _extractTitle(filePath),
      sourceFormat: 'docx',
    );
  }

  double _parseFontSize(XmlElement? rPr) {
    if (rPr == null) return 12;
    final sz = rPr.findAllElements('w:sz').firstOrNull;
    if (sz != null) {
      final val = int.tryParse(sz.getAttribute('w:val') ?? '24') ?? 24;
      return val / 2.0; // half-points to points
    }
    return 12;
  }

  String _parseFontFamily(XmlElement? rPr) {
    if (rPr == null) return 'serif';
    final rFonts = rPr.findAllElements('w:rFonts').firstOrNull;
    return rFonts?.getAttribute('w:ascii') ?? 'serif';
  }

  String _extractTitle(String filePath) {
    final name = filePath.split('/').last;
    return name.replaceAll(RegExp(r'\.[^.]+$'), '');
  }
}

class _TextRun {
  final String text;
  final bool bold;
  final bool italic;
  final double fontSize;
  final String fontFamily;

  _TextRun({
    required this.text,
    required this.bold,
    required this.italic,
    required this.fontSize,
    required this.fontFamily,
  });
}
