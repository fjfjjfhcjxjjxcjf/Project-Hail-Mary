import '../entities/document_block.dart';
import '../../document_import/domain/entities/document_content.dart';
import '../../document_import/domain/services/text_region_detector.dart';

/// Panel detection for manga/comic reconstruction (Vol X).
class PanelDetector {
  /// Detect panels in a manga page.
  List<Panel> detectPanels(DocumentPage page) {
    return [];
  }
}

/// A detected manga panel.
class Panel {
  final int id;
  final BoundingBox bounds;
  final PanelShape shape;
  final ReadingDirection direction;
  final List<DocumentBlock> blocks;
  final List<String> characters;
  final List<TextRegion> textRegions;
  final String backgroundType;

  const Panel({
    required this.id,
    required this.bounds,
    required this.shape,
    required this.direction,
    required this.blocks,
    required this.characters,
    required this.textRegions,
    required this.backgroundType,
  });
}

enum PanelShape {
  rectangle,
  borderless,
  fullPage,
  spread,
  irregular,
}

enum ReadingDirection {
  rightToLeftTopToBottom,
  leftToRightTopToBottom,
}
