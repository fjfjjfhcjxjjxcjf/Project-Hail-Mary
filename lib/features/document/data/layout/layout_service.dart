import 'package:logger/logger.dart';

import '../../domain/entities/document_block.dart';
import '../../domain/entities/document_page.dart';
import 'layout_detector.dart';
import 'heuristic_layout_detector.dart';

/// Service for detecting and managing document layout.
class LayoutService {
  final LayoutDetector _detector;
  final Logger _logger = Logger(printer: PrettyPrinter(methodCount: 0));

  LayoutService({LayoutDetector? detector})
    : _detector = detector ?? HeuristicLayoutDetector();

  /// Analyze page layout and classify blocks into regions.
  Future<DocumentPage> analyzeLayout(DocumentPage page) async {
    _logger.i('Analyzing layout for page ${page.pageNumber}');

    // Detect regions from image (if available)
    final regions = await _detector.detectRegions('');

    // Classify blocks into regions
    final classifiedBlocks = _detector.assignBlocksToRegions(
      page.blocks,
      regions,
    );

    _logger.i('Layout analysis: ${classifiedBlocks.length} blocks classified');
    return page.copyWith(blocks: classifiedBlocks);
  }

  /// Group blocks into logical content groups (paragraphs that belong together).
  List<List<DocumentBlock>> groupBlocks(List<DocumentBlock> blocks) {
    if (blocks.isEmpty) return [];

    final groups = <List<DocumentBlock>>[];
    List<DocumentBlock> currentGroup = [blocks.first];

    for (int i = 1; i < blocks.length; i++) {
      final prev = blocks[i - 1];
      final curr = blocks[i];

      // Check if blocks are close vertically and horizontally
      final sameColumn = curr.boundingBox != null && prev.boundingBox != null
          ? (curr.boundingBox!.x - prev.boundingBox!.x).abs() < 50
          : true;
      final closeVertically =
          curr.boundingBox != null && prev.boundingBox != null
          ? (curr.boundingBox!.y -
                        (prev.boundingBox!.y + prev.boundingBox!.height))
                    .abs() <
                30
          : true;

      if (sameColumn && closeVertically) {
        currentGroup.add(curr);
      } else {
        groups.add(currentGroup);
        currentGroup = [curr];
      }
    }
    groups.add(currentGroup);

    return groups;
  }

  /// Filter out non-text elements (watermarks, decorations, etc.).
  List<DocumentBlock> filterTextBlocks(List<DocumentBlock> blocks) {
    return blocks
        .where((b) => b.type != BlockType.unknown && b.text.trim().isNotEmpty)
        .toList();
  }
}
