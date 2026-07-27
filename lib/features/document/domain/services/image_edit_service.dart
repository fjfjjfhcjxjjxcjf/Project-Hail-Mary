import '../entities/document_block.dart';
import '../entities/document_page.dart';

/// Configuration for image editing.
class ImageEditConfig {
  final bool eraseOriginalText;
  final bool preserveArtwork;
  final bool preserveOutlines;
  final bool preserveBubbleShapes;
  final double inpaintRadius;
  final int paddingPixels;

  const ImageEditConfig({
    this.eraseOriginalText = true,
    this.preserveArtwork = true,
    this.preserveOutlines = true,
    this.preserveBubbleShapes = true,
    this.inpaintRadius = 5,
    this.paddingPixels = 4,
  });
}

/// Represents a region to be edited on an image.
class ImageEditRegion {
  final BoundingBox bounds;
  final ImageEditAction action;
  final String? replacementText;

  const ImageEditRegion({
    required this.bounds,
    required this.action,
    this.replacementText,
  });
}

enum ImageEditAction { erase, inpaint, overlay, preserve }

/// Service for image reconstruction and text overlay.
class ImageEditService {
  final ImageEditConfig config;

  const ImageEditService({this.config = const ImageEditConfig()});

  /// Prepare edit regions from blocks for a page.
  List<ImageEditRegion> prepareEdits(DocumentPage page) {
    final regions = <ImageEditRegion>[];

    for (final block in page.blocks) {
      if (block.boundingBox == null) continue;
      if (block.text.trim().isEmpty) continue;

      if (config.eraseOriginalText) {
        regions.add(ImageEditRegion(
          bounds: block.boundingBox!,
          action: ImageEditAction.erase,
        ));
      }

      if (block.isTranslated && block.translatedText != null) {
        regions.add(ImageEditRegion(
          bounds: block.boundingBox!,
          action: ImageEditAction.overlay,
          replacementText: block.translatedText,
        ));
      }
    }

    return regions;
  }

  /// Get bounding box with padding for cleaner editing.
  BoundingBox getPaddedBounds(BoundingBox bounds) {
    return BoundingBox(
      x: (bounds.x - config.paddingPixels).clamp(0.0, bounds.pageWidth),
      y: (bounds.y - config.paddingPixels).clamp(0.0, bounds.pageHeight),
      width: bounds.width + config.paddingPixels * 2,
      height: bounds.height + config.paddingPixels * 2,
      pageWidth: bounds.pageWidth,
      pageHeight: bounds.pageHeight,
    );
  }
}
