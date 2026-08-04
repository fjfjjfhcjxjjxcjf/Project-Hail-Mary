import '../entities/document_block.dart';

/// Panel detection for manga/comic reconstruction (Vol X).
class PanelDetector {
  /// Detect panels in a manga page.
  /// [page] is the DocumentPage to analyze.
  /// Returns a list of detected panels with metadata.
  List<Panel> detectPanels(DocumentPage page) {
    // TODO: Implement panel detection algorithm:
    // - Border detection (manga borders, white spaces)
    // - Composition analysis (scene changes)
    // - Support for rectangular, borderless, full-page panels
    // - Irregular layout handling
    return [];
  }
}

/// A detected manga panel.
class Panel {
  final int id;
  final BoundingBox bounds;
  final PanelShape shape;
  final ReadingDirection direction;
  final List<DocumentBlock> blocks; // blocks contained in panel
  final List<String> characters; // character names in panel
  final List<TextRegion> textRegions; // text regions in panel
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
  rightToLeftTopToBottom, // Japanese style
  leftToRightTopToBottom, // Western style
}
