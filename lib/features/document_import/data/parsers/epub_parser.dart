import 'dart:io';
import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter/foundation.dart';
import 'package:xml/xml.dart';

import '../../domain/entities/document_content.dart';
import '../../domain/entities/document_parser.dart';

/// Production-quality EPUB parser.
/// Extracts chapters, text, images, metadata, and reading direction.
class EpubParser extends DocumentParser {
  @override
  String get name => 'EPUB Parser';

  @override
  List<String> get supportedExtensions => ['epub'];

  @override
  Future<ParserResult> parse(String filePath) async {
    final sw = Stopwatch()..start();
    final warnings = <ImportWarning>[];

    try {
      final file = File(filePath);
      if (!await file.exists()) {
        sw.stop();
        return ParserResult.failure(
          error: const ImportError(
            type: ImportErrorType.fileNotFound,
            message: 'File not found',
          ),
          parserName: name,
          elapsedTime: sw.elapsed,
        );
      }

      final fileSize = await file.length();
      if (fileSize == 0) {
        sw.stop();
        return ParserResult.failure(
          error: const ImportError(
            type: ImportErrorType.fileEmpty,
            message: 'File is empty',
          ),
          parserName: name,
          elapsedTime: sw.elapsed,
        );
      }

      // Read and validate ZIP
      final bytes = await file.readAsBytes();
      Archive archive;
      try {
        archive = ZipDecoder().decodeBytes(bytes);
      } catch (e) {
        sw.stop();
        return ParserResult.failure(
          error: const ImportError(
            type: ImportErrorType.corruptedFile,
            message: 'Not a valid ZIP/EPUB file',
            details: 'File cannot be decompressed',
          ),
          parserName: name,
          elapsedTime: sw.elapsed,
        );
      }

      // Validate EPUB structure
      final containerFile = archive.files
          .where((f) => f.name == 'META-INF/container.xml')
          .toList();

      if (containerFile.isEmpty) {
        sw.stop();
        return ParserResult.failure(
          error: const ImportError(
            type: ImportErrorType.corruptedFile,
            message: 'Missing META-INF/container.xml',
            details: 'Not a valid EPUB structure',
          ),
          parserName: name,
          elapsedTime: sw.elapsed,
        );
      }

      // Parse container.xml to find OPF path
      final containerXml = _decodeFile(containerFile.first);
      if (containerXml == null) {
        sw.stop();
        return ParserResult.failure(
          error: const ImportError(
            type: ImportErrorType.corruptedFile,
            message: 'Cannot read container.xml',
          ),
          parserName: name,
          elapsedTime: sw.elapsed,
        );
      }

      final opfPath = _parseContainerXml(containerXml);
      if (opfPath == null) {
        sw.stop();
        return ParserResult.failure(
          error: const ImportError(
            type: ImportErrorType.corruptedFile,
            message: 'Cannot find OPF file in container.xml',
          ),
          parserName: name,
          elapsedTime: sw.elapsed,
        );
      }

      // Parse OPF
      final opfFile = archive.files.where((f) => f.name == opfPath).toList();

      if (opfFile.isEmpty) {
        sw.stop();
        return ParserResult.failure(
          error: ImportError(
            type: ImportErrorType.corruptedFile,
            message: 'OPF file not found: $opfPath',
          ),
          parserName: name,
          elapsedTime: sw.elapsed,
        );
      }

      final opfXml = _decodeFile(opfFile.first);
      if (opfXml == null) {
        sw.stop();
        return ParserResult.failure(
          error: const ImportError(
            type: ImportErrorType.corruptedFile,
            message: 'Cannot read OPF file',
          ),
          parserName: name,
          elapsedTime: sw.elapsed,
        );
      }

      final opfDir = opfPath.substring(0, opfPath.lastIndexOf('/') + 1);
      final opfData = _parseOpf(opfXml, opfDir);

      // Parse TOC
      final tocItems = <_TocItem>[];
      if (opfData.tocHref != null) {
        final tocPath = opfDir + opfData.tocHref!;
        final tocFile = archive.files.where((f) => f.name == tocPath).toList();
        if (tocFile.isNotEmpty) {
          final tocXml = _decodeFile(tocFile.first);
          if (tocXml != null) {
            tocItems.addAll(_parseTocNcx(tocXml));
          }
        }
      }

      // Pre-index all non-decorative images in EPUB archive
      final imageFiles = <String, Uint8List>{};
      for (final f in archive.files) {
        if (!f.isFile) continue;
        final lower = f.name.toLowerCase();
        if (lower.endsWith('.png') ||
            lower.endsWith('.jpg') ||
            lower.endsWith('.jpeg') ||
            lower.endsWith('.gif') ||
            lower.endsWith('.webp')) {
          final imgBytes = Uint8List.fromList(f.content as List<int>);
          if (imgBytes.length >= 3500 &&
              !RegExp(r'(fuente|logo|ex_libris|watermark|bullet|divider|dropcap|sigil)', caseSensitive: false)
                  .hasMatch(lower)) {
            imageFiles[f.name] = imgBytes;
            imageFiles[lower] = imgBytes;
            imageFiles[lower.split('/').last] = imgBytes;
          }
        }
      }

      // Extract content in spine order
      final pages = <DocumentPage>[];
      final allImages = <DocumentImage>[];
      final allText = StringBuffer();
      final visitedSpineFiles = <String>{};

      for (int i = 0; i < opfData.spineHrefs.length; i++) {
        final href = opfData.spineHrefs[i];
        final cleanHref = Uri.decodeComponent(href.split('#').first).toLowerCase();
        if (visitedSpineFiles.contains(cleanHref)) continue;
        visitedSpineFiles.add(cleanHref);
        final fullPath = opfDir + href;

        final contentFile = archive.files
            .where((f) => f.name == fullPath)
            .toList();

        if (contentFile.isEmpty) {
          warnings.add(
            ImportWarning(
              'Content file not found: $href',
              details: 'Skipped in reading order',
            ),
          );
          continue;
        }

        final contentBytes = _decodeFileBytes(contentFile.first);
        if (contentBytes == null) {
          warnings.add(ImportWarning('Cannot decode: $href'));
          continue;
        }

        // Extract text and images from XHTML
        final parsed = _parseXhtmlContent(contentBytes, fullPath, imageFiles);

        if (parsed.text.isNotEmpty || parsed.images.isNotEmpty) {
          pages.add(
            DocumentPage(
              pageNumber: i + 1,
              text: parsed.text,
              images: parsed.images,
              readingDirection: parsed.readingDirection,
            ),
          );
          allText.write(parsed.text);
          allText.write('\n\n');
          allImages.addAll(parsed.images);
        }
      }

      if (allText.toString().trim().isEmpty) {
        sw.stop();
        return ParserResult.failure(
          error: const ImportError(
            type: ImportErrorType.parseFailed,
            message: 'EPUB contains no extractable text',
          ),
          warnings: warnings,
          parserName: name,
          elapsedTime: sw.elapsed,
        );
      }

      sw.stop();
      return ParserResult.success(
        content: DocumentContent(
          extractedText: allText.toString().trim(),
          pages: pages,
          images: allImages,
          metadata: DocumentMetadata(
            title: opfData.title,
            author: opfData.creator,
            detectedLanguage: opfData.language,
            pageCount: pages.length,
            readingDirection: opfData.readingDirection,
            fileSizeBytes: fileSize,
            parserUsed: name,
            importedAt: DateTime.now(),
          ),
        ),
        warnings: warnings,
        parserName: name,
        elapsedTime: sw.elapsed,
      );
    } on FileSystemException catch (e) {
      sw.stop();
      return ParserResult.failure(
        error: ImportError(
          type: ImportErrorType.parseFailed,
          message: 'Failed to read file: ${e.message}',
          details: e.osError?.message,
          filePath: filePath,
          parserName: name,
        ),
        parserName: name,
        elapsedTime: sw.elapsed,
      );
    } catch (e) {
      sw.stop();
      return ParserResult.failure(
        error: ImportError(
          type: ImportErrorType.parseFailed,
          message: 'EPUB parsing failed: $e',
          filePath: filePath,
          parserName: name,
        ),
        parserName: name,
        elapsedTime: sw.elapsed,
      );
    }
  }

