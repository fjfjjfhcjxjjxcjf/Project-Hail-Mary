import 'dart:io';
import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter/foundation.dart';
import 'package:xml/xml.dart';

import '../../domain/entities/document_element.dart';
import '../../domain/entities/layout_parser.dart';

/// EPUB parser that extracts content with tags + images in exact reading order.
/// Sets label, readingOrder per element for Docling-compatible architecture.
class EpubLayoutParser implements LayoutParser {
  int _readingOrder = 0;
  double _currentY = 0;

  static final _punctuationOnlyRegex = RegExp(r'^[\s\|\-—_«»\.\*#~،؛:!?؟]+$');

  // Digital release / junk watermarks (Titivillus, ePub version, Calibre; never strip real story dates)
  static final RegExp _digitalJunkRegex = RegExp(
    r'(ePub\s*(base)?\s*r\d+(\.\d+)?|Titivillus|تیتیویلوس|z-?library|1lib(?:\.\w+)?|'
    r'(?:generated\s+by\s+|created\s+with\s+)?\bcalibre\s+\d+(?:\.\d+)*|'
    r'Editor\s*digital|Digital\s*editor|ویرایشگر\s*دیجیتال|'
    r'Diseño\s*de\s*cubierta|Cover\s*design|طراحی\s*جلد|'
    r'Traducci[oó]n\s*de(\s+\w+){1,4}|ترجمه\s*از(\s+[\u0600-\u06FF]+){1,4}|Translated\s*by(\s+\w+){1,4}|'
    r'^\s*[\d\./-]+\s*(تیتیویلوس|Titivillus)\s*$|'
    r'^\s*(تیتیویلوس|Titivillus)\s*[\d\./-]+\s*$|'
    r'پایه\s*r\d+(\.\d+)?)',
    caseSensitive: false,
  );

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

    // Extract title, author, & OPF cover metadata if present
    String detectedTitle = _extractTitle(filePath);
    String detectedAuthor = '';
    String opfCoverId = '';
    final metadata = opfDoc.findAllElements('metadata').firstOrNull;
    if (metadata != null) {
      for (final child in metadata.childElements) {
        final local = child.name.local.toLowerCase();
        if (local == 'title' && child.innerText.trim().isNotEmpty) {
          detectedTitle = child.innerText.trim();
        } else if (local == 'creator' && child.innerText.trim().isNotEmpty) {
          detectedAuthor = child.innerText.trim();
        } else if (local == 'meta' &&
            (child.getAttribute('name')?.toLowerCase() == 'cover')) {
          final c = child.getAttribute('content') ?? '';
          if (c.isNotEmpty) opfCoverId = c;
        }
      }
    }

    // 1. Map manifest id -> href, media-type, and explicit EPUB cover href
    final idToHref = <String, String>{};
    final manifestHrefs = <String>[];
    String? opfCoverHref;
    final manifest = opfDoc.findAllElements('manifest').firstOrNull;
    if (manifest != null) {
      for (final item in manifest.findAllElements('item')) {
        final id = item.getAttribute('id') ?? '';
        final href = item.getAttribute('href') ?? '';
        final mediaType = item.getAttribute('media-type') ?? '';
        final props = (item.getAttribute('properties') ?? '').toLowerCase();
        if (id.isNotEmpty && href.isNotEmpty) {
          idToHref[id] = href;
        }
        if (opfCoverHref == null && mediaType.startsWith('image/')) {
          if (props.contains('cover-image') ||
              (opfCoverId.isNotEmpty && id == opfCoverId) ||
              id.toLowerCase() == 'cover' ||
              id.toLowerCase() == 'cover-image') {
            opfCoverHref = Uri.decodeComponent(href.split('#').first);
          }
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
          final imgBytes = Uint8List.fromList(f.content as List<int>);
          imageFiles[name] = imgBytes;
          imageFiles[lower] = imgBytes;
          imageFiles[name.split('/').last] = imgBytes;
          imageFiles[name.split('/').last.toLowerCase()] = imgBytes;
          if (name.startsWith(opfDir) && opfDir.isNotEmpty) {
            final rel = name.substring(opfDir.length);
            imageFiles[rel] = imgBytes;
            imageFiles[rel.toLowerCase()] = imgBytes;
          }
        }
      }
    }

    final pages = <PageLayout>[];
    final extractedImages = <ExtractedImage>[];
    int globalTextBlockCount = 0;
    bool coverAdded = false;
    int pageNum = 1;
    String? prevTitle;
    int prevBlockCount = 0;

