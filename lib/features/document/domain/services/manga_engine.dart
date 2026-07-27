import '../entities/document_block.dart';
import '../entities/document_page.dart';

/// Configuration for manga/comic processing.
class MangaConfig {
  final bool translateSfx;
  final bool keepOriginalSfx;
  final bool detectBubbles;
  final bool detectPanels;
  final bool handleWebtoon;
  final double bubbleDetectionThreshold;

  const MangaConfig({
    this.translateSfx = true,
    this.keepOriginalSfx = false,
    this.detectBubbles = true,
    this.detectPanels = true,
    this.handleWebtoon = false,
    this.bubbleDetectionThreshold = 0.5,
  });
}

/// Types of manga-specific regions.
enum MangaRegionType { speechBubble, narrationBox, sfx, panel, background, character }

/// A detected manga region.
class MangaRegion {
  final MangaRegionType type;
  final BoundingBox bounds;
  final String? detectedText;
  final double confidence;
  final List<BoundingBox> childRegions;

  const MangaRegion({
    required this.type,
    required this.bounds,
    this.detectedText,
    this.confidence = 1.0,
    this.childRegions = const [],
  });
}

/// Service for processing manga and comic pages.
class MangaEngine {
  final MangaConfig config;

  const MangaEngine({this.config = const MangaConfig()});

  /// Detect manga-specific regions on a page.
  List<MangaRegion> detectRegions(DocumentPage page) {
    final regions = <MangaRegion>[];

    for (final block in page.blocks) {
      if (block.boundingBox == null) continue;

      final region = _classifyBlock(block);
      if (region != null) regions.add(region);
    }

    return regions;
  }

  MangaRegion? _classifyBlock(DocumentBlock block) {
    if (block.boundingBox == null) return null;

    // Check if already classified
    if (block.type == BlockType.speechBubble) {
      return MangaRegion(
        type: MangaRegionType.speechBubble,
        bounds: block.boundingBox!,
        detectedText: block.text,
        confidence: block.confidence == ConfidenceLevel.high ? 1.0 : 0.8,
      );
    }

    if (block.type == BlockType.narrationBox) {
      return MangaRegion(
        type: MangaRegionType.narrationBox,
        bounds: block.boundingBox!,
        detectedText: block.text,
      );
    }

    if (block.type == BlockType.sfx) {
      return MangaRegion(
        type: MangaRegionType.sfx,
        bounds: block.boundingBox!,
        detectedText: block.text,
      );
    }

    // Auto-detect from metadata
    final regionType = block.metadata['mangaRegionType'];
    if (regionType != null) {
      final type = MangaRegionType.values.firstWhere(
        (t) => t.name == regionType,
        orElse: () => MangaRegionType.speechBubble,
      );
      return MangaRegion(
        type: type,
        bounds: block.boundingBox!,
        detectedText: block.text,
      );
    }

    return null;
  }

  /// Get appropriate action for SFX based on config.
  SfxAction getSfxAction() {
    if (config.keepOriginalSfx) return SfxAction.keep;
    if (config.translateSfx) return SfxAction.translate;
    return SfxAction.remove;
  }

  /// Sort regions by reading order (right-to-left for manga).
  List<MangaRegion> sortByReadingOrder(List<MangaRegion> regions) {
    final sorted = List<MangaRegion>.from(regions);
    sorted.sort((a, b) {
      // Manga reads right-to-left, top-to-bottom
      final ya = a.bounds.y;
      final yb = b.bounds.y;
      if ((ya - yb).abs() < 30) {
        return b.bounds.x.compareTo(a.bounds.x); // RTL
      }
      return ya.compareTo(yb);
    });
    return sorted;
  }
}

enum SfxAction { keep, translate, remove }