  /// Decode an archive file to UTF-8 string.
  String? _decodeFile(ArchiveFile file) {
    try {
      final content = file.content;
      if (content is List<int>) {
        return utf8.decode(content, allowMalformed: true);
      }
      return content?.toString();
    } catch (e) {
      debugPrint('[EpubParser] Failed decoding ${file.name}: $e');
      return null;
    }
  }

  /// Decode an archive file to raw bytes.
  List<int>? _decodeFileBytes(ArchiveFile file) {
    try {
      final content = file.content;
      if (content is List<int>) return content;
      return null;
    } catch (e) {
      debugPrint('[EpubParser] Failed reading bytes from ${file.name}: $e');
      return null;
    }
  }

  /// Parse container.xml to find the rootfile OPF path.
  String? _parseContainerXml(String xml) {
    try {
      final doc = XmlDocument.parse(xml);
      final rootfiles = doc.findAllElements('rootfile');
      for (final rf in rootfiles) {
        final mediaType = rf.getAttribute('media-type');
        final fullPath = rf.getAttribute('full-path');
        if (mediaType == 'application/oebps-package+xml' && fullPath != null) {
          return fullPath;
        }
      }
      return null;
    } catch (e) {
      debugPrint('[EpubParser] Invalid container.xml: $e');
      return null;
    }
  }

