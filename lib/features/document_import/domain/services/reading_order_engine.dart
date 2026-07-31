import '../entities/document_element.dart';
import 'pipeline_stages.dart';
import 'page_analyzer.dart';

/// Reading order result for a page.
class ReadingOrderResult {
  final List<int> orderedBlockIds; // IDs in reading order
  final LayoutType layoutType;
  final ReadingDirection direction;
  
  const ReadingOrderResult({
    required this.orderedBlockIds,
    required this.layoutType,
    required this.direction,
  });
}

/// Stage: Reading Order Detection
/// Determines the correct reading order for complex layouts.
/// 
/// Algorithms:
/// 1. Simple: Top-to-bottom, left-to-right (LTR) or right-to-left (RTL)
/// 2. Column detection: Detect multi-column layouts
/// 3. Comic/Manga: Panel-by-panel, right-to-left
/// 4. Mixed: Text + images interleaved correctly
class ReadingOrderStage extends PipelineStage {
  final String direction;
  
  ReadingOrderStage({this.direction = 'ltr'});
  
  @override
  String get name => 'ReadingOrder';
  
  @override
  Future<PageLayout> process(PageLayout page, PipelineContext context) async {
    // Get layout analysis from previous stage
    final layoutType = context.getState<LayoutType>('layoutType') ?? LayoutType.singleColumn;
    final readingDirection = context.getState<ReadingDirection>('readingDirection') ?? ReadingDirection.ltr;
    
    // Calculate reading order
    final result = _calculateReadingOrder(page, layoutType, readingDirection);
    
    // Store result in context
    context.setState('readingOrder_${page.pageNumber}', result);
    
    // Reorder elements based on reading order
    final reorderedElements = _reorderElements(page.elements, result);
    
    return PageLayout(
      pageNumber: page.pageNumber,
      elements: reorderedElements,
      pageWidth: page.pageWidth,
      pageHeight: page.pageHeight,
    );
  }
  
  ReadingOrderResult _calculateReadingOrder(
    PageLayout page,
    LayoutType layoutType,
    ReadingDirection direction,
  ) {
    switch (layoutType) {
      case LayoutType.comic:
        return _comicReadingOrder(page, direction);
      case LayoutType.multiColumn:
        return _multiColumnReadingOrder(page, direction);
      case LayoutType.mixed:
        return _mixedReadingOrder(page, direction);
      case LayoutType.table:
        return _tableReadingOrder(page, direction);
      default:
        return _simpleReadingOrder(page, direction);
    }
  }
  
  ReadingOrderResult _simpleReadingOrder(PageLayout page, ReadingDirection direction) {
    final elements = List<DocumentElement>.from(page.elements);
    
    // Sort by position
    if (direction == ReadingDirection.rtl) {
      elements.sort((a, b) {
        final yDiff = a.y - b.y;
        if (yDiff.abs() > 5) return yDiff > 0 ? 1 : -1;
        return (b.x - a.x).toInt(); // RTL: right to left
      });
    } else {
      elements.sort((a, b) {
        final yDiff = a.y - b.y;
        if (yDiff.abs() > 5) return yDiff > 0 ? 1 : -1;
        return (a.x - b.x).toInt(); // LTR: left to right
      });
    }
    
    final ids = elements.map((e) => e.readingOrder).toList();
    
    return ReadingOrderResult(
      orderedBlockIds: ids,
      layoutType: LayoutType.singleColumn,
      direction: direction,
    );
  }
  
  ReadingOrderResult _multiColumnReadingOrder(PageLayout page, ReadingDirection direction) {
    final elements = List<DocumentElement>.from(page.elements);
    
    // Detect columns
    final columns = _detectColumns(elements, page.pageWidth);
    
    // Sort elements within each column
    final orderedIds = <int>[];
    
    for (final column in columns) {
      final columnElements = column.toList();
      
      if (direction == ReadingDirection.rtl) {
        columnElements.sort((a, b) => a.y.compareTo(b.y));
      } else {
        columnElements.sort((a, b) => a.y.compareTo(b.y));
      }
      
      orderedIds.addAll(columnElements.map((e) => e.readingOrder));
    }
    
    return ReadingOrderResult(
      orderedBlockIds: orderedIds,
      layoutType: LayoutType.multiColumn,
      direction: direction,
    );
  }
  
  ReadingOrderResult _comicReadingOrder(PageLayout page, ReadingDirection direction) {
    final elements = List<DocumentElement>.from(page.elements);
    
    // For manga: panels are read right-to-left, top-to-bottom
    // First, sort by vertical position
    elements.sort((a, b) => a.y.compareTo(b.y));
    
    // Then sort panels within same row by x position (RTL for manga)
    final rows = _groupIntoRows(elements);
    final orderedIds = <int>[];
    
    for (final row in rows) {
      final rowElements = row.toList();
      
      if (direction == ReadingDirection.rtl) {
        rowElements.sort((a, b) => b.x.compareTo(a.x)); // RTL
      } else {
        rowElements.sort((a, b) => a.x.compareTo(b.x)); // LTR
      }
      
      orderedIds.addAll(rowElements.map((e) => e.readingOrder));
    }
    
    return ReadingOrderResult(
      orderedBlockIds: orderedIds,
      layoutType: LayoutType.comic,
      direction: direction,
    );
  }
  
