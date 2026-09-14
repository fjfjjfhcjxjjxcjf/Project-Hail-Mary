import 'package:logger/logger.dart';

import '../../domain/entities/document_block.dart';
import 'layout_detector.dart';

/// Heuristic layout detector that uses spatial analysis to classify regions.
/// Works without ML models by analyzing text block positions and sizes.
class HeuristicLayoutDetector implements LayoutDetector {
  // Logger available for debugging

  @override
  String get name => 'Heuristic Layout Detector';

  @override
  bool get isAvailable => true;

  @override
  Future<List<LayoutRegion>> detectRegions(String imagePath) async {
    // Heuristic detector works on already-extracted blocks, not raw images.
    // Returns empty - use with assignBlocksToRegions after OCR.
    return [];
  }

  @override
  List<DocumentBlock> assignBlocksToRegions(
    List<DocumentBlock> blocks,
    List<LayoutRegion> regions,
  ) {
    if (regions.isEmpty) return _classifyByHeuristics(blocks);

    // Assign each block to the region it overlaps most with
    return blocks.map((block) {
      if (block.boundingBox == null) return block;

      LayoutRegion? bestRegion;
      double bestOverlap = 0;

      for (final region in regions) {
        final overlap = _calculateOverlap(block.boundingBox!, region.bounds);
        if (overlap > bestOverlap) {
          bestOverlap = overlap;
          bestRegion = region;
        }
      }

      if (bestRegion != null && bestOverlap > 0.3) {
        final metadata = Map<String, String>.from(block.metadata);
        metadata['regionType'] = bestRegion.type.name;
        return block.copyWith(metadata: metadata);
      }
      return block;
    }).toList();
  }

  /// Classify blocks using size and position heuristics.
  List<DocumentBlock> _classifyByHeuristics(List<DocumentBlock> blocks) {
    return blocks.map((block) {
      final text = block.text.trim();
      final metadata = Map<String, String>.from(block.metadata);

      // Detect speech bubbles: short text, isolated, possibly centered
      if (text.length < 50 && block.type == BlockType.speechBubble) {
        metadata['regionType'] = 'speechBubble';
        return block.copyWith(metadata: metadata);
      }

      // Detect captions: short text below/above images
      if (text.length < 100 &&
          (text.startsWith('Fig.') ||
              text.startsWith('Image') ||
              text.startsWith('Table'))) {
        metadata['regionType'] = 'caption';
        return block.copyWith(type: BlockType.caption, metadata: metadata);
      }

      // Detect headers/footers: small text at top/bottom of page
      if (block.boundingBox != null) {
        final yRatio =
            block.boundingBox!.y /
            (block.boundingBox!.pageHeight > 0
                ? block.boundingBox!.pageHeight
                : 842);
        if (yRatio < 0.05 || yRatio > 0.95) {
          if (text.length < 50) {
            metadata['regionType'] = yRatio < 0.05 ? 'header' : 'footer';
            return block.copyWith(
              type: yRatio < 0.05 ? BlockType.header : BlockType.footer,
              metadata: metadata,
            );
          }
        }
      }

      metadata['regionType'] = 'textBox';
      return block.copyWith(metadata: metadata);
    }).toList();
  }

  /// Calculate overlap ratio between two bounding boxes (IoU).
  double _calculateOverlap(BoundingBox a, BoundingBox b) {
    final x1 = a.x > b.x ? a.x : b.x;
    final y1 = a.y > b.y ? a.y : b.y;
    final x2 = (a.x + a.width) < (b.x + b.width)
        ? (a.x + a.width)
        : (b.x + b.width);
    final y2 = (a.y + a.height) < (b.y + b.height)
        ? (a.y + a.height)
        : (b.y + b.height);

    if (x2 <= x1 || y2 <= y1) return 0;

    final intersection = (x2 - x1) * (y2 - y1);
    final areaA = a.width * a.height;
    final areaB = b.width * b.height;
    final union = areaA + areaB - intersection;

    return union > 0 ? intersection / union : 0;
  }
}