  /// Parsed OPF data.
  _OpfData _parseOpf(String xml, String opfDir) {
    final data = _OpfData();
    try {
      final doc = XmlDocument.parse(xml);

      // Parse metadata
      final metadata = doc.findAllElements('metadata').firstOrNull;
      if (metadata != null) {
        data.title = _getElementText(metadata, 'dc:title');
        data.creator = _getElementText(metadata, 'dc:creator');
        data.publisher = _getElementText(metadata, 'dc:publisher');
        data.language = _getElementText(metadata, 'dc:language');
        data.identifier = _getElementText(metadata, 'dc:identifier');
        data.description = _getElementText(metadata, 'dc:description');
        data.date = _getElementText(metadata, 'dc:date');

        // Reading direction from dir attribute or metadata
        final dirEl = metadata.findAllElements('dc:title').firstOrNull;
        final dirAttr = dirEl?.getAttribute('dir');
        if (dirAttr == 'rtl') {
          data.readingDirection = DocumentReadingDirection.rtl;
        } else if (data.language != null) {
          final lang = data.language!.toLowerCase();
          if (lang.startsWith('ar') ||
              lang.startsWith('he') ||
              lang.startsWith('fa') ||
              lang.startsWith('ur')) {
            data.readingDirection = DocumentReadingDirection.rtl;
          } else if (lang.startsWith('ja') ||
              lang.startsWith('zh') ||
              lang.startsWith('ko')) {
            data.readingDirection = DocumentReadingDirection.vertical;
          }
        }
      }

      // Parse manifest - find items and TOC
      final manifest = doc.findAllElements('manifest').firstOrNull;
      if (manifest != null) {
        for (final item in manifest.findAllElements('item')) {
          final id = item.getAttribute('id') ?? '';
          final href = item.getAttribute('href') ?? '';
          final mediaType = item.getAttribute('media-type') ?? '';

          // Find TOC (ncx or nav)
          if (id == 'ncx' || mediaType == 'application/x-dtbncx+xml') {
            data.tocHref = href;
          }
        }
      }

      // Parse spine - get reading order
      final spine = doc.findAllElements('spine').firstOrNull;
      if (spine != null) {
        for (final ref in spine.findAllElements('itemref')) {
          final idref = ref.getAttribute('idref') ?? '';
          data.spineIds.add(idref);
        }
      }

      // Map spine IDs to hrefs via manifest
      if (manifest != null) {
        final idToHref = <String, String>{};
        for (final item in manifest.findAllElements('item')) {
          final id = item.getAttribute('id') ?? '';
          final href = item.getAttribute('href') ?? '';
          idToHref[id] = href;
        }
        for (final id in data.spineIds) {
          final href = idToHref[id];
          if (href != null) {
            data.spineHrefs.add(href);
          }
        }
      }
    } catch (e) {
      debugPrint('[EpubParser] OPF parse warning: $e');
    }
    return data;
  }

  /// Get text content of a child element by tag name.
  String? _getElementText(XmlElement parent, String tagName) {
    try {
      final elements = parent.findAllElements(tagName);
      return elements.firstOrNull?.innerText.trim();
    } catch (e) {
      debugPrint('[EpubParser] Failed reading $tagName: $e');
      return null;
    }
  }

  /// Parse toc.ncx for navigation.
  List<_TocItem> _parseTocNcx(String xml) {
    final items = <_TocItem>[];
    try {
      final doc = XmlDocument.parse(xml);
      final navPoints = doc.findAllElements('navPoint');

      for (final np in navPoints) {
        final label = np
            .findAllElements('navLabel')
            .firstOrNull
            ?.findAllElements('text')
            .firstOrNull
            ?.innerText;
        final src = np
            .findAllElements('content')
            .firstOrNull
            ?.getAttribute('src');
        if (label != null && src != null) {
          items.add(_TocItem(label: label, src: src));
        }
      }
    } catch (e) {
      debugPrint('[EpubParser] Optional TOC parse warning: $e');
    }
    return items;
  }