    Uint8List? opfCoverBytes;
    if (opfCoverHref != null && opfCoverHref.isNotEmpty) {
      final fullCoverPath = opfDir.isNotEmpty ? '$opfDir$opfCoverHref' : opfCoverHref;
      final coverBasename = opfCoverHref.split('/').last;
      final candidate = imageFiles[fullCoverPath] ??
          imageFiles[fullCoverPath.toLowerCase()] ??
          imageFiles[opfCoverHref] ??
          imageFiles[opfCoverHref.toLowerCase()] ??
          imageFiles[coverBasename] ??
          imageFiles[coverBasename.toLowerCase()];
      if (candidate != null) {
        final dims = ExtractedImage.probeDimensions(candidate);
        if (!ExtractedImage.isJunkImage(
          coverBasename,
          candidate.length,
          width: dims.width,
          height: dims.height,
        )) {
          opfCoverBytes = candidate;
        }
      }
    }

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

        // Deduplicate duplicate alternate versions in spine (e.g. 1.xhtml vs 2.xhtml in The Egg)
        final titleMatch = RegExp(r'<title>(.*?)</title>', caseSensitive: false).firstMatch(html);
        final currentTitle = titleMatch?.group(1)?.trim();

        if (prevTitle != null &&
            currentTitle != null &&
            prevTitle == currentTitle &&
            prevBlockCount >= 25) {
          // Skip redundant duplicate translation version
          continue;
        }

        final elements = _parseXhtml(
          html,
          imageFiles,
          fullArchivePath,
        );

