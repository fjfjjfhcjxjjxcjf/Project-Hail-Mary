import 'package:logger/logger.dart';
import '../entities/document_block.dart';

/// OCR Region Editor.
/// Allows users to move, resize, merge, split, and rotate OCR boxes.
class OcrRegionEditor {
  final Logger _logger = Logger(printer: PrettyPrinter(methodCount: 0));

  /// Move a block's bounding box.
  DocumentBlock moveRegion(DocumentBlock block, double dx, double dy) {
    if (block.boundingBox == null) return block;

    final old = block.boundingBox!;
    return block.copyWith(
      boundingBox: BoundingBox(
        x: old.x + dx,
        y: old.y + dy,
        width: old.width,
        height: old.height,
        pageWidth: old.pageWidth,
        pageHeight: old.pageHeight,
      ),
    );
  }

  /// Resize a block's bounding box.
  DocumentBlock resizeRegion(DocumentBlock block, double newWidth, double newHeight) {
    if (block.boundingBox == null) return block;

    final old = block.boundingBox!;
    return block.copyWith(
      boundingBox: BoundingBox(
        x: old.x,
        y: old.y,
        width: newWidth,
        height: newHeight,
        pageWidth: old.pageWidth,
        pageHeight: old.pageHeight,
      ),
    );
  }

  /// Merge two blocks into one.
  DocumentBlock mergeRegions(DocumentBlock primary, DocumentBlock secondary) {
    if (primary.boundingBox == null || secondary.boundingBox == null) return primary;

    final pBox = primary.boundingBox!;
    final sBox = secondary.boundingBox!;

    // Calculate bounding box that contains both
    final minX = pBox.x < sBox.x ? pBox.x : sBox.x;
    final minY = pBox.y < sBox.y ? pBox.y : sBox.y;
    final maxX1 = pBox.x + pBox.width;
    final maxX2 = sBox.x + sBox.width;
    final maxY1 = pBox.y + pBox.height;
    final maxY2 = sBox.y + sBox.height;
    final maxX = maxX1 > maxX2 ? maxX1 : maxX2;
    final maxY = maxY1 > maxY2 ? maxY1 : maxY2;

    return primary.copyWith(
      text: '${primary.text}\n${secondary.text}',
      originalText: '${primary.originalText}\n${secondary.originalText}',
      boundingBox: BoundingBox(
        x: minX,
        y: minY,
        width: maxX - minX,
        height: maxY - minY,
        pageWidth: pBox.pageWidth,
        pageHeight: pBox.pageHeight,
      ),
    );
  }

  /// Split a block's text into two blocks at a given index.
  List<DocumentBlock> splitRegion(DocumentBlock block, int splitIndex) {
    if (block.boundingBox == null) return [block];

    final text1 = block.text.substring(0, splitIndex.clamp(0, block.text.length));
    final text2 = block.text.substring(splitIndex.clamp(0, block.text.length));

    final box = block.boundingBox!;
    final midY = box.y + box.height / 2;

    final block1 = block.copyWith(
      text: text1,
      boundingBox: BoundingBox(
        x: box.x,
        y: box.y,
        width: box.width,
        height: box.height / 2,
        pageWidth: box.pageWidth,
        pageHeight: box.pageHeight,
      ),
    );

    final block2 = block.copyWith(
      id: '${block.id}-split',
      text: text2,
      boundingBox: BoundingBox(
        x: box.x,
        y: midY,
        width: box.width,
        height: box.height / 2,
        pageWidth: box.pageWidth,
        pageHeight: box.pageHeight,
      ),
    );

    return [block1, block2];
  }

  /// Rotate a block's bounding box 90 degrees.
  DocumentBlock rotateRegion(DocumentBlock block) {
    if (block.boundingBox == null) return block;

    final old = block.boundingBox!;
    return block.copyWith(
      boundingBox: BoundingBox(
        x: old.x,
        y: old.y,
        width: old.height,
        height: old.width,
        pageWidth: old.pageWidth,
        pageHeight: old.pageHeight,
      ),
    );
  }

  /// Auto-detect and merge overlapping blocks.
  List<DocumentBlock> autoMergeOverlapping(List<DocumentBlock> blocks, {double threshold = 0.5}) {
    final result = List<DocumentBlock>.from(blocks);
    bool merged = true;

    while (merged) {
      merged = false;
      for (int i = 0; i < result.length; i++) {
        for (int j = i + 1; j < result.length; j++) {
          if (result[i].boundingBox == null || result[j].boundingBox == null) continue;

          final overlap = _calculateOverlap(result[i].boundingBox!, result[j].boundingBox!);
          if (overlap > threshold) {
            final mergedBlock = mergeRegions(result[i], result[j]);
            result.removeAt(j);
            result.removeAt(i);
            result.add(mergedBlock);
            merged = true;
            break;
          }
        }
        if (merged) break;
      }
    }

    return result;
  }

  double _calculateOverlap(BoundingBox a, BoundingBox b) {
    final x1 = a.x > b.x ? a.x : b.x;
    final y1 = a.y > b.y ? a.y : b.y;
    final x2 = (a.x + a.width) < (b.x + b.width) ? (a.x + a.width) : (b.x + b.width);
    final y2 = (a.y + a.height) < (b.y + b.height) ? (a.y + a.height) : (b.y + b.height);
    if (x2 <= x1 || y2 <= y1) return 0;
    final intersection = (x2 - x1) * (y2 - y1);
    final areaA = a.width * a.height;
    final areaB = b.width * b.height;
    final union = areaA + areaB - intersection;
    return union > 0 ? intersection / union : 0;
  }
}
