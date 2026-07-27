import 'dart:io';
import 'package:logger/logger.dart';
import '../entities/document_block.dart';
import '../entities/document_page.dart';
import '../entities/document_analysis.dart';
import '../../data/parsers/document_parser.dart';
import '../../data/parsers/parser_registry.dart';
import 'reading_order_service.dart';

/// Orchestrates the full document analysis pipeline.
/// This is the main entry point for analyzing any document.
class DocumentAnalysisService {
  final ParserRegistry _parserRegistry;
  final ReadingOrderService _readingOrderService;
  final Logger _logger = Logger(printer: PrettyPrinter(methodCount: 0));
  
  DocumentAnalysisService({
    ParserRegistry? parserRegistry,
    ReadingOrderService? readingOrderService,
  }) : _parserRegistry = parserRegistry ?? ParserRegistry.createDefault(),
       _readingOrderService = readingOrderService ?? ReadingOrderService();
  
  /// Analyze a document file.
  /// Returns a complete DocumentAnalysis with all blocks extracted.
  Future<DocumentAnalysis> analyzeDocument({
    required String filePath,
    required String sourceLanguage,
    String targetLanguage = '',
    void Function(double progress, String status)? onProgress,
  }) async {
    _logger.i('Analyzing document: $filePath');
    onProgress?.call(0.0, 'Detecting format...');
    
    // 1. Find the right parser
    final parser = _parserRegistry.getParserForFile(filePath);
    if (parser == null) {
      throw UnsupportedError(
        'No parser available for file: $filePath',
      );
    }
    
    _logger.i('Using parser: ${parser.name}');
    onProgress?.call(0.1, 'Parsing ${parser.name}...');
    
    // 2. Parse the document
    final analysis = await parser.parse(
      filePath: filePath,
      sourceLanguage: sourceLanguage,
      targetLanguage: targetLanguage,
    );
    
    onProgress?.call(0.6, 'Detecting reading order...');
    
    // 3. Detect reading order for each page
    final updatedPages = <DocumentPage>[];
    for (final page in analysis.pages) {
      final direction = _readingOrderService.detectDirection(page.blocks);
      final orderedBlocks = _readingOrderService.detectReadingOrder(
        page.blocks,
        direction: direction,
      );
      updatedPages.add(page.copyWith(blocks: orderedBlocks));
    }
    
    onProgress?.call(0.9, 'Finalizing analysis...');
    
    // 4. Return updated analysis
    final result = analysis.copyWith(pages: updatedPages);
    
    _logger.i('Analysis complete: ${result.totalBlocks} blocks, ' 
        '${result.totalImages} images, ${result.pages.length} pages');
    onProgress?.call(1.0, 'Analysis complete');
    
    return result;
  }
  
  /// Get supported formats
  List<SupportedFormat> get supportedFormats {
    return SupportedFormat.values.where((f) => f != SupportedFormat.unknown).toList();
  }
  
  /// Check if a file can be analyzed
  bool canAnalyze(String filePath) {
    return _parserRegistry.getParserForFile(filePath) != null;
  }
}
