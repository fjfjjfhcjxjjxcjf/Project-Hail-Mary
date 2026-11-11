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
  double _currentY = 0;

  static final _punctuationOnlyRegex = RegExp(r'^[\s\|\-—_«»\.\*#~،؛:!?؟]+$');

  // Digital release / junk watermarks (Titivillus, ePub version, dates, Calibre)
  static final RegExp _digitalJunkRegex = RegExp(
    r'(ePub\s*(base)?\s*r\d+(\.\d+)?|Titivillus|تیتیویلوس|z-library|1lib\.sk|calibre|'
    r'Editor\s*digital|Digital\s*editor|ویرایشگر\s*دیجیتال|'
    r'Diseño\s*de\s*cubierta|Cover\s*design|طراحی\s*جلد|'
    r'Traducci[oó]n\s*de|ترجمه\s*از\s*کیل\s*آراندا|ترجمه\s*گابریل\s*گویو|گابریل\s*گویو|Ezequiel\s*Aranda|کیل\s*آراندا|از\s*کیل\s*آراندا|'
    r'^\s*\d{1,2}[\./-]\d{1,2}[\./-]\d{2,4}\s*$|'
    r'^\s*[\d\./-]+\s*(تیتیویلوس|Titivillus)\s*$|'
    r'^\s*(تیتیویلوس|Titivillus)\s*[\d\./-]+\s*$|'
    r'پایه\s*r\d+(\.\d+)?)',
    caseSensitive: false,
  );

  static const _blockTags = {
    'p',
    'h1',
    'h2',
    'h3',
    'h4',
    'h5',
    'h6',
    'div',
    'section',
    'blockquote',
    'li',
    'table',
    'tr',
    'td',
    'th',
    'header',
    'footer',
    'article',
    'aside',
    'main',
  };

  static String _cleanAndDecodeText(String raw) {
    return raw
        .replaceAll('&nbsp;', ' ')
        .replaceAll('&mdash;', '—')
        .replaceAll('&ndash;', '–')
        .replaceAll('&laquo;', '«')
        .replaceAll('&raquo;', '»')
        .replaceAll('&ldquo;', '“')
        .replaceAll('&rdquo;', '”')
        .replaceAll('&hellip;', '…')
        .replaceAll('&iexcl;', '¡')
        .replaceAll('&iquest;', '¿')
        .replaceAll(RegExp(r'<[^>]+>'), '')
        .trim();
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

    // Extract directory of the OPF file
    final opfDir = opfFile.name.contains('/')
        ? opfFile.name.substring(0, opfFile.name.lastIndexOf('/') + 1)
        : '';

    // Extract title & author from metadata if present
    String detectedTitle = _extractTitle(filePath);
    String detectedAuthor = '';
    final metadata = opfDoc.findAllElements('metadata').firstOrNull;
    if (metadata != null) {
      for (final child in metadata.childElements) {
        final local = child.name.local.toLowerCase();
        if (local == 'title' && child.innerText.trim().isNotEmpty) {
          detectedTitle = child.innerText.trim();
        } else if (local == 'creator' && child.innerText.trim().isNotEmpty) {
          detectedAuthor = child.innerText.trim();
        }
      }
    }

    // 1. Map manifest id -> href and media-type
    final idToHref = <String, String>{};
    final manifestHrefs = <String>[];
    final manifest = opfDoc.findAllElements('manifest').firstOrNull;
    if (manifest != null) {
      for (final item in manifest.findAllElements('item')) {
        final id = item.getAttribute('id') ?? '';
        final href = item.getAttribute('href') ?? '';
        final mediaType = item.getAttribute('media-type') ?? '';
        if (id.isNotEmpty && href.isNotEmpty) {
          idToHref[id] = href;
        }
        if (mediaType.contains('html') || mediaType.contains('xhtml')) {
          manifestHrefs.add(href);
        }
      }
    }

    // 2. Read spine in reading order, tracking visited files
    final spineFiles = <String>[];
    final visitedHtmlFiles = <String>{};
    final spine = opfDoc.findAllElements('spine').firstOrNull;
    if (spine != null) {
      for (final ref in spine.findAllElements('itemref')) {
        final idref = ref.getAttribute('idref') ?? '';
        final href = idToHref[idref];
        if (href != null) {
          final cleanHref = Uri.decodeComponent(href.split('#').first);
          final key = cleanHref.toLowerCase();
          if (cleanHref.isNotEmpty && !visitedHtmlFiles.contains(key)) {
            visitedHtmlFiles.add(key);
            spineFiles.add(cleanHref);
          }
        }
      }
    }

    // Fallback to manifest if spine is missing or empty
    if (spineFiles.isEmpty) {
      for (final href in manifestHrefs) {
        final cleanHref = Uri.decodeComponent(href.split('#').first);
        final key = cleanHref.toLowerCase();
        if (cleanHref.isNotEmpty && !visitedHtmlFiles.contains(key)) {
          visitedHtmlFiles.add(key);
          spineFiles.add(cleanHref);
        }
      }
    }

    // Extract images with multi-key indexing (full path, lowercase, basename)
    final imageFiles = <String, Uint8List>{};
    for (final f in archive) {
      if (f.isFile) {
        final name = f.name;
        final lower = name.toLowerCase();
        if (lower.endsWith('.png') ||
            lower.endsWith('.jpg') ||
            lower.endsWith('.jpeg') ||
            lower.endsWith('.gif') ||
            lower.endsWith('.webp') ||
            lower.endsWith('.svg')) {
          final bytes = Uint8List.fromList(f.content as List<int>);
          imageFiles[name] = bytes;
          imageFiles[lower] = bytes;
          imageFiles[name.split('/').last] = bytes;
          imageFiles[name.split('/').last.toLowerCase()] = bytes;
        }
      }
    }

    final pages = <PageLayout>[];
    int pageNum = 1;

    for (final contentFile in spineFiles) {
      try {
        final fullArchivePath = opfDir.isNotEmpty ? '$opfDir$contentFile' : contentFile;
        final normalizedPath = contentFile.startsWith('/')
            ? contentFile
            : '/$contentFile';

        // Find file in archive
        final fileEntry = archive.firstWhere(
          (f) =>
              f.name == fullArchivePath ||
              f.name.endsWith(normalizedPath) ||
              f.name.toLowerCase().endsWith(contentFile.toLowerCase()),
          orElse: () => throw Exception('Entry not found: $contentFile'),
        );

        final html = utf8.decode(fileEntry.content as List<int>, allowMalformed: true);

        final elements = _parseXhtml(
          html,
          imageFiles,
          fullArchivePath,
        );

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
      title: detectedTitle,
      author: detectedAuthor,
      sourceFormat: 'epub',
    );
  }

  List<DocumentElement> _parseXhtml(
    String html,
    Map<String, Uint8List> imageFiles,
    String basePath,
  ) {
    final elements = <DocumentElement>[];
    _currentY = 0.0;

    try {
      final doc = XmlDocument.parse(html);
      _parseElement(
        doc.rootElement,
        elements,
        imageFiles,
        basePath,
      );
    } catch (_) {}

    return elements;
  }

  void _parseElement(
    XmlElement element,
    List<DocumentElement> elements,
    Map<String, Uint8List> imageFiles,
    String basePath,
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
          cells.add(_cleanAndDecodeText(td.innerText));
        }
        if (cells.isNotEmpty) rows.add(cells);
      }
      if (rows.isNotEmpty) {
        elements.add(
          DocumentElement.tableBlock(
            rows: rows,
            y: _currentY,
            label: DocItemLabel.table,
            selfRef: '#/table${elements.length}',
            readingOrder: _readingOrder++,
          ),
        );
        _currentY += 40.0;
      }
      return; // Leaf: don't recurse into table children
    }

    // Images (supports <img> and SVG <image>)
    if (tagName == 'img' || tagName == 'image') {
      final src = element.getAttribute('src') ??
          element.getAttribute('xlink:href') ??
          element.getAttribute('href') ??
          '';
      if (src.isNotEmpty) {
        final cleanSrc = Uri.decodeComponent(src.split('#').first);
        final resolvedPath = _resolvePath(basePath, cleanSrc);
        final fname = cleanSrc.split('/').last.toLowerCase();
        final imageBytes = imageFiles[resolvedPath] ??
            imageFiles[resolvedPath.toLowerCase()] ??
            imageFiles[cleanSrc] ??
            imageFiles[cleanSrc.toLowerCase()] ??
            imageFiles[fname];
        if (imageBytes != null) {
          double imgWidth = 400.0;
          double imgHeight = 300.0;

          final style = element.getAttribute('style');
          if (style != null) {
            final widthMatch = RegExp(r'width:(\d+(\.\d+)?)(px)?')
                .firstMatch(style);
            final heightMatch = RegExp(r'height:(\d+(\.\d+)?)(px)?')
                .firstMatch(style);
            if (widthMatch != null) {
              imgWidth = double.tryParse(widthMatch.group(1)!) ?? imgWidth;
            }
            if (heightMatch != null) {
              imgHeight = double.tryParse(heightMatch.group(1)!) ?? imgHeight;
            }
          } else {
            final widthAttr = element.getAttribute('width');
            final heightAttr = element.getAttribute('height');
            if (widthAttr != null) {
              imgWidth = double.tryParse(widthAttr) ?? imgWidth;
            }
            if (heightAttr != null) {
              imgHeight = double.tryParse(heightAttr) ?? imgHeight;
            }
          }

          elements.add(
            DocumentElement.imageBlock(
              imageBytes: imageBytes,
              x: 0,
              y: _currentY,
              width: imgWidth,
              height: imgHeight,
              mimeType: _getMimeType(cleanSrc.toLowerCase()),
              altText: 'Image: ${cleanSrc.split('/').last}',
              label: DocItemLabel.picture,
              selfRef: '#/images/${elements.whereType<ImageBlock>().length}',
              readingOrder: _readingOrder++,
            ),
          );
          _currentY += imgHeight + 14.0;
        }
      }
      return; // Leaf: don't recurse
    }

    final isHeading = tagName.startsWith('h') && tagName.length == 2;
    final isP = tagName == 'p' || tagName == 'li' || tagName == 'blockquote';

    // Headings and Standard Paragraphs
    if (isHeading || isP) {
      final text = _cleanAndDecodeText(element.innerText);
      if (text.isNotEmpty &&
          !_punctuationOnlyRegex.hasMatch(text) &&
          !_digitalJunkRegex.hasMatch(text)) {
        // Skip only 100% identical consecutive text blocks
        final textElements = elements.whereType<TextBlock>().toList();
        final lastText = textElements.isNotEmpty ? textElements.last.text.trim() : null;
        if (lastText != text) {
          final fontSize = isHeading
              ? (24.0 - (int.tryParse(tagName.substring(1)) ?? 1) * 2)
              : 12.0;
          final label = isHeading
              ? (tagName == 'h1' ? DocItemLabel.title : DocItemLabel.sectionHeader)
              : DocItemLabel.text;

          elements.add(
            DocumentElement.textBlock(
              text: text,
              x: 0,
              y: _currentY,
              width: 400,
              height: isHeading ? 30 : 20,
              fontSize: fontSize,
              fontWeight: isHeading ? 'bold' : 'normal',
              label: label,
              selfRef: '#/texts/${elements.length}',
              readingOrder: _readingOrder++,
            ),
          );
          _currentY += (isHeading ? 36.0 : 24.0);
        }
      }
      return; // Leaf: do not recurse into inline tags
    }

    // Divs: Distinguish containers vs leaf story paragraphs vs mixed containers (Author bio)
    if (tagName == 'div') {
      final childTags = element.childElements.map((c) => c.name.local.toLowerCase()).toList();
      final hasP = childTags.any((ct) => ct == 'p' || ct == 'li' || ct == 'blockquote');
      final hasDiv = childTags.any((ct) => ct == 'div');
      final hasH = childTags.any((ct) => ct.startsWith('h') && ct.length == 2);

      final rawText = _cleanAndDecodeText(element.innerText);

      // Case A: Leaf div (e.g. story paragraphs formatted as <div>)
      if (!hasP && !hasDiv && !hasH) {
        if (rawText.isNotEmpty &&
            !_punctuationOnlyRegex.hasMatch(rawText) &&
            !_digitalJunkRegex.hasMatch(rawText)) {
          final textElements = elements.whereType<TextBlock>().toList();
          final lastText = textElements.isNotEmpty ? textElements.last.text.trim() : null;
          if (lastText != rawText) {
            elements.add(
              DocumentElement.textBlock(
                text: rawText,
                x: 0,
                y: _currentY,
                width: 400,
                height: 20,
                fontSize: 12.0,
                fontWeight: 'normal',
                label: DocItemLabel.text,
                selfRef: '#/texts/${elements.length}',
                readingOrder: _readingOrder++,
              ),
            );
            _currentY += 24.0;
          }
        }
        return; // Leaf
      }

      // Case B: Div with only p children but significant anonymous/unwrapped text (e.g. Author bio)
      if (hasP && !hasDiv && !hasH) {
        int childPTextLen = 0;
        for (final c in element.childElements) {
          if (c.name.local.toLowerCase() == 'p') {
            childPTextLen += _cleanAndDecodeText(c.innerText).length;
          }
        }
        if (rawText.length > childPTextLen + 30) {
          if (!_punctuationOnlyRegex.hasMatch(rawText) &&
              !_digitalJunkRegex.hasMatch(rawText)) {
            final textElements = elements.whereType<TextBlock>().toList();
            final lastText = textElements.isNotEmpty ? textElements.last.text.trim() : null;
            if (lastText != rawText) {
              elements.add(
                DocumentElement.textBlock(
                  text: rawText,
                  x: 0,
                  y: _currentY,
                  width: 400,
                  height: 20,
                  fontSize: 12.0,
                  fontWeight: 'normal',
                  label: DocItemLabel.text,
                  selfRef: '#/texts/${elements.length}',
                  readingOrder: _readingOrder++,
                ),
              );
              _currentY += 24.0;
            }
          }
          return; // Extracted parent div as unified block; do not recurse into child p to prevent duplicate bio
        }
      }

      // Case C: Container div: recurse into children
      for (final child in element.childElements) {
        _parseElement(child, elements, imageFiles, basePath);
      }
      return;
    }

    // Default: recurse into children for other tags (body, section, article, etc.)
    for (final child in element.childElements) {
      _parseElement(
        child,
        elements,
        imageFiles,
        basePath,
      );
    }
  }

  String _resolvePath(String basePath, String relativePath) {
    final cleanRel = Uri.decodeComponent(relativePath.split('#').first);
    if (cleanRel.startsWith('/')) return cleanRel.substring(1);
    final baseDir = basePath.contains('/')
        ? basePath.substring(0, basePath.lastIndexOf('/'))
        : '';
    final full = baseDir.isNotEmpty ? '$baseDir/$cleanRel' : cleanRel;
    final parts = full.split('/');
    final resolved = <String>[];
    for (final p in parts) {
      if (p == '.' || p.isEmpty) continue;
      if (p == '..') {
        if (resolved.isNotEmpty) resolved.removeLast();
      } else {
        resolved.add(p);
      }
    }
    return resolved.join('/');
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
