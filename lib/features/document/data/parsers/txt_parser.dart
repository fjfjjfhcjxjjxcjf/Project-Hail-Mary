import 'dart:io';

import 'package:uuid/uuid.dart';

import '../../domain/entities/document_block.dart';
import '../../domain/entities/document_page.dart';
import '../../domain/entities/document_analysis.dart';
import 'document_parser.dart';

final _uuid = Uuid();

class TxtParser implements DocumentParser {
  @override
  SupportedFormat get format => SupportedFormat.plainText;

  @override
  List<String> get supportedExtensions => ['.txt'];

  @override
  String get name => 'Text File Parser';

  @override
  bool get isAvailable => true;

  @override
  bool canParse(String filePath) {
    final ext = filePath.substring(filePath.lastIndexOf('.')).toLowerCase();
    return supportedExtensions.contains(ext);
  }

  @override
  Future<DocumentAnalysis> parse({
    required String filePath,
    required String sourceLanguage,
    String targetLanguage = '',
  }) async {
    final file = File(filePath);
    final content = await file.readAsString();
    final blocks = <DocumentBlock>[];
    int readingOrder = 0;

    // Split by double newlines for paragraph detection
    final newlines = RegExp(r'\n\n+');
    final paragraphs = content.split(newlines);

    for (final paragraph in paragraphs) {
      final trimmed = paragraph.trim();
      if (trimmed.isEmpty) continue;

      // Detect if it's a title (short, no period, capitalized)
      final hasNewline = trimmed.contains('\n');
      final isTitle =
          trimmed.length < 80 && !trimmed.contains('.') && !hasNewline;

      blocks.add(
        DocumentBlock(
          id: _uuid.v4(),
          type: isTitle ? BlockType.title : BlockType.paragraph,
          role: isTitle ? BlockRole.heading : BlockRole.text,
          text: trimmed,
          originalText: trimmed,
          confidence: ConfidenceLevel.high,
          readingOrder: readingOrder++,
          pageNumber: 0,
          sourceFormat: 'txt',
        ),
      );
    }

    final page = DocumentPage(
      id: _uuid.v4(),
      pageNumber: 0,
      width: 595,
      height: 842,
      blocks: blocks,
    );

    return DocumentAnalysis(
      documentId: _uuid.v4(),
      filePath: filePath,
      format: SupportedFormat.plainText,
      analyzedAt: DateTime.now(),
      pages: [page],
    );
  }
}
