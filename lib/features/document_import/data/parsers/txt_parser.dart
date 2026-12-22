import 'dart:convert';
import 'dart:io';

import '../../domain/entities/document_content.dart';
import '../../domain/entities/document_element.dart';
import '../../domain/entities/document_parser.dart';
import '../../domain/entities/layout_parser.dart';

/// Decode raw file bytes as strict UTF-8 first, falling back to Latin-1 if non-UTF8.
String _decodeTextSafe(List<int> bytes) {
  var list = bytes;
  // Strip UTF-8 BOM if present
  if (list.length >= 3 && list[0] == 0xEF && list[1] == 0xBB && list[2] == 0xBF) {
    list = list.sublist(3);
  }
  try {
    return utf8.decode(list, allowMalformed: false);
  } on FormatException {
    return latin1.decode(list, allowInvalid: true);
  }
}

/// Parser for plain text & Markdown files (.txt, .md).
class TxtParser extends DocumentParser {
  @override
  String get name => 'TXT/MD Parser';

  @override
  List<String> get supportedExtensions => ['txt', 'md', 'markdown', 'text'];

  @override
  Future<ParserResult> parse(String filePath) async {
    final sw = Stopwatch()..start();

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

      final bytes = await file.readAsBytes();
      final content = _decodeTextSafe(bytes);
      if (content.trim().isEmpty) {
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

      // Normalize line endings and split paragraphs cleanly on blank lines
      final normalized = content.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
      final paragraphs = normalized
          .split(RegExp(r'\n\s*\n+'))
          .map((p) => p.trim())
          .where((p) => p.isNotEmpty)
          .toList();

      final pageContents = <DocumentPage>[];
      for (var i = 0; i < paragraphs.length; i++) {
        pageContents.add(
          DocumentPage(pageNumber: i + 1, text: paragraphs[i]),
        );
      }

      final fileSize = bytes.length;

      sw.stop();
      return ParserResult.success(
        content: DocumentContent(
          extractedText: normalized.trim(),
          pages: pageContents,
          metadata: DocumentMetadata(
            pageCount: pageContents.length,
            fileSizeBytes: fileSize,
            checksum: null,
            parserUsed: name,
            importedAt: DateTime.now(),
          ),
        ),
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
          type: ImportErrorType.unknown,
          message: 'Unexpected error: $e',
          filePath: filePath,
          parserName: name,
        ),
        parserName: name,
        elapsedTime: sw.elapsed,
      );
    }
  }
}

/// Layout-aware TXT & Markdown parser preserving paragraphs, headings, and page pagination.
class TxtLayoutParser implements LayoutParser {
  @override
  List<String> get supportedExtensions => ['.txt', '.md', '.markdown', '.text'];

  static const int _parasPerPage = 25;

  @override
  Future<DocumentLayout> parseLayout(String filePath) async {
    final file = File(filePath);
    if (!await file.exists()) {
      throw Exception('File does not exist: $filePath');
    }
    final bytes = await file.readAsBytes();
    final raw = _decodeTextSafe(bytes);
    if (raw.trim().isEmpty) {
      throw Exception('Text/Markdown file is empty');
    }

    final normalized = raw.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
    final paragraphs = normalized
        .split(RegExp(r'\n\s*\n+'))
        .map((p) => p.trim())
        .where((p) => p.isNotEmpty)
        .toList();

    final pages = <PageLayout>[];
    var elements = <DocumentElement>[];
    double currentY = 0;
    int readingOrder = 0;
    int pageNum = 1;

    final mdHeadingRegex = RegExp(r'^(#{1,6})\s+(.+)$');

    for (int i = 0; i < paragraphs.length; i++) {
      final p = paragraphs[i];
      final hMatch = mdHeadingRegex.firstMatch(p);
      final isHeading = hMatch != null;
      final level = hMatch != null ? hMatch.group(1)!.length : 0;
      final text = isHeading ? hMatch.group(2)!.trim() : p;
      if (text.isEmpty) continue;

      final label = isHeading
          ? (level == 1 ? DocItemLabel.title : DocItemLabel.sectionHeader)
          : DocItemLabel.text;
      final fontSize = isHeading ? (22.0 - (level * 1.5)).clamp(14.0, 22.0) : 12.0;

      elements.add(
        DocumentElement.textBlock(
          text: isHeading ? '${hMatch.group(1)!} $text' : text,
          orig: p,
          x: 0,
          y: currentY,
          width: 480,
          height: isHeading ? 30 : 22,
          fontSize: fontSize,
          fontWeight: isHeading ? 'bold' : 'normal',
          label: label,
          selfRef: '#/p$pageNum/t${elements.length}',
          readingOrder: readingOrder++,
        ),
      );
      currentY += isHeading ? 36 : 26;

      if (elements.length >= _parasPerPage) {
        pages.add(
          PageLayout(
            pageNumber: pageNum++,
            elements: elements,
            pageWidth: 612,
            pageHeight: 792,
          ),
        );
        elements = <DocumentElement>[];
        currentY = 0;
      }
    }

    if (elements.isNotEmpty || pages.isEmpty) {
      pages.add(
        PageLayout(
          pageNumber: pageNum,
          elements: elements,
          pageWidth: 612,
          pageHeight: 792,
        ),
      );
    }

    final ext = filePath.toLowerCase().split('.').last;
    final baseName = filePath.split(Platform.pathSeparator).last;
    final title = baseName.replaceAll(RegExp(r'\.[^.]+$'), '');

    return DocumentLayout(
      pages: pages,
      title: title,
      sourceFormat: ext,
      totalPages: pages.length,
    );
  }
}
