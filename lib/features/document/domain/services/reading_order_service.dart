import '../entities/document_block.dart';
import '../entities/document_page.dart';
import '../entities/document_analysis.dart';

/// Service for detecting and managing reading order of document blocks.
class ReadingOrderService {
  /// Detect reading order for all blocks on a page.
  /// Uses position-based sorting with heuristic adjustments.
  List<DocumentBlock> detectReadingOrder(List<DocumentBlock> blocks, {
    required ReadingDirection direction,
  }) {
    if (blocks.isEmpty) return [];
    
    final sorted = List<DocumentBlock>.from(blocks);
    
    switch (direction) {
      case ReadingDirection.ltr:
        sorted.sort(_compareLtr);
        break;
      case ReadingDirection.rtl:
        sorted.sort(_compareRtl);
        break;
      case ReadingDirection.vertical:
        sorted.sort(_compareVertical);
        break;
      case ReadingDirection.auto:
        sorted.sort(_compareAuto);
        break;
    }
    
    // Reassign reading order indices
    return sorted.asMap().entries.map((entry) {
      return entry.value.copyWith(readingOrder: entry.key);
    }).toList();
  }
  
  /// LTR: top-to-bottom, left-to-right
  int _compareLtr(DocumentBlock a, DocumentBlock b) {
    if (a.boundingBox == null || b.boundingBox == null) return 0;
    final ya = a.boundingBox!.y;
    final yb = b.boundingBox!.y;
    // Group blocks on similar vertical positions (within 10% of page height)
    if ((ya - yb).abs() < 50) {
      return a.boundingBox!.x.compareTo(b.boundingBox!.x);
    }
    return ya.compareTo(yb);
  }
  
  /// RTL: top-to-bottom, right-to-left
  int _compareRtl(DocumentBlock a, DocumentBlock b) {
    if (a.boundingBox == null || b.boundingBox == null) return 0;
    final ya = a.boundingBox!.y;
    final yb = b.boundingBox!.y;
    if ((ya - yb).abs() < 50) {
      return b.boundingBox!.x.compareTo(a.boundingBox!.x);
    }
    return ya.compareTo(yb);
  }
  
  /// Vertical: right-to-left, top-to-bottom (Japanese/Chinese)
  int _compareVertical(DocumentBlock a, DocumentBlock b) {
    if (a.boundingBox == null || b.boundingBox == null) return 0;
    final xa = a.boundingBox!.x;
    final xb = b.boundingBox!.x;
    if ((xa - xb).abs() < 50) {
      return a.boundingBox!.y.compareTo(b.boundingBox!.y);
    }
    return xb.compareTo(xa);
  }
  
  /// Auto-detect based on block content
  int _compareAuto(DocumentBlock a, DocumentBlock b) {
    return _compareLtr(a, b); // Default to LTR for auto
  }
  
  /// Detect the dominant reading direction for a page.
  ReadingDirection detectDirection(List<DocumentBlock> blocks) {
    // Simple heuristic: if most text blocks have RTL script, use RTL
    int rtlCount = 0;
    int ltrCount = 0;
    int verticalCount = 0;
    
    for (final block in blocks) {
      if (block.text.isEmpty) continue;
      final firstChar = block.text.runes.first;
      // Arabic, Persian, Hebrew range
      if ((firstChar >= 0x0600 && firstChar <= 0x06FF) ||
          (firstChar >= 0x0590 && firstChar <= 0x05FF)) {
        rtlCount++;
      }
      // CJK range
      else if ((firstChar >= 0x4E00 && firstChar <= 0x9FFF) ||
               (firstChar >= 0x3040 && firstChar <= 0x309F) ||
               (firstChar >= 0x30A0 && firstChar <= 0x30FF)) {
        verticalCount++;
      }
      // Latin
      else if (firstChar >= 0x0041 && firstChar <= 0x007A) {
        ltrCount++;
      }
    }
    
    if (rtlCount > ltrCount && rtlCount > verticalCount) return ReadingDirection.rtl;
    if (verticalCount > ltrCount) return ReadingDirection.vertical;
    return ReadingDirection.ltr;
  }
  
  /// Validate reading order has no gaps or duplicates.
  bool validateOrder(List<DocumentBlock> blocks) {
    final orders = blocks.map((b) => b.readingOrder).toSet();
    for (int i = 0; i < blocks.length; i++) {
      if (!orders.contains(i)) return false;
    }
    return orders.length == blocks.length;
  }
}