  /// Parse XHTML content, extracting text and images.
  _ParsedContent _parseXhtmlContent(
    List<int> bytes,
    String filePath,
    Map<String, Uint8List> imageFiles,
  ) {
    final text = StringBuffer();
    final images = <DocumentImage>[];
    DocumentReadingDirection? direction;

    try {
      final html = utf8.decode(bytes, allowMalformed: true);
      final doc = XmlDocument.parse(html);

      // Detect reading direction
      final htmlEl = doc.findAllElements('html').firstOrNull;
      final dirAttr = htmlEl?.getAttribute('dir');
      if (dirAttr == 'rtl') {
        direction = DocumentReadingDirection.rtl;
      }

      // Extract body content
      final body = doc.findAllElements('body').firstOrNull;
      if (body != null) {
        _extractTextFromElement(body, text, images, filePath, imageFiles);
      } else {
        // No body tag, try parsing from root
        _extractTextFromElement(doc.rootElement, text, images, filePath, imageFiles);
      }
    } catch (e) {
      debugPrint('[EpubParser] XML parse fallback for $filePath: $e');
      // Fallback: extract any visible text
      try {
        final html = utf8.decode(bytes, allowMalformed: true);
        final cleaned = html
            .replaceAll(RegExp(r'<script[^>]*>.*?</script>', dotAll: true), '')
            .replaceAll(RegExp(r'<style[^>]*>.*?</style>', dotAll: true), '')
            .replaceAll(RegExp(r'<[^>]+>'), ' ')
            .replaceAll(RegExp(r'\s+'), ' ')
            .trim();
        text.write(cleaned);
      } catch (fallbackErr) {
        debugPrint('[EpubParser] Text fallback failed for $filePath: $fallbackErr');
      }
    }

    return _ParsedContent(
      text: text.toString().trim(),
      images: images,
      readingDirection: direction,
    );
  }

  /// Recursively extract text and images from XML elements (DOM isolation approach).
  void _extractTextFromElement(
    XmlElement element,
    StringBuffer text,
    List<DocumentImage> images,
    String basePath,
    Map<String, Uint8List> imageFiles,
  ) {
    for (final child in element.childElements) {
      final tag = child.name.local.toLowerCase();

      // Isolate non-translatable metadata
      if (['script', 'style', 'head', 'meta', 'link', 'nav'].contains(tag)) {
        continue;
      }

      if (tag == 'img' || tag == 'image') {
        final src =
            child.getAttribute('src') ?? child.getAttribute('xlink:href');
        if (src != null) {
          final cleanSrc = Uri.decodeComponent(src.split('#').first);
          final imgPath = _resolveRelativePath(basePath, cleanSrc);
          final imgBytes = imageFiles[imgPath] ??
              imageFiles[imgPath.toLowerCase()] ??
              imageFiles[cleanSrc.split('/').last.toLowerCase()] ??
              const <int>[];
          if (imgBytes.isNotEmpty) {
            images.add(
              DocumentImage(
                label: child.getAttribute('alt') ?? cleanSrc.split('/').last,
                bytes: imgBytes,
                pageNumber: null,
              ),
            );
          }
        }
        continue;
      }

      // Preserve block isolation for Calibre-style typesetting
      final isBlockLevel = [
        'p',
        'div',
        'h1',
        'h2',
        'h3',
        'h4',
        'h5',
        'h6',
        'blockquote',
        'li',
        'tr',
      ].contains(tag);

      if (isBlockLevel &&
          text.isNotEmpty &&
          !text.toString().endsWith('\n\n')) {
        text.write('\n\n');
      }

      if (tag.startsWith('h') && tag.length == 2) {
        final level = tag.substring(1);
        text.write('${'#' * (int.tryParse(level) ?? 1)} ');
      }

      if (child.childElements.isNotEmpty) {
        _extractTextFromElement(child, text, images, basePath, imageFiles);
      } else {
        final leafText = child.innerText.replaceAll(RegExp(r'\s+'), ' ').trim();
        if (leafText.isNotEmpty) {
          text.write(leafText);
        }
      }

      if (isBlockLevel) {
        text.write('\n\n');
      } else if (['span', 'a', 'strong', 'b', 'em', 'i'].contains(tag)) {
        text.write(' ');
      }
    }
  }

  /// Resolve a relative path against a base path.
  String _resolveRelativePath(String basePath, String relativePath) {
    if (relativePath.startsWith('/')) return relativePath.substring(1);
    final baseDir = basePath.substring(0, basePath.lastIndexOf('/') + 1);
    return baseDir + relativePath;
  }
}

/// Internal OPF data container.
class _OpfData {
  String? title;
  String? creator;
  String? publisher;
  String? language;
  String? identifier;
  String? description;
  String? date;
  String? tocHref;
  List<String> spineIds = [];
  List<String> spineHrefs = [];
  DocumentReadingDirection readingDirection = DocumentReadingDirection.auto;
}

/// Internal TOC item.
class _TocItem {
  final String label;
  final String src;

  const _TocItem({required this.label, required this.src});
}

/// Internal parsed content.
class _ParsedContent {
  final String text;
  final List<DocumentImage> images;
  final DocumentReadingDirection? readingDirection;

  const _ParsedContent({
    required this.text,
    this.images = const [],
    this.readingDirection,
  });
}
