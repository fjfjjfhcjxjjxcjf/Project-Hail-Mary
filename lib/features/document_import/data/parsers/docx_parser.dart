import 'dart:io';
import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:flutter/foundation.dart';
import 'package:xml/xml.dart';

import '../../domain/entities/document_content.dart';
import '../../domain/entities/document_parser.dart';

/// Production-quality DOCX parser.
/// Extracts paragraphs, headings, tables, images, and metadata from .docx files.
class DocxParser extends DocumentParser {
  @override
  String get name => 'DOCX Parser';

  @override
  List<String> get supportedExtensions => ['docx'];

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
            message: 'Not a valid ZIP/DOCX file',
            details: 'File cannot be decompressed',
          ),
          parserName: name,
          elapsedTime: sw.elapsed,
        );
      }

      // Validate DOCX structure - must have word/document.xml
      final documentXml = archive.files
          .where((f) => f.name == 'word/document.xml')
          .toList();

      if (documentXml.isEmpty) {
        sw.stop();
        return ParserResult.failure(
          error: const ImportError(
            type: ImportErrorType.corruptedFile,
            message: 'Missing word/document.xml',
            details: 'Not a valid DOCX structure',
          ),
          parserName: name,
          elapsedTime: sw.elapsed,
        );
      }

      // Parse core metadata
      final metadata = _parseMetadata(archive, fileSize);

      // Parse content types for image detection
      final contentTypes = _parseContentTypes(archive);

      // Extract images
      final images = _extractImages(archive);

      // Parse main document content
      final docXml = _decodeFile(documentXml.first);
      if (docXml == null) {
        sw.stop();
        return ParserResult.failure(
          error: const ImportError(
            type: ImportErrorType.corruptedFile,
            message: 'Cannot read document.xml',
          ),
          parserName: name,
          elapsedTime: sw.elapsed,
        );
      }

      final parsed = _parseDocumentXml(docXml, images);

      if (parsed.text.trim().isEmpty && parsed.pages.isEmpty) {
        sw.stop();
        return ParserResult.failure(
          error: const ImportError(
            type: ImportErrorType.parseFailed,
            message: 'DOCX contains no extractable text',
          ),
          warnings: warnings,
          parserName: name,
          elapsedTime: sw.elapsed,
        );
      }

      sw.stop();
      return ParserResult.success(
        content: DocumentContent(
          extractedText: parsed.text,
          pages: parsed.pages,
          images: images,
          metadata: metadata,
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
          message: 'DOCX parsing failed: $e',
          filePath: filePath,
          parserName: name,
        ),
        parserName: name,
        elapsedTime: sw.elapsed,
      );
    }
  }

  /// Decode archive file to UTF-8 string.
  String? _decodeFile(ArchiveFile file) {
    try {
      final content = file.content;
      if (content is List<int>) {
        return utf8.decode(content, allowMalformed: true);
      }
      return content?.toString();
    } catch (e) {
      debugPrint('[DocxParser] Failed decoding ${file.name}: $e');
      return null;
    }
  }

  /// Parse docProps/core.xml and app.xml for metadata.
  DocumentMetadata _parseMetadata(Archive archive, int fileSize) {
    String? title;
    String? author;
    String? subject;
    String? language;
    DateTime? created;
    DateTime? modified;

    // core.xml has most metadata
    final coreFile = archive.files
        .where((f) => f.name == 'docProps/core.xml')
        .toList();

    if (coreFile.isNotEmpty) {
      final xml = _decodeFile(coreFile.first);
      if (xml != null) {
        try {
          final doc = XmlDocument.parse(xml);
          title = _getDcElement(doc, 'dc:title');
          author = _getDcElement(doc, 'dc:creator');
          subject = _getDcElement(doc, 'dc:subject');
          created = _parseDate(_getDcElement(doc, 'dcterms:created'));
          modified = _parseDate(_getDcElement(doc, 'dcterms:modified'));
        } catch (e) {
          debugPrint('[DocxParser] core.xml parse skipped: $e');
        }
      }
    }

    // app.xml has language and other info
    final appFile = archive.files
        .where((f) => f.name == 'docProps/app.xml')
        .toList();

    if (appFile.isNotEmpty) {
      final xml = _decodeFile(appFile.first);
      if (xml != null) {
        try {
          final doc = XmlDocument.parse(xml);
          final langs = doc.findAllElements('Languages');
          if (langs.isNotEmpty) {
            language = langs.first.innerText.trim();
          }
        } catch (e) {
          debugPrint('[DocxParser] app.xml parse skipped: $e');
        }
      }
    }

    // Fallback: detect language from document.xml xml:lang attribute
    if (language == null) {
      final docFile = archive.files
          .where((f) => f.name == 'word/document.xml')
          .toList();
      if (docFile.isNotEmpty) {
        final xml = _decodeFile(docFile.first);
        if (xml != null) {
          try {
            final doc = XmlDocument.parse(xml);
            final body = doc.findAllElements('w:body').firstOrNull;
            final langEl = body?.findAllElements('w:lang').firstOrNull;
            language = langEl?.getAttribute('w:val');
          } catch (e) {
            debugPrint('[DocxParser] document.xml lang detection skipped: $e');
          }
        }
      }
    }

    return DocumentMetadata(
      title: title,
      author: author,
      detectedLanguage: language,
      fileSizeBytes: fileSize,
      parserUsed: name,
      importedAt: DateTime.now(),
    );
  }

  /// Get text content of a dc: element.
  String? _getDcElement(XmlDocument doc, String tagName) {
    try {
      final elements = doc.findAllElements(tagName);
      if (elements.isNotEmpty) return elements.first.innerText.trim();
      final localName = tagName.split(':').last;
      final allElements = doc.findAllElements(localName);
      if (allElements.isNotEmpty) return allElements.first.innerText.trim();
    } catch (e) {
      debugPrint('[DocxParser] Failed reading $tagName: $e');
    }
    return null;
  }

  /// Parse a date string.
  DateTime? _parseDate(String? dateStr) {
    if (dateStr == null || dateStr.isEmpty) return null;
    try {
      return DateTime.parse(dateStr);
    } catch (e) {
      debugPrint('[DocxParser] Invalid date string "$dateStr": $e');
      return null;
    }
  }

  /// Parse [Content_Types].xml for MIME types.
  Map<String, String> _parseContentTypes(Archive archive) {
    final types = <String, String>{};
    final ctFile = archive.files
        .where((f) => f.name == '[Content_Types].xml')
        .toList();

    if (ctFile.isNotEmpty) {
      final xml = _decodeFile(ctFile.first);
      if (xml != null) {
        try {
          final doc = XmlDocument.parse(xml);
          for (final override in doc.findAllElements('Override')) {
            final partName = override.getAttribute('PartName') ?? '';
            final contentType = override.getAttribute('ContentType') ?? '';
            types[partName] = contentType;
          }
          for (final def in doc.findAllElements('Default')) {
            final ext = def.getAttribute('Extension') ?? '';
            final contentType = def.getAttribute('ContentType') ?? '';
            types[ext] = contentType;
          }
        } catch (e) {
          debugPrint('[DocxParser] Content_Types parse skipped: $e');
        }
      }
    }
    return types;
  }

  /// Extract images from word/media/ folder.
  List<DocumentImage> _extractImages(Archive archive) {
    final images = <DocumentImage>[];
    for (final file in archive.files) {
      if (file.name.startsWith('word/media/') && file.isFile) {
        try {
          final content = file.content;
          if (content is List<int> && content.isNotEmpty) {
            images.add(
              DocumentImage(label: file.name.split('/').last, bytes: content),
            );
          }
        } catch (e) {
          debugPrint('[DocxParser] Skipping media entry ${file.name}: $e');
        }
      }
    }
    return images;
  }

  /// Parse word/document.xml into text and pages.
  _ParsedDocument _parseDocumentXml(String xml, List<DocumentImage> images) {
    final textBuffer = StringBuffer();
    final pages = <DocumentPage>[];
    int pageNumber = 1;
    int paragraphCount = 0;
    final currentParagraph = StringBuffer();

    try {
      final doc = XmlDocument.parse(xml);
      final body = doc.findAllElements('w:body').firstOrNull;

      if (body == null) {
        return _ParsedDocument(text: '', pages: []);
      }

      for (final child in body.childElements) {
        final tag = child.name.local;

        // Handle paragraphs
        if (tag == 'p') {
          final paraText = _extractParagraphText(child);
          if (paraText.trim().isNotEmpty) {
            currentParagraph.write(paraText);
            paragraphCount++;
          }
        }

        // Handle tables
        if (tag == 'tbl') {
          final tableText = _extractTableText(child);
          if (tableText.trim().isNotEmpty) {
            currentParagraph.write('\n$tableText\n');
          }
        }

        // Handle section breaks (page breaks)
        if (tag == 'sectPr' || _hasPageBreak(child)) {
          if (currentParagraph.isNotEmpty) {
            pages.add(
              DocumentPage(
                pageNumber: pageNumber++,
                text: currentParagraph.toString().trim(),
              ),
            );
            textBuffer.write(currentParagraph.toString().trim());
            textBuffer.write('\n\n');
            currentParagraph.clear();
          }
        }
      }

      // Add remaining content as last page
      if (currentParagraph.isNotEmpty) {
        pages.add(
          DocumentPage(
            pageNumber: pageNumber,
            text: currentParagraph.toString().trim(),
          ),
        );
        textBuffer.write(currentParagraph.toString().trim());
      }

      // If no page breaks were found, create a single page
      if (pages.isEmpty && textBuffer.isNotEmpty) {
        pages.add(
          DocumentPage(pageNumber: 1, text: textBuffer.toString().trim()),
        );
      }
    } catch (e) {
      // Fallback: try regex-based extraction
      final fallback = _fallbackExtract(xml);
      if (fallback.isNotEmpty) {
        pages.add(DocumentPage(pageNumber: 1, text: fallback));
        textBuffer.write(fallback);
      }
    }

    return _ParsedDocument(text: textBuffer.toString().trim(), pages: pages);
  }

  /// Extract text from a single paragraph element.
  String _extractParagraphText(XmlElement para) {
    final buffer = StringBuffer();
    final runs = para.findAllElements('w:r');

    for (final run in runs) {
      final rPr = run.findAllElements('w:rPr').firstOrNull;
      final text = _getRunText(run);
      if (text.isEmpty) continue;

      bool isBold = false;
      bool isItalic = false;

      if (rPr != null) {
        isBold = rPr.findAllElements('w:b').isNotEmpty;
        isItalic = rPr.findAllElements('w:i').isNotEmpty;
      }

      if (isBold) buffer.write('**');
      if (isItalic) buffer.write('*');

      buffer.write(text);

      if (isItalic) buffer.write('*');
      if (isBold) buffer.write('**');
    }

    // Handle hyperlink runs
    for (final hyperlink in para.findAllElements('w:hyperlink')) {
      buffer.write(' ');
      for (final run in hyperlink.findAllElements('w:r')) {
        buffer.write(_getRunText(run));
      }
    }

    return buffer.toString();
  }

  /// Get text from a run element.
  String _getRunText(XmlElement run) {
    final buffer = StringBuffer();
    for (final child in run.childElements) {
      if (child.name.local == 't') {
        buffer.write(child.innerText);
      } else if (child.name.local == 'tab') {
        buffer.write('\t');
      } else if (child.name.local == 'br') {
        buffer.write('\n');
      } else if (child.name.local == 'cr') {
        buffer.write('\n');
      }
    }
    return buffer.toString();
  }

  /// Extract text from a table element.
  String _extractTableText(XmlElement table) {
    final rows = <String>[];

    for (final tr in table.findAllElements('w:tr')) {
      final cells = <String>[];
      for (final tc in tr.findAllElements('w:tc')) {
        final cellText = StringBuffer();
        for (final para in tc.findAllElements('w:p')) {
          cellText.write(_extractParagraphText(para));
          cellText.write(' ');
        }
        cells.add(cellText.toString().trim());
      }
      if (cells.isNotEmpty) {
        rows.add(cells.join(' | '));
      }
    }

    return rows.join('\n');
  }

  /// Check if an element contains a page break.
  bool _hasPageBreak(XmlElement element) {
    final breaks = element.findAllElements('w:br');
    for (final br in breaks) {
      if (br.getAttribute('w:type') == 'page') return true;
    }
    return false;
  }

  /// Fallback regex-based text extraction.
  String _fallbackExtract(String xml) {
    return xml
        .replaceAll(RegExp(r'<w:p[^>]*>'), '\n')
        .replaceAll(RegExp(r'<w:r[^>]*>'), '')
        .replaceAll(RegExp(r'<w:t[^>]*>'), '')
        .replaceAll(RegExp(r'</w:t>'), '')
        .replaceAll(RegExp(r'</w:r>'), '')
        .replaceAll(RegExp(r'</w:p>'), '')
        .replaceAll(RegExp(r'<[^>]+>'), '')
        .replaceAll(RegExp(r'\n{3,}'), '\n\n')
        .trim();
  }
}

/// Internal parsed document container.
class _ParsedDocument {
  final String text;
  final List<DocumentPage> pages;

  const _ParsedDocument({required this.text, required this.pages});
}
