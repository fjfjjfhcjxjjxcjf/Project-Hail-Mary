import 'dart:io';
import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter/foundation.dart';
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
        } else if (target.startsWith('/word/media/')) {
          relsMap[id] = target.substring(1);
        }
      }
    } catch (e) {
      debugPrint('[DocxLayoutParser] Optional rels lookup skipped: $e');
    }

    final pages = <PageLayout>[];
    final extractedImages = <ExtractedImage>[];
    int globalTextBlockCount = 0;
    var elements = <DocumentElement>[];
    double currentY = 0;

    // Parse body in exact child element order (never duplicate table cells as body paragraphs!)
    final body = document.findAllElements('w:body').firstOrNull;
    if (body == null) {
      return DocumentLayout(pages: [PageLayout(pageNumber: 1, elements: [])]);
    }

    void emitParagraph(XmlElement paragraph) {
      final runs = <_TextRun>[];
      final paragraphImages = <({String rId, XmlElement run})>[];

      for (final run in paragraph.findAllElements('w:r')) {
        for (final drawing in run.findAllElements('a:blip')) {
          final embed = drawing.getAttribute('r:embed') ??
              drawing.getAttribute('embed');
          if (embed != null && embed.isNotEmpty) {
            paragraphImages.add((rId: embed, run: run));
          }
        }
        for (final vmlImg in run.findAllElements('v:imagedata')) {
          final rId = vmlImg.getAttribute('r:id') ?? vmlImg.getAttribute('id');
          if (rId != null && rId.isNotEmpty) {
            paragraphImages.add((rId: rId, run: run));
          }
        }

        final runBuf = StringBuffer();
        for (final child in run.childElements) {
          final local = child.name.local;
          if (local == 't') {
            runBuf.write(child.innerText);
          } else if (local == 'tab') {
            runBuf.write('\t');
          } else if (local == 'br' || local == 'cr') {
            final brType = child.getAttribute('w:type');
            if (brType != 'page') runBuf.write('\n');
          }
        }
        final text = runBuf.toString();
        if (text.isEmpty) continue;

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

      if (runs.isNotEmpty) {
        final text = runs.map((r) => r.text).join().trim();
        if (text.isNotEmpty) {
          final isBold = runs.any((r) => r.bold);
          final isItalic = runs.any((r) => r.italic);
          final fontSize = runs.first.fontSize;
          final fontFamily = runs.first.fontFamily;
          final pPr = paragraph.findAllElements('w:pPr').firstOrNull;
          final jc =
              pPr?.findAllElements('w:jc').firstOrNull?.getAttribute('w:val') ??
              'left';
          final pStyle = pPr
                  ?.findAllElements('w:pStyle')
                  .firstOrNull
                  ?.getAttribute('w:val')
                  ?.toLowerCase() ??
              '';
          final label = (fontSize >= 16 || pStyle.contains('heading') || pStyle.contains('title'))
              ? DocItemLabel.sectionHeader
              : DocItemLabel.text;

            elements.add(
            DocumentElement.textBlock(
              text: text,
              x: jc == 'center' ? 100 : 0,
              y: currentY,
              width: 480,
              height: 22,
              fontSize: fontSize,
              fontWeight: isBold ? 'bold' : 'normal',
              fontStyle: isItalic ? 'italic' : 'normal',
              fontFamily: fontFamily,
              label: label,
              selfRef: '#/texts/${elements.length}',
              readingOrder: _readingOrder++,
            ),
          );
          globalTextBlockCount++;
          currentY += 24;
        }
      }

      for (final imgRef in paragraphImages) {
        final mediaPath = relsMap[imgRef.rId];
        if (mediaPath != null && mediaFiles.containsKey(mediaPath)) {
          final imgBytes = mediaFiles[mediaPath]!;
          final fileName = mediaPath.split('/').last;

          final probed = ExtractedImage.probeDimensions(imgBytes);
          double imgWidth = probed.width > 0 ? probed.width.toDouble() : 400;
          double imgHeight = probed.height > 0 ? probed.height.toDouble() : 300;
          try {
            final extent = imgRef.run.findAllElements('wp:extent').firstOrNull;
            if (extent != null) {
              final cx = int.tryParse(extent.getAttribute('cx') ?? '') ?? 0;
              final cy = int.tryParse(extent.getAttribute('cy') ?? '') ?? 0;
              if (cx > 0 && probed.width <= 0) imgWidth = cx / 12700.0;
              if (cy > 0 && probed.height <= 0) imgHeight = cy / 12700.0;
            }
          } catch (e) {
            debugPrint('[DocxLayoutParser] Extent parse warning: $e');
          }

          if (ExtractedImage.isJunkImage(
            fileName,
            imgBytes.length,
            width: imgWidth.round(),
            height: imgHeight.round(),
          )) {
            continue;
          }

          final lowerMedia = mediaPath.toLowerCase();
          final mimeType = lowerMedia.endsWith('.png')
              ? 'image/png'
              : (lowerMedia.endsWith('.gif') ? 'image/gif' : 'image/jpeg');

          final isCoverImg = extractedImages.isEmpty &&
              (globalTextBlockCount == 0 || lowerMedia.contains('cover'));
          final imgId = 'IMG_${extractedImages.length}';
          final captionCandidate = (elements.isNotEmpty &&
                  elements.last is TextBlock &&
                  ExtractedImage.extractFigureNumber(
                          (elements.last as TextBlock).text) !=
                      null)
              ? (elements.last as TextBlock).text.trim()
              : '';

          extractedImages.add(
            ExtractedImage(
              bytes: imgBytes,
              isCover: isCoverImg,
              afterBlockIndex: isCoverImg ? -1 : (globalTextBlockCount - 1),
              mimeType: mimeType,
              name: fileName,
              width: imgWidth.round(),
              height: imgHeight.round(),
              id: imgId,
              pageIndex: pages.length,
              caption: captionCandidate,
              tempFilePath: ExtractedImage.writeTempImageAsset(
                imgBytes,
                id: imgId,
                mimeType: mimeType,
                namespace: 'docx',
              ),
            ),
          );

          elements.add(
            DocumentElement.imageBlock(
              imageBytes: imgBytes,
              x: 0,
              y: currentY,
              width: imgWidth,
              height: imgHeight,
              mimeType: mimeType,
              altText: fileName,
              label: DocItemLabel.picture,
              selfRef: isCoverImg
                  ? '#/cover'
                  : '#/images/${elements.whereType<ImageBlock>().length}',
              readingOrder: _readingOrder++,
            ),
          );
          currentY += imgHeight + 10;
        }
      }
    }

    for (final child in body.childElements) {
      final tag = child.name.local;
      if (tag == 'p') {
        emitParagraph(child);
        final hasPageBreak = child
            .findAllElements('w:br')
            .any((br) => br.getAttribute('w:type') == 'page');
        if (hasPageBreak && elements.isNotEmpty) {
          pages.add(
            PageLayout(
              pageNumber: pages.length + 1,
              elements: elements,
              pageWidth: 612,
              pageHeight: currentY + 100,
            ),
          );
          elements = <DocumentElement>[];
          currentY = 0;
        }
      } else if (tag == 'tbl') {
        final rows = <List<String>>[];
        for (final tr in child.findAllElements('w:tr')) {
          final cells = <String>[];
          for (final tc in tr.findAllElements('w:tc')) {
            final cellBuf = StringBuffer();
            for (final p in tc.findAllElements('w:p')) {
              final pBuf = StringBuffer();
              for (final t in p.findAllElements('w:t')) {
                pBuf.write(t.innerText);
              }
              if (pBuf.isNotEmpty) {
                if (cellBuf.isNotEmpty) cellBuf.write(' ');
                cellBuf.write(pBuf.toString());
              }
            }
            cells.add(cellBuf.toString().trim());
          }
          if (cells.isNotEmpty) rows.add(cells);
        }
        if (rows.isNotEmpty) {
          elements.add(
            DocumentElement.tableBlock(
              rows: rows,
              y: currentY,
              label: DocItemLabel.table,
              readingOrder: _readingOrder++,
            ),
          );
          currentY += rows.length * 24.0;
        }
      } else if (tag == 'sectPr' && elements.isNotEmpty) {
        pages.add(
          PageLayout(
            pageNumber: pages.length + 1,
            elements: elements,
            pageWidth: 612,
            pageHeight: currentY + 100,
          ),
        );
        elements = <DocumentElement>[];
        currentY = 0;
      }
    }

    if (elements.isNotEmpty || pages.isEmpty) {
      pages.add(
        PageLayout(
          pageNumber: pages.length + 1,
          elements: elements,
          pageWidth: 612,
          pageHeight: currentY + 100,
        ),
      );
    }

    return DocumentLayout(
      pages: pages,
      title: _extractTitle(filePath),
      sourceFormat: 'docx',
      totalPages: pages.length,
      extractedImages: extractedImages,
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
