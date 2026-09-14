import '../../domain/entities/document_block.dart';
import '../../domain/entities/document_page.dart';

/// Types of layout regions detected on a page.
enum RegionType {
  textBox,
  speechBubble,
  imageRegion,
  margin,
  panel,
  table,
  column,
  header,
  footer,
  watermark,
  background,
}

/// A detected layout region with its type and bounding box.
class LayoutRegion {
  final RegionType type;
  final BoundingBox bounds;
  final double confidence;
  final Map<String, dynamic> attributes;

  const LayoutRegion({
    required this.type,
    required this.bounds,
    this.confidence = 1.0,
    this.attributes = const {},
  });
}

/// Abstract interface for layout detection.
abstract class LayoutDetector {
  String get name;
  bool get isAvailable;

  /// Detect layout regions on a page image.
  Future<List<LayoutRegion>> detectRegions(String imagePath);

  /// Assign blocks to detected regions.
  List<DocumentBlock> assignBlocksToRegions(
    List<DocumentBlock> blocks,
    List<LayoutRegion> regions,
  );
}
