import 'dart:io';
import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:xml/xml.dart';

import '../../domain/entities/document_element.dart';
import '../../domain/entities/layout_parser.dart';

/// EPUB parser that extracts content with tags + images.
/// Sets label, readingOrder per element for Docling-compatible architecture.
class EpubLayoutParser implements LayoutParser {
  int _readingOrder = 0;

  /// Checks if [text] is a near-duplicate of [previous] (>= 90% overlap).
  /// Used to prevent duplicate text blocks from being rendered twice.
  static bool _isNearDuplicate(String text, String? previous) {
    if (previous == null || previous.isEmpty) return false;
    final cleanText = text.trim();
    if (cleanText == previous) return true;
    final shorter = cleanText.length < previous.length
        ? cleanText
        : previous;
    final longer = cleanText.length < previous.length
        ? previous
        : cleanText;
    if (longer.isEmpty) return false;
    return shorter.length / longer.length >= 0.9;
  }

  @override
  List<String> get supportedExtensions => ['.epub'];

  @override
  Future<DocumentLayout> parseLayout(String filePath) async {
    _readingOrder = 0;
    final file = File(filePath);
    final bytes = await file.readAsBytes();
    final archive = ZipDecoder().decodeBytes(bytes);

    // Find content.opf
    final opfFile = archive.firstWhere(
      (f) => f.name.endsWith('.opf'),
      orElse: () => throw Exception('Not a valid EPUB'),
    );
    final opfXml = utf8.decode(opfFile.content as List<int>);
    final opfDoc = XmlDocument.parse(opfXml);

    // Find content files (xhtml/html)
    final contentFiles = <String>[];
    final manifest = opfDoc.findAllElements('manifest').firstOrNull;
    if (manifest != null) {
      for (final item in manifest.findAllElements('item')) {
        final href = item.getAttribute('href') ?? '';
        final mediaType = item.getAttribute('media-type') ?? '';
        if (mediaType.contains('html') || mediaType.contains('xhtml')) {
          contentFiles.add(href);
        }
      }
    }

    // Extract images
    final imageFiles = <String, Uint8List>{};
    for (final f in archive) {
      if (f.isFile) {
        final name = f.name.toLowerCase();
        if (name.endsWith('.png') ||
            name.endsWith('.jpg') ||
            name.endsWith('.jpeg') ||
            name.endsWith('.gif')) {
          imageFiles[f.name] = Uint8List.fromList(f.content as List<int>);
        }
      }
    }

    final pages = <PageLayout>[];
    int pageNum = 1;

    for (final contentFile in contentFiles) {
      try {
        final normalizedPath = contentFile.startsWith('/')
            ? contentFile
            : '/$contentFile';
        final fileEntry = archive.firstWhere(
          (f) => f.name.endsWith(normalizedPath),
        );
        final html = utf8.decode(fileEntry.content as List<int>);
        final elements = _parseXhtml(html, imageFiles, contentFile);

        if (elements.isNotEmpty) {
          pages.add(
            PageLayout(
              pageNumber: pageNum++,
              elements: elements,
              pageWidth: 612,
              pageHeight: 800,
            ),
          );
        }
      } catch (_) {}
    }

    return DocumentLayout(
      pages: pages,
      title: _extractTitle(filePath),
      sourceFormat: 'epub',
    );
  }

  List<DocumentElement> _parseXhtml(
    String html,
    Map<String, Uint8List> imageFiles,
    String basePath,
  ) {
    final elements = <DocumentElement>[];
    double currentY = 0;

    try {
      final doc = XmlDocument.parse(html);
      _parseElement(doc.rootElement, elements, imageFiles, basePath, currentY);
    } catch (_) {}

    return elements;
  }