  ReadingOrderResult _mixedReadingOrder(PageLayout page, ReadingDirection direction) {
    final elements = List<DocumentElement>.from(page.elements);
    
    // Sort by vertical position first
    elements.sort((a, b) => a.y.compareTo(b.y));
    
    // Group into rows based on vertical proximity
    final rows = _groupIntoRows(elements);
    final orderedIds = <int>[];
    
    for (final row in rows) {
      final rowElements = row.toList();
      
      // Within a row, sort by type: text first, then images
      rowElements.sort((a, b) {
        final aIsText = a is TextBlock;
        final bIsText = b is TextBlock;
        
        if (aIsText && !bIsText) return -1;
        if (!aIsText && bIsText) return 1;
        
        // Same type, sort by position
        if (direction == ReadingDirection.rtl) {
          return b.x.compareTo(a.x);
        }
        return a.x.compareTo(b.x);
      });
      
      orderedIds.addAll(rowElements.map((e) => e.readingOrder));
    }
    
    return ReadingOrderResult(
      orderedBlockIds: orderedIds,
      layoutType: LayoutType.mixed,
      direction: direction,
    );
  }
  
  ReadingOrderResult _tableReadingOrder(PageLayout page, ReadingDirection direction) {
    // Tables are read row by row
    final elements = List<DocumentElement>.from(page.elements);
    elements.sort((a, b) {
      final yDiff = a.y - b.y;
      if (yDiff.abs() > 5) return yDiff > 0 ? 1 : -1;
      return (a.x - b.x).toInt();
    });
    
    final ids = elements.map((e) => e.readingOrder).toList();
    
    return ReadingOrderResult(
      orderedBlockIds: ids,
      layoutType: LayoutType.table,
      direction: direction,
    );
  }
  
  List<List<DocumentElement>> _detectColumns(List<DocumentElement> elements, double pageWidth) {
    if (elements.isEmpty) return [];
    
    // Simple column detection: group by x position
    final columns = <List<DocumentElement>>[];
    final sorted = List<DocumentElement>.from(elements);
    sorted.sort((a, b) => a.x.compareTo(b.x));
    
    double lastX = -1000;
    List<DocumentElement>? currentColumn;
    
    for (final element in sorted) {
      if (currentColumn == null || (element.x - lastX).abs() > pageWidth * 0.2) {
        currentColumn = [element];
        columns.add(currentColumn);
      } else {
        currentColumn.add(element);
      }
      lastX = element.x;
    }
    
    return columns;
  }
  
  List<List<DocumentElement>> _groupIntoRows(List<DocumentElement> elements) {
    if (elements.isEmpty) return [];
    
    final rows = <List<DocumentElement>>[];
    final sorted = List<DocumentElement>.from(elements);
    sorted.sort((a, b) => a.y.compareTo(b.y));
    
    double lastY = -1000;
    List<DocumentElement>? currentRow;
    
    for (final element in sorted) {
      if (currentRow == null || (element.y - lastY).abs() > 20) {
        currentRow = [element];
        rows.add(currentRow);
      } else {
        currentRow.add(element);
      }
      lastY = element.y;
    }
    
    return rows;
  }
  
  List<DocumentElement> _reorderElements(List<DocumentElement> elements, ReadingOrderResult result) {
    final elementMap = <int, DocumentElement>{};
    for (final element in elements) {
      elementMap[element.readingOrder] = element;
    }
    
    final reordered = <DocumentElement>[];
    int newOrder = 0;
    
    for (final oldOrder in result.orderedBlockIds) {
      final element = elementMap[oldOrder];
      if (element != null) {
        // Update reading order
        if (element is TextBlock) {
          reordered.add(DocumentElement.textBlock(
            text: element.text,
            orig: element.orig,
            x: element.x,
            y: element.y,
            width: element.width,
            height: element.height,
            fontSize: element.fontSize,
            fontWeight: element.fontWeight,
            fontStyle: element.fontStyle,
            fontFamily: element.fontFamily,
            color: element.color,
            language: element.language,
            label: element.label,
            contentLayer: element.contentLayer,
            selfRef: element.selfRef,
            readingOrder: newOrder++,
          ));
        } else {
          // For other element types, keep as-is but update reading order
          reordered.add(element);
        }
      }
    }
    
    // Add any elements not in the reading order
    for (final element in elements) {
      if (!result.orderedBlockIds.contains(element.readingOrder)) {
        reordered.add(element);
      }
    }
    
    return reordered;
  }
}
