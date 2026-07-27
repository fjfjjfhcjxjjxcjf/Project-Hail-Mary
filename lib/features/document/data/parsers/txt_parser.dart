import 'dart:io';
import 'package:uuid/uuid.dart';
import '../../domain/entities/document_block.dart';
import '../../domain/entities/document_page.dart';
import '../../domain/entities/document_analysis.dart';
import 'document_parser.dart';

class TxtParser implements DocumentParser {
  static const _uuid = Uuid();
  
  @override
  SupportedFormat get format => SupportedFormat.txt;
  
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
    final paragraphs = content.split(RegExp(r'

+'));
    
    for (final paragraph in paragraphs) {
      final trimmed = paragraph.trim();
      if (trimmed.isEmpty) continue;
      
      // Detect if it's a title (short, no period, capitalized)
      final isTitle = trimmed.length < 80 && !trimmed.contains('.') && !trimmed.contains('
');
      
      blocks.add(DocumentBlock(
        id: _uuid.v4(),
        type: isTitle ? BlockType.title : BlockType.paragraph,
        role: isTitle ? BlockRole.heading : BlockRole.text,
        text: trimmed,
        originalText: trimmed,
        confidence: ConfidenceLevel.high,
        readingOrder: readingOrder++,
        pageNumber: 0,
        sourceFormat: SupportedFormat.txt,
      ));
    }
    
    final page = DocumentPage(
      id: _uuid.v4(),
      pageNumber: 0,
      width: 595, // A4 width in points
      height: 842, // A4 height in points
      blocks: blocks,
    );
    
    return DocumentAnalysis(
      id: _uuid.v4(),
      documentName: filePath.split('/').last,
      sourceFormat: SupportedFormat.txt,
      sourceLanguage: sourceLanguage,
      targetLanguage: targetLanguage,
      pages: [page],
      totalBlocks: blocks.length,
      totalImages: 0,
      status: AnalysisStatus.completed,
      progress: 1.0,
      createdAt: DateTime.now(),
      completedAt: DateTime.now(),
    );
  }
}