        if (elements.isNotEmpty) {
          // Strict Page/Section Breaks & Prepend bold Persian section headers
          final lowerPath = contentFile.toLowerCase();
          final isSynopsis = RegExp(r'(synopsis|summary|resumen|sommaire|خلاصه)', caseSensitive: false).hasMatch(lowerPath);
          final isAuthor = RegExp(r'(author|autor|auteur|نویسنده|biography|biografia)', caseSensitive: false).hasMatch(lowerPath);

          if (isSynopsis) {
            final hasSectionHeader = elements.any((e) =>
                e is TextBlock && e.text.contains('درباره کتاب'));
            if (!hasSectionHeader) {
              elements.insert(
                0,
                DocumentElement.textBlock(
                  text: 'درباره کتاب',
                  x: 0,
                  y: 0,
                  width: 400,
                  height: 30,
                  fontSize: 18.0,
                  fontWeight: 'bold',
                  label: DocItemLabel.sectionHeader,
                  selfRef: '#/section/synopsis',
                  readingOrder: 0,
                ),
              );
            }
          } else if (isAuthor) {
            final hasSectionHeader = elements.any((e) =>
                e is TextBlock &&
                (e.text.contains('درباره نویسنده') ||
                    e.text.contains('درباره‌ی نویسنده')));
            if (!hasSectionHeader) {
              final imgIdx = elements.indexWhere((e) => e is ImageBlock);
              final insertIdx = imgIdx >= 0 ? imgIdx + 1 : 0;
              elements.insert(
                insertIdx,
                DocumentElement.textBlock(
                  text: 'درباره نویسنده',
                  x: 0,
                  y: 0,
                  width: 400,
                  height: 30,
                  fontSize: 18.0,
                  fontWeight: 'bold',
                  label: DocItemLabel.sectionHeader,
                  selfRef: '#/section/author',
                  readingOrder: 0,
                ),
              );
            }
          }

          // Anchor images strictly in post-header DOM reading order
          final coverKey = (opfCoverHref ?? '').split('/').last.toLowerCase();
          final pageIdxZero = pages.length;
          for (int elIdx = 0; elIdx < elements.length; elIdx++) {
            final el = elements[elIdx];
            if (el is TextBlock && el.text.trim().isNotEmpty) {
              globalTextBlockCount++;
            } else if (el is ImageBlock && el.imageBytes.isNotEmpty) {
              final altName = el.altText.replaceFirst('Image: ', '').trim();
              final w = el.width.round();
              final h = el.height.round();
              if (ExtractedImage.isJunkImage(
                altName,
                el.imageBytes.length,
                width: w,
                height: h,
              )) {
                continue;
              }
              final isExplicitCover = !coverAdded &&
                  ((coverKey.isNotEmpty &&
                          altName.toLowerCase() == coverKey) ||
                      (pages.isEmpty &&
                          globalTextBlockCount == 0 &&
                          (lowerPath.contains('cover') ||
                              el.imageBytes.length >= 15360 ||
                              (w > 300 && h > 300))) ||
                      lowerPath.contains('cover'));
              if (isExplicitCover) {
                coverAdded = true;
              }
              final imgId = 'IMG_${extractedImages.length}';
              String detectedCaption = '';
              if (!isExplicitCover && elIdx + 1 < elements.length) {
                final nextEl = elements[elIdx + 1];
                if (nextEl is TextBlock &&
                    nextEl.text.trim().length <= 180 &&
                    ExtractedImage.extractFigureNumber(nextEl.text) != null) {
                  detectedCaption = nextEl.text.trim();
                }
              }
              extractedImages.add(
                ExtractedImage(
                  bytes: el.imageBytes,
                  isCover: isExplicitCover,
                  afterBlockIndex:
                      isExplicitCover ? -1 : (globalTextBlockCount - 1),
                  mimeType: el.mimeType,
                  name: altName,
                  width: w,
                  height: h,
                  id: imgId,
                  pageIndex: pageIdxZero,
                  caption: detectedCaption,
                  tempFilePath: ExtractedImage.writeTempImageAsset(
                    el.imageBytes,
                    id: imgId,
                    mimeType: el.mimeType,
                    namespace: 'epub',
                  ),
                ),
              );
            }
          }

          pages.add(
            PageLayout(
              pageNumber: pageNum++,
              elements: elements,
              pageWidth: 612,
              pageHeight: 800,
            ),
          );

          prevTitle = currentTitle;
          prevBlockCount = elements.length;
        }
      } catch (e) {
        debugPrint('[EpubLayoutParser] Skipping unreadable spine file $contentFile: $e');
      }
    }

    // If OPF declared a valid cover image not already embedded in any spine XHTML, prepend Page 1 Cover
    if (opfCoverBytes != null && !coverAdded) {
      final coverName = (opfCoverHref ?? 'cover.jpg').split('/').last;
      final coverDims = ExtractedImage.probeDimensions(opfCoverBytes);
      final coverW = coverDims.width > 0 ? coverDims.width : 400;
      final coverH = coverDims.height > 0 ? coverDims.height : 600;
      final coverMime = _getMimeType(coverName.toLowerCase());
      const coverId = 'IMG_COVER';
      extractedImages.insert(
        0,
        ExtractedImage(
          bytes: opfCoverBytes,
          isCover: true,
          afterBlockIndex: -1,
          mimeType: coverMime,
          name: coverName,
          width: coverW,
          height: coverH,
          id: coverId,
          pageIndex: 0,
          tempFilePath: ExtractedImage.writeTempImageAsset(
            opfCoverBytes,
            id: coverId,
            mimeType: coverMime,
            namespace: 'epub',
          ),
        ),
      );
      // Normalize sequential deterministic IDs IMG_0, IMG_1, ... across all extracted images
      for (int idx = 0; idx < extractedImages.length; idx++) {
        final cur = extractedImages[idx];
        final normId = 'IMG_$idx';
        final shiftedPage = cur.pageIndex >= 0 && !cur.isCover
            ? cur.pageIndex + 1
            : cur.pageIndex;
        extractedImages[idx] = ExtractedImage(
          bytes: cur.bytes,
          isCover: cur.isCover,
          afterBlockIndex: cur.afterBlockIndex,
          mimeType: cur.mimeType,
          name: cur.name,
          width: cur.width,
          height: cur.height,
          id: normId,
          pageIndex: shiftedPage,
          caption: cur.caption,
          tempFilePath: ExtractedImage.writeTempImageAsset(
            cur.bytes,
            id: normId,
            mimeType: cur.mimeType,
            namespace: 'epub',
          ),
        );
      }
      pages.insert(
        0,
        PageLayout(
          pageNumber: 1,
          elements: <DocumentElement>[
            DocumentElement.imageBlock(
              imageBytes: opfCoverBytes,
              x: 0,
              y: 0,
              width: 400,
              height: 600,
              mimeType: _getMimeType(coverName.toLowerCase()),
              altText: 'Cover',
              label: DocItemLabel.picture,
              selfRef: '#/cover',
              readingOrder: -1,
            ),
          ],
          pageWidth: 612,
          pageHeight: 800,
        ),
      );
      for (int p = 0; p < pages.length; p++) {
        pages[p] = pages[p].copyWith(pageNumber: p + 1);
      }
    }

    return DocumentLayout(
      pages: pages,
      title: detectedTitle,
      author: detectedAuthor,
      sourceFormat: 'epub',
      extractedImages: extractedImages,
    );
  }

  String _normalizeXhtmlForXml(String raw) {
    var s = raw
        .replaceAll('&nbsp;', '&#160;')
        .replaceAll('&mdash;', '&#8212;')
        .replaceAll('&ndash;', '&#8211;')
        .replaceAll('&hellip;', '&#8230;')
        .replaceAll('&laquo;', '&#171;')
        .replaceAll('&raquo;', '&#187;')
        .replaceAll('&ldquo;', '&#8220;')
        .replaceAll('&rdquo;', '&#8221;')
        .replaceAll('&lsquo;', '&#8216;')
        .replaceAll('&rsquo;', '&#8217;')
        .replaceAll('&copy;', '&#169;')
        .replaceAll('&reg;', '&#174;')
        .replaceAll('&trade;', '&#8482;');
    // Self-close void HTML tags if unclosed so XmlDocument.parse handles HTML5 EPUB chapters
    s = s.replaceAllMapped(
      RegExp(r'<(br|hr)(\s[^>]*)?(?<!/)>', caseSensitive: false),
      (m) => '<${m[1]}${m[2] ?? ''} />',
    );
    return s;
  }

  List<DocumentElement> _parseXhtml(
    String html,
    Map<String, Uint8List> imageFiles,
    String basePath,
  ) {
    final elements = <DocumentElement>[];
    _currentY = 0.0;

    try {
      final doc = XmlDocument.parse(_normalizeXhtmlForXml(html));
      _parseElement(
        doc.rootElement,
        elements,
        imageFiles,
        basePath,
      );
      return elements;
    } catch (e) {
      debugPrint('[EpubLayoutParser] XmlDocument.parse failed on $basePath ($e); using single-pass offset extractor.');
    }

    // Single-pass DOM offset extractor so malformed XHTML never loses blocks or reorders images
    final bodyMatch = RegExp(r'<body[^>]*>([\s\S]*?)</body>', caseSensitive: false).firstMatch(html);
    final bodyHtml = bodyMatch?.group(1) ?? html;
    final tokenRegex = RegExp(
      r'<(h[1-6]|p|blockquote|li)\b[^>]*>([\s\S]*?)</\1>|<(img|image)\b([^>]*?)/?>',
      caseSensitive: false,
    );

    for (final m in tokenRegex.allMatches(bodyHtml)) {
      final textTag = m.group(1)?.toLowerCase();
      final imgTag = m.group(3)?.toLowerCase();

      if (imgTag != null) {
        final attrs = m.group(4) ?? '';
        final srcMatch = RegExp(r'''(?:src|xlink:href|href)\s*=\s*["']([^"']+)["']''', caseSensitive: false)
            .firstMatch(attrs);
        if (srcMatch != null) {
          final cleanSrc = Uri.decodeComponent(srcMatch.group(1)!.split('#').first);
          final resolvedPath = _resolvePath(basePath, cleanSrc);
          final fname = cleanSrc.split('/').last.toLowerCase();
          final imageBytes = imageFiles[resolvedPath] ??
              imageFiles[resolvedPath.toLowerCase()] ??
              imageFiles[cleanSrc] ??
              imageFiles[cleanSrc.toLowerCase()] ??
              imageFiles[fname];
          if (imageBytes != null &&
              !_isDecorativeImage(fname, imageBytes)) {
            final dims = ExtractedImage.probeDimensions(imageBytes);
            elements.add(
              DocumentElement.imageBlock(
                imageBytes: imageBytes,
                x: 0,
                y: _currentY,
                width: dims.width > 0 ? dims.width.toDouble() : 400,
                height: dims.height > 0 ? dims.height.toDouble() : 300,
                mimeType: _getMimeType(cleanSrc.toLowerCase()),
                altText: 'Image: ${cleanSrc.split('/').last}',
                label: DocItemLabel.picture,
                selfRef: '#/images/${elements.whereType<ImageBlock>().length}',
                readingOrder: _readingOrder++,
              ),
            );
            _currentY += 314.0;
          }
        }
        continue;
      }

      if (textTag != null) {
        final innerHtml = m.group(2) ?? '';
        // Extract inline image inside leaf block in order before text
        for (final inlineImg in RegExp(r'<(?:img|image)\b([^>]*?)/?>', caseSensitive: false).allMatches(innerHtml)) {
          final attrs = inlineImg.group(1) ?? '';
          final srcMatch = RegExp(r'''(?:src|xlink:href|href)\s*=\s*["']([^"']+)["']''', caseSensitive: false)
              .firstMatch(attrs);
          if (srcMatch != null) {
            final cleanSrc = Uri.decodeComponent(srcMatch.group(1)!.split('#').first);
            final resolvedPath = _resolvePath(basePath, cleanSrc);
            final fname = cleanSrc.split('/').last.toLowerCase();
            final imageBytes = imageFiles[resolvedPath] ??
                imageFiles[resolvedPath.toLowerCase()] ??
                imageFiles[cleanSrc] ??
                imageFiles[cleanSrc.toLowerCase()] ??
                imageFiles[fname];
            if (imageBytes != null &&
                !_isDecorativeImage(fname, imageBytes)) {
              final dims = ExtractedImage.probeDimensions(imageBytes);
              elements.add(
                DocumentElement.imageBlock(
                  imageBytes: imageBytes,
                  x: 0,
                  y: _currentY,
                  width: dims.width > 0 ? dims.width.toDouble() : 400,
                  height: dims.height > 0 ? dims.height.toDouble() : 300,
                  mimeType: _getMimeType(cleanSrc.toLowerCase()),
                  altText: 'Image: ${cleanSrc.split('/').last}',
                  label: DocItemLabel.picture,
                  selfRef: '#/images/${elements.whereType<ImageBlock>().length}',
                  readingOrder: _readingOrder++,
                ),
              );
              _currentY += 314.0;
            }
          }
        }

        final cleaned = _cleanAndDecodeText(innerHtml);
        if (cleaned.isNotEmpty &&
            !_punctuationOnlyRegex.hasMatch(cleaned) &&
            !_digitalJunkRegex.hasMatch(cleaned)) {
          final isHeading = textTag.startsWith('h');
          final level = isHeading ? (int.tryParse(textTag.substring(1)) ?? 1) : 0;
          elements.add(
            DocumentElement.textBlock(
              text: cleaned,
              x: 0,
              y: _currentY,
              width: 400,
              height: isHeading ? 30 : 20,
              fontSize: isHeading ? (24.0 - level * 2) : 12.0,
              fontWeight: isHeading ? 'bold' : 'normal',
              label: isHeading
                  ? (textTag == 'h1' ? DocItemLabel.title : DocItemLabel.sectionHeader)
                  : DocItemLabel.text,
              selfRef: '#/texts/${elements.length}',
              readingOrder: _readingOrder++,
            ),
          );
          _currentY += isHeading ? 36.0 : 24.0;
        }
      }
    }

    return elements;
  }

  String _getAttr(XmlElement el, List<String> names) {
    for (final name in names) {
      final direct = el.getAttribute(name);
      if (direct != null && direct.isNotEmpty) return direct;
      for (final a in el.attributes) {
        final local = a.name.local.toLowerCase();
        final qualified = a.name.qualified.toLowerCase();
        final target = name.toLowerCase();
        if (local == target ||
            qualified == target ||
            qualified.endsWith(':$target') ||
            (target == 'xlink:href' && local == 'href')) {
          if (a.value.isNotEmpty) return a.value;
        }
      }
    }
    return '';
  }

  bool _isDecorativeImage(String filename, Uint8List bytes) {
    final dims = bytes.length < 5120
        ? ExtractedImage.probeDimensions(bytes)
        : const (width: 0, height: 0);
    return ExtractedImage.isJunkImage(
      filename,
      bytes.length,
      width: dims.width,
      height: dims.height,
    );
  }

  void _extractImage(
    XmlElement element,
    List<DocumentElement> elements,
    Map<String, Uint8List> imageFiles,
    String basePath,
  ) {
    final src = _getAttr(element, ['src', 'href', 'xlink:href']);
    if (src.isEmpty) return;

    final cleanSrc = Uri.decodeComponent(src.split('#').first);
    final resolvedPath = _resolvePath(basePath, cleanSrc);
    final fname = cleanSrc.split('/').last.toLowerCase();
    final imageBytes = imageFiles[resolvedPath] ??
        imageFiles[resolvedPath.toLowerCase()] ??
        imageFiles[cleanSrc] ??
        imageFiles[cleanSrc.toLowerCase()] ??
        imageFiles[fname];

    if (imageBytes == null) return;

    final dims = ExtractedImage.probeDimensions(imageBytes);
    double imgWidth = dims.width > 0 ? dims.width.toDouble() : 400.0;
    double imgHeight = dims.height > 0 ? dims.height.toDouble() : 300.0;

    final style = element.getAttribute('style');
    if (dims.width <= 0 && style != null) {
      final widthMatch = RegExp(r'width:(\d+(\.\d+)?)(px)?').firstMatch(style);
      final heightMatch = RegExp(r'height:(\d+(\.\d+)?)(px)?').firstMatch(style);
      if (widthMatch != null) {
        imgWidth = double.tryParse(widthMatch.group(1)!) ?? imgWidth;
      }
      if (heightMatch != null) {
        imgHeight = double.tryParse(heightMatch.group(1)!) ?? imgHeight;
      }
    } else if (dims.width <= 0) {
      final widthAttr = _getAttr(element, ['width']);
      final heightAttr = _getAttr(element, ['height']);
      if (widthAttr.isNotEmpty) {
        imgWidth = double.tryParse(widthAttr) ?? imgWidth;
      }
      if (heightAttr.isNotEmpty) {
        imgHeight = double.tryParse(heightAttr) ?? imgHeight;
      }
    }

    if (ExtractedImage.isJunkImage(
      fname,
      imageBytes.length,
      width: imgWidth.round(),
      height: imgHeight.round(),
    )) {
      return;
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
      return;
    }

    // Standalone Images (supports <img> and SVG <image>)
    if (tagName == 'img' || tagName == 'image') {
      _extractImage(element, elements, imageFiles, basePath);
      return;
    }

    // Always recurse into SVG to find <image> elements (e.g. Cover.xhtml)
    if (tagName == 'svg') {
      for (final child in element.childElements) {
        _parseElement(child, elements, imageFiles, basePath);
      }
      return;
    }

    // Headings, Paragraphs, Blockquotes, Divs
    final isHeading = tagName.startsWith('h') && tagName.length == 2;
    final isP = tagName == 'p' || tagName == 'li' || tagName == 'blockquote';
    final isDiv = tagName == 'div';

    // Check if element contains any block-level child tags
    final childTags = element.childElements.map((c) => c.name.local.toLowerCase()).toList();
    final hasChildBlocks = childTags.any((ct) =>
        ct == 'p' ||
        ct == 'div' ||
        ct == 'li' ||
        ct == 'blockquote' ||
        ct == 'section' ||
        ct == 'article' ||
        (ct.startsWith('h') && ct.length == 2));

    // If it is a container with child blocks, recurse into children in exact document order
    if (hasChildBlocks) {
      for (final child in element.childElements) {
        _parseElement(child, elements, imageFiles, basePath);
      }
      return;
    }

    // If it is a leaf block (or container with only inline content):
    if (isHeading || isP || isDiv) {
      // 1. Extract any inline non-decorative images first (e.g. <h1><img ...The-Egg.jpg/></h1> or <p><img ...Author.png/></p>)
      for (final img in [
        ...element.findAllElements('img'),
        ...element.findAllElements('image'),
      ]) {
        _extractImage(img, elements, imageFiles, basePath);
      }

      // 2. Extract clean paragraph text
      final rawText = _cleanAndDecodeText(element.innerText);
      if (rawText.isNotEmpty &&
          !_punctuationOnlyRegex.hasMatch(rawText) &&
          !_digitalJunkRegex.hasMatch(rawText)) {
        final textElements = elements.whereType<TextBlock>().toList();
        final lastText = textElements.isNotEmpty ? textElements.last.text.trim() : null;
        if (lastText != rawText) {
          final fontSize = isHeading
              ? (24.0 - (int.tryParse(tagName.substring(1)) ?? 1) * 2)
              : 12.0;
          final label = isHeading
              ? (tagName == 'h1' ? DocItemLabel.title : DocItemLabel.sectionHeader)
              : DocItemLabel.text;

          elements.add(
            DocumentElement.textBlock(
              text: rawText,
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
      return;
    }

    // Default: recurse into children (body, section, article, etc.)
    for (final child in element.childElements) {
      _parseElement(child, elements, imageFiles, basePath);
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
