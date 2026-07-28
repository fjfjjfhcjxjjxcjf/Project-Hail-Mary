import 'dart:io';
import '../entities/document_content.dart';
import '../entities/document_parser.dart';

/// Parser for plain text files (.txt, .md).
class TxtParser extends DocumentParser {
  @override
  String get name => 'TXT/MD Parser';

  @override
  List<String> get supportedExtensions => ['txt', 'md', 'markdown', 'text'];

  @override
  Future<ImportResult> parse(String filePath) async {
    try {
      final file = File(filePath);
      if (!await file.exists()) {
        return const ImportResult.failure(ImportError(
          type: ImportErrorType.fileNotFound,
          message: 'File not found',
        ));
      }

      final content = await file.readAsString();
      if (content.trim().isEmpty) {
        return const ImportResult.failure(ImportError(
          type: ImportErrorType.fileEmpty,
          message: 'File is empty',
        ));
      }

      // Split into pages by double newline (rough page simulation)
      final pages = content
          .split(RegExp(r'\n\n+'))
          .where((p) => p.trim().isNotEmpty)
          .toList();

      final pageContents = <DocumentPageContent>[];
      for (var i = 0; i < pages.length; i++) {
        pageContents.add(DocumentPageContent(
          pageNumber: i + 1,
          text: pages[i].trim(),
        ));
      }

      return ImportResult.success(DocumentContent(
        extractedText: content.trim(),
        pages: pageContents,
        metadata: {
          'parser': name,
          'encoding': 'utf-8',
        },
        fileName: filePath.split('/').last,
        fileExtension: filePath.split('.').last.toLowerCase(),
      ));
    } on FileSystemException catch (e) {
      return ImportResult.failure(ImportError(
        type: ImportErrorType.parsingFailed,
        message: 'Failed to read file: ${e.message}',
        details: e.osError?.message,
        filePath: filePath,
      ));
    } catch (e) {
      return ImportResult.failure(ImportError(
        type: ImportErrorType.unknown,
        message: 'Unexpected error: $e',
        filePath: filePath,
      ));
    }
  }
}
