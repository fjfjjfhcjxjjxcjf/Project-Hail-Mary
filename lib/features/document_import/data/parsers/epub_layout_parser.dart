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
        if (name.endsWith('.png') || name.endsWith('.jpg') || name.endsWith('.jpeg') || name.endsWith('.gif')) {
          imageFiles[f.name] = Uint8List.fromList(f.content as List<int>);
        }
      }
    }

    final pages = <PageLayout>[];
    int pageNum = 1;

    for (final contentFile in contentFiles) {
      try {
        final normalizedPath = contentFile.startsWith('/') ? contentFile : '/$contentFile';
        final fileEntry = archive.firstWhere((f) => f.name.endsWith(normalizedPath));
        final html = utf8.decode(fileEntry.content as List<int>);
        final elements = _parseXhtml(html, imageFiles, contentFile);

        if (elements.isNotEmpty) {
          pages.add(PageLayout(
            pageNumber: pageNum++,
            elements: elements,
            pageWidth: 612,
            pageHeight: 800,
          ));
        }
      } catch (_) {}
    }

    return DocumentLayout(
      pages: pages,
      title: _extractTitle(filePath),
      sourceFormat: 'epub',
    );
  }

  List<DocumentElement> _parseXhtml(String html, Map<String, Uint8List> imageFiles, String basePath) {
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

    // Images
    if (tagName == 'img') {
      final src = element.getAttribute('src') ?? '';
      if (src.isNotEmpty) {
        final imagePath = _resolvePath(basePath, src);
        final imageBytes = imageFiles[imagePath] ?? imageFiles[src];
        if (imageBytes != null) {
          elements.add(DocumentElement.imageBlock(
            imageBytes: imageBytes,
            x: 0,
            y: y,
            width: 400,
            height: 300,
            label: DocItemLabel.picture,
            selfRef: '#/images/${elements.length}',
            readingOrder: _readingOrder++,
          ));
        }
      }
      return;
    }

    // Text paragraphs
    if (tagName == 'p' || tagName == 'h1' || tagName == 'h2' || tagName == 'h3' || tagName == 'h4' || tagName == 'div') {
      final text = element.innerText.trim();
      if (text.isNotEmpty) {
        final isHeading = tagName.startsWith('h');
        final fontSize = isHeading ? (24.0 - (int.tryParse(tagName.substring(1)) ?? 1) * 2) : 12.0;
        final label = isHeading
            ? (tagName == 'h1' ? DocItemLabel.title : DocItemLabel.sectionHeader)
            : DocItemLabel.text;

        elements.add(DocumentElement.textBlock(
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
        ));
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
}