  void _parseElement(
    XmlElement element,
    List<DocumentElement> elements,
    Map<String, Uint8List> imageFiles,
    String basePath,
    double y,
  ) {
    final tagName = element.name.local.toLowerCase();

    // Tables
    if (tagName == 'table') {
      final rows = <List<String>>[];
      for (final tr in element.findAllElements('tr')) {
        final cells = <String>[];
        for (final td in [
          ...tr.findAllElements('td'),
          ...tr.findAllElements('th'),
        ]) {
          cells.add(td.innerText.trim());
        }
        if (cells.isNotEmpty) rows.add(cells);
      }
      if (rows.isNotEmpty) {
        elements.add(
          DocumentElement.tableBlock(
            rows: rows,
            y: y,
            label: DocItemLabel.table,
            selfRef: '#/table${elements.length}',
          ),
        );
      }
      return; // Don't recurse into table children
    }

    // Images
    if (tagName == 'img') {
      final src = element.getAttribute('src') ?? '';
      if (src.isNotEmpty) {
        final imagePath = _resolvePath(basePath, src);
        final imageBytes = imageFiles[imagePath] ?? imageFiles[src];
        if (imageBytes != null) {
          // Attempt to extract dimensions from style or attributes
          double imgWidth = 400.0; // Default
          double imgHeight = 300.0; // Default

          final style = element.getAttribute('style');
          if (style != null) {
            final widthMatch = RegExp(r'width:(\d+(\.\d+)?)(px)?')
                .firstMatch(style);
            final heightMatch = RegExp(r'height:(\d+(\.\d+)?)(px)?')
                .firstMatch(style);
            if (widthMatch != null)
              imgWidth = double.parse(widthMatch.group(1)!);
            if (heightMatch != null)
              imgHeight = double.parse(heightMatch.group(1)!);
          } else {
            final widthAttr = element.getAttribute('width');
            final heightAttr = element.getAttribute('height');
            if (widthAttr != null)
              imgWidth = double.tryParse(widthAttr) ?? imgWidth;
            if (heightAttr != null)
              imgHeight = double.tryParse(heightAttr) ?? imgHeight;
          }

          elements.add(
            DocumentElement.imageBlock(
              imageBytes: imageBytes,
              x: 0, // Approximate position - need better parsing for EPUB layout
              y: y,
              width: imgWidth,
              height: imgHeight,
              mimeType: _getMimeType(src.toLowerCase()), // Infer mime type
              altText: 'Image: ${imagePath.split('/').last}',
              label: DocItemLabel.picture,
              selfRef: '#/images/${elements.whereType<ImageBlock>().length}',
              readingOrder: _readingOrder++,
            ),
          );
          y += imgHeight + 10; // Move down for next element
        }
      }
      return;
    }

    // Text paragraphs
    if (tagName == 'p' ||
        tagName == 'h1' ||
        tagName == 'h2' ||
        tagName == 'h3' ||
        tagName == 'h4' ||
        tagName == 'div') {
      final text = element.innerText.trim();
      if (text.isNotEmpty) {
        // Deduplicate consecutive text blocks: skip if this text is a near-duplicate
        // of the last text block added (identical or 90%+ overlap).
        final textElements = elements.whereType<TextBlock>().toList();
        final lastText = textElements.isNotEmpty ? textElements.last : null;
        final isDuplicate = lastText != null && _isNearDuplicate(text, lastText.text);
        if (!isDuplicate) {
          final isHeading = tagName.startsWith('h');
          final fontSize = isHeading
            ? (24.0 - (int.tryParse(tagName.substring(1)) ?? 1) * 2)
            : 12.0;
          final label = isHeading
              ? (tagName == 'h1'
                    ? DocItemLabel.title
                    : DocItemLabel.sectionHeader)
              : DocItemLabel.text;

          elements.add(
            DocumentElement.textBlock(
              text: text,
              x: 0,
              y: y,
              width: 400,
              height: isHeading ? 30 : 20,
              fontSize: fontSize,
              fontWeight: isHeading ? 'bold' : 'normal',
              label: label,
              selfRef: '#/texts/${elements.length}',
              readingOrder: _readingOrder++,
            ),
          );
        }
      }
    }

    // Recurse into children
    for (final child in element.childElements) {
      _parseElement(child, elements, imageFiles, basePath, y);
    }
  }

  String _resolvePath(String basePath, String relativePath) {
    if (relativePath.startsWith('/')) return relativePath.substring(1);
    final baseDir = basePath.substring(0, basePath.lastIndexOf('/'));
    return '$baseDir/$relativePath';
  }

  String _extractTitle(String filePath) {
    final name = filePath.split('/').last;
    return name.replaceAll(RegExp(r'\.[^.]+$'), '');
  }

  String _getMimeType(String fileName) {
    if (fileName.endsWith('.png')) return 'image/png';
    if (fileName.endsWith('.jpg')) return 'image/jpeg';
    if (fileName.endsWith('.jpeg')) return 'image/jpeg';
    if (fileName.endsWith('.gif')) return 'image/gif';
    return 'application/octet-stream';
  }
}
