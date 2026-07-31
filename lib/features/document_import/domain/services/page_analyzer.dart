import '../entities/document_element.dart';
import 'pipeline_stages.dart';

/// Analysis result for a page.
class PageAnalysis {
  final double width;
  final double height;
  final double dpi;
  final bool isScanned;
  final ReadingDirection direction;
  final double textDensity;
  final LayoutType layoutType;
  
  const PageAnalysis({
    required this.width,
    required this.height,
    this.dpi = 300.0,
    this.isScanned = false,
    this.direction = ReadingDirection.ltr,
    this.textDensity = 0.0,
    this.layoutType = LayoutType.singleColumn,
  });
}

/// Reading direction for text.
enum ReadingDirection {
  ltr,    // Left to right (English, French, etc.)
  rtl,    // Right to left (Arabic, Hebrew, etc.)
  vertical, // Top to bottom (Japanese vertical text)
}

/// Layout type of the page.
enum LayoutType {
  singleColumn,
  multiColumn,
  comic,       // Manga/comic with panels
  mixed,       // Text + images interleaved
  table,       // Table-dominated layout
}

/// Stage 1: Page Analyzer
/// Analyzes page properties before layout detection.
/// 
/// Detects:
/// - Page dimensions and DPI
/// - Color space
/// - Reading direction
/// - Text density
/// - Layout type (single-column, multi-column, comic, etc.)
class PageAnalyzerStage extends PipelineStage {
  @override
  String get name => 'PageAnalyzer';
  
  @override
  Future<PageLayout> process(PageLayout page, PipelineContext context) async {
    // Analyze page properties
    final analysis = _analyzePage(page);
    
    // Store analysis in context for later stages
    context.setState('pageAnalysis_${page.pageNumber}', analysis);
    context.setState('readingDirection', analysis.direction);
    context.setState('layoutType', analysis.layoutType);
    
    return page;
  }
  
  PageAnalysis _analyzePage(PageLayout page) {
    // Calculate text density
    double textArea = 0;
    double totalArea = page.pageWidth * page.pageHeight;
    
    for (final element in page.elements) {
      if (element is TextBlock) {
        textArea += element.width * element.height;
      }
    }
    
    final textDensity = totalArea > 0 ? (textArea / totalArea).toDouble() : 0.0;
    
    // Detect reading direction from text blocks
    final direction = _detectReadingDirection(page);
    
    // Detect layout type
    final layoutType = _detectLayoutType(page, textDensity);
    
    // Check if scanned (no text elements = likely scanned image)
    final isScanned = page.textBlocks.isEmpty && page.imageBlocks.isNotEmpty;
    
    return PageAnalysis(
      width: page.pageWidth,
      height: page.pageHeight,
      dpi: 300.0, // Default, should be extracted from PDF metadata
      isScanned: isScanned,
      direction: direction,
      textDensity: textDensity,
      layoutType: layoutType,
    );
  }
  
  ReadingDirection _detectReadingDirection(PageLayout page) {
    int rtlCount = 0;
    int ltrCount = 0;
    
    for (final textBlock in page.textBlocks) {
      final text = textBlock.text;
      
      // Check for RTL characters (Arabic, Hebrew, etc.)
      for (final char in text.runes) {
        if (char >= 0x0590 && char <= 0x05FF) rtlCount++; // Hebrew
        if (char >= 0x0600 && char <= 0x06FF) rtlCount++; // Arabic
        if (char >= 0xFB50 && char <= 0xFDFF) rtlCount++; // Arabic Presentation
        if (char >= 0xFE70 && char <= 0xFEFF) rtlCount++; // Arabic Supplement
        
        // Latin characters
        if ((char >= 0x0041 && char <= 0x005A) || // A-Z
            (char >= 0x0061 && char <= 0x007A)) { // a-z
          ltrCount++;
        }
      }
    }
    
    if (rtlCount > ltrCount * 2) return ReadingDirection.rtl;
    if (ltrCount > rtlCount * 2) return ReadingDirection.ltr;
    
    // Default to LTR
    return ReadingDirection.ltr;
  }
  
  LayoutType _detectLayoutType(PageLayout page, double textDensity) {
    // Check for comic/manga layout (has balloon blocks or many small images)
    if (page.balloonBlocks.isNotEmpty || page.panelBlocks.isNotEmpty) {
      return LayoutType.comic;
    }
    
    // Check for multi-column layout
    if (textDensity > 0.3) {
      // High text density might indicate multi-column
      final xPositions = page.textBlocks.map((t) => t.x).toList();
      if (xPositions.length > 1) {
        final minX = xPositions.reduce((a, b) => a < b ? a : b);
        final maxX = xPositions.reduce((a, b) => a > b ? a : b);
        final spread = (maxX - minX).toDouble();
        
        if (spread > page.pageWidth * 0.4) {
          return LayoutType.multiColumn;
        }
      }
    }
    
    // Check for table-dominated layout
    if (page.tableBlocks.length > 3) {
      return LayoutType.table;
    }
    
    // Check for mixed layout (text + images interleaved)
    final hasText = page.textBlocks.isNotEmpty;
    final hasImages = page.imageBlocks.isNotEmpty;
    if (hasText && hasImages) {
      // Check if images and text are interleaved
      final elements = List<DocumentElement>.from(page.elements);
      elements.sort((a, b) => a.y.compareTo(b.y));
      
      bool hasAlternation = false;
      for (int i = 1; i < elements.length; i++) {
        final prevIsText = elements[i - 1] is TextBlock;
        final currIsText = elements[i] is TextBlock;
        if (prevIsText != currIsText) {
          hasAlternation = true;
          break;
        }
      }
      
      if (hasAlternation) return LayoutType.mixed;
    }
    
    return LayoutType.singleColumn;
  }
}
