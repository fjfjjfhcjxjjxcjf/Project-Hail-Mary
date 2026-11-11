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

  static final _punctuationOnlyRegex = RegExp(r'^[\s\|\-—_«»\.\*#~،؛:!?؟]+$');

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

  static const _containerTags = {
    'div',
    'section',
    'article',
    'blockquote',
    'body',
    'header',
    'footer',
    'aside',
    'main',
    'ul',
    'ol',
  };

  /// Calculates text similarity between two strings using character bigrams (Dice coefficient).
  /// Returns a value between 0.0 (completely distinct) and 1.0 (identical).
  static double _textSimilarity(String a, String b) {
    if (a == b) return 1.0;
    final na = a
        .toLowerCase()
        .replaceAll(RegExp(r'[^\p{L}\p{N}]+', unicode: true), '')
        .trim();
    final nb = b
        .toLowerCase()
        .replaceAll(RegExp(r'[^\p{L}\p{N}]+', unicode: true), '')
        .trim();
    if (na == nb) return 1.0;
    if (na.isEmpty || nb.isEmpty) return 0.0;
    final minLen = na.length < nb.length ? na.length : nb.length;
    final maxLen = na.length > nb.length ? na.length : nb.length;
    if (maxLen > 0 && (na.contains(nb) || nb.contains(na))) {
      return minLen / maxLen;
    }

    final bigramsA = <String, int>{};
    for (int i = 0; i < na.length - 1; i++) {
      final bg = na.substring(i, i + 2);
      bigramsA[bg] = (bigramsA[bg] ?? 0) + 1;
    }
    int matches = 0;
    for (int i = 0; i < nb.length - 1; i++) {
      final bg = nb.substring(i, i + 2);
      final count = bigramsA[bg] ?? 0;
      if (count > 0) {
        matches++;
        bigramsA[bg] = count - 1;
      }
    }
    final totalBigrams = (na.length - 1) + (nb.length - 1);
    if (totalBigrams <= 0) return 0.0;
    return (2.0 * matches) / totalBigrams;
  }

  /// Checks if [text] is a near-duplicate of [previous] (>= 90% overlap).
  static bool _isNearDuplicate(String text, String? previous) {
    if (previous == null || previous.isEmpty) return false;
    return _textSimilarity(text, previous) >= 0.90;
  }

  /// Cleans chapter titles to detect duplicate/alternate translations of the same story.
  static String _cleanChapterTitle(String title) {
    return title
        .replaceAll(RegExp(r'traducci[oó]n\s+de\s+.*', caseSensitive: false), '')
        .replaceAll(RegExp(r'translation\s+by\s+.*', caseSensitive: false), '')
        .replaceAll(RegExp(r'[^\w\s\u0600-\u06FF]'), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim()
        .toLowerCase();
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
    final seenChapterTitles = <String>{};
    final seenSubstantialBlocks = <String>[];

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

        // Pre-check for duplicate chapter title or alternate translation
        try {
          final doc = XmlDocument.parse(html);
          final h1 = doc.findAllElements('h1').firstOrNull?.getAttribute('title') ??
              doc.findAllElements('h1').firstOrNull?.innerText ??
              doc.findAllElements('title').firstOrNull?.innerText;
          if (h1 != null && h1.trim().isNotEmpty) {
            final cleanTitle = _cleanChapterTitle(h1);
            if (cleanTitle.isNotEmpty && html.length > 500) {
              if (seenChapterTitles.contains(cleanTitle)) {
                // Skip duplicate story / alternate translation chapter
                continue;
              }
              seenChapterTitles.add(cleanTitle);
            }
          }
        } catch (_) {}

        final elements = _parseXhtml(
          html,
          imageFiles,
          fullArchivePath,
          seenSubstantialBlocks,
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
    List<String> seenSubstantialBlocks,
  ) {
    final elements = <DocumentElement>[];
    double currentY = 0;

    try {
      final doc = XmlDocument.parse(html);
      _parseElement(
        doc.rootElement,
        elements,
        imageFiles,
        basePath,
        currentY,
        seenSubstantialBlocks,
      );
    } catch (_) {}

    return elements;
  }

  void _parseElement(
    XmlElement element,
    List<DocumentElement> elements,
    Map<String, Uint8List> imageFiles,
    String basePath,
    double y,
    List<String> seenSubstantialBlocks,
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
      return; // Leaf: don't recurse into table children
    }

    // Images
    if (tagName == 'img' || tagName == 'image') {
      final src = element.getAttribute('src') ??
          element.getAttribute('xlink:href') ??
          '';
      if (src.isNotEmpty) {
        final imagePath = _resolvePath(basePath, src);
        final imageBytes = imageFiles[imagePath] ??
            imageFiles[src] ??
            imageFiles[src.split('/').last];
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
              y: y,
              width: imgWidth,
              height: imgHeight,
              mimeType: _getMimeType(src.toLowerCase()),
              altText: 'Image: ${imagePath.split('/').last}',
              label: DocItemLabel.picture,
              selfRef: '#/images/${elements.whereType<ImageBlock>().length}',
              readingOrder: _readingOrder++,
            ),
          );
        }
      }
      return; // Leaf: don't recurse
    }

    // Check if element is a container element that has block children
    final isContainer = _containerTags.contains(tagName);
    final hasBlockChildren = element.childElements.any(
      (c) => _blockTags.contains(c.name.local.toLowerCase()),
    );

    if (isContainer && hasBlockChildren) {
      // Container element with child blocks (e.g. <div> with <p> or other <div>s)
      // DO NOT extract text from this container! Recurse into children only.
      for (final child in element.childElements) {
        _parseElement(
          child,
          elements,
          imageFiles,
          basePath,
          y,
          seenSubstantialBlocks,
        );
      }
      return;
    }

    // Leaf block elements (p, h1-h6, li, or a leaf div with no block children)
    final isHeading = tagName.startsWith('h') && tagName.length == 2;
    final isLeafBlock = tagName == 'p' ||
        isHeading ||
        tagName == 'li' ||
        tagName == 'blockquote' ||
        (tagName == 'div' && !hasBlockChildren);

    if (isLeafBlock) {
      final text = element.innerText.trim();
      if (text.isNotEmpty && !_punctuationOnlyRegex.hasMatch(text)) {
        // Deduplicate consecutive text blocks (similarity > 0.90)
        final textElements = elements.whereType<TextBlock>().toList();
        final lastText = textElements.isNotEmpty ? textElements.last.text : null;
        final isConsecutiveDup = lastText != null && _isNearDuplicate(text, lastText);

        // Deduplicate substantial repeated blocks across document (similarity > 0.95)
        bool isRepeatedSubstantial = false;
        if (!isConsecutiveDup && text.length > 40) {
          for (final prev in seenSubstantialBlocks) {
            if (_textSimilarity(text, prev) >= 0.95) {
              isRepeatedSubstantial = true;
              break;
            }
          }
        }

        if (!isConsecutiveDup && !isRepeatedSubstantial) {
          if (text.length > 40) {
            seenSubstantialBlocks.add(text);
          }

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
      return; // Leaf: do not recurse into inline child elements
    }

    // Default: recurse into children for other tags (body, etc.)
    for (final child in element.childElements) {
      _parseElement(
        child,
        elements,
        imageFiles,
        basePath,
        y,
        seenSubstantialBlocks,
      );
    }
  }

  String _resolvePath(String basePath, String relativePath) {
    if (relativePath.startsWith('/')) return relativePath.substring(1);
    final baseDir = basePath.contains('/')
        ? basePath.substring(0, basePath.lastIndexOf('/'))
        : '';
    return baseDir.isNotEmpty ? '$baseDir/$relativePath' : relativePath;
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
