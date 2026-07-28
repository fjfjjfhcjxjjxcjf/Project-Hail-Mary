import 'dart:io';
import '../../domain/entities/document_content.dart';
import '../../domain/entities/document_parser.dart';

/// Parser for plain text files (.txt, .md).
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

      final content = await file.readAsString();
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

      // Split into pages by double newline
      final paragraphs = content
          .split(RegExp(r'\n\n+'))
          .where((p) => p.trim().isNotEmpty)
          .toList();

      final pageContents = <DocumentPage>[];
      for (var i = 0; i < paragraphs.length; i++) {
        pageContents.add(DocumentPage(
          pageNumber: i + 1,
          text: paragraphs[i].trim(),
        ));
      }

      final fileSize = await file.length();
      final baseName = filePath.split('/').last;

      sw.stop();
      return ParserResult.success(
        content: DocumentContent(
          extractedText: content.trim(),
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
