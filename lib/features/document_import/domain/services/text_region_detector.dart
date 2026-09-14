import '../entities/document_element.dart';
import 'pipeline_stages.dart';

/// Detected text region on a page.
class TextRegion {
  final int id;
  final BoundingBox bbox;
  final double confidence;
  final RegionType type;
  final bool isBalloon;
  final Polygon? polygon;

  const TextRegion({
    required this.id,
    required this.bbox,
    this.confidence = 1.0,
    this.type = RegionType.text,
    this.isBalloon = false,
    this.polygon,
  });
}

/// Type of text region.
enum RegionType {
  text, // Regular text paragraph
  header, // Page header
  footer, // Page footer
  caption, // Image caption
  sfx, // Sound effect (manga)
  title, // Title or section header
  list, // List item
  code, // Code block
  formula, // Mathematical formula
}

/// Stage: Text Region Detection
/// Detects text regions without performing OCR.
///
/// For digital PDFs: Extracts text positions from content stream
/// For scanned images: Uses edge detection + contour finding
/// For manga/comics: Detects speech balloons
///
/// Output: List of text regions with bounding boxes
class TextRegionDetectionStage extends PipelineStage {
  @override
  String get name => 'TextRegionDetection';

  @override
  Future<PageLayout> process(PageLayout page, PipelineContext context) async {
    final regions = _detectTextRegions(page, context);

    // Store regions in context for OCR stage
    context.setState('textRegions_${page.pageNumber}', regions);

    return page;
  }

  List<TextRegion> _detectTextRegions(
    PageLayout page,
    PipelineContext context,
  ) {
    final regions = <TextRegion>[];
    int regionId = 0;

    // For digital documents: Text blocks already have positions
    for (final textBlock in page.textBlocks) {
      regions.add(
        TextRegion(
          id: regionId++,
          bbox: BoundingBox(
            left: textBlock.x,
            top: textBlock.y,
            width: textBlock.width,
            height: textBlock.height,
          ),
          confidence: 1.0,
          type: _classifyRegion(textBlock),
          isBalloon: false,
        ),
      );
    }

    // For manga/comics: Detect balloon regions
    for (final balloon in page.balloonBlocks) {
      final bbox = BoundingBox(
        left: balloon.x,
        top: balloon.y,
        width: balloon.width,
        height: balloon.height,
      );

      // Create polygon from boundary if available
      Polygon? polygon;
      if (balloon.boundary.isNotEmpty) {
        polygon = Polygon(points: balloon.boundary);
      }

      regions.add(
        TextRegion(
          id: regionId++,
          bbox: bbox,
          confidence: 0.9,
          type: RegionType.sfx,
          isBalloon: true,
          polygon: polygon,
        ),
      );
    }

    // For scanned documents: Would need image processing
    // This is a placeholder for future implementation
    if (page.textBlocks.isEmpty && page.imageBlocks.isNotEmpty) {
      // Scanned document - regions would come from image analysis
      // For now, use image block positions as regions
      for (final imageBlock in page.imageBlocks) {
        regions.add(
          TextRegion(
            id: regionId++,
            bbox: BoundingBox(
              left: imageBlock.x,
              top: imageBlock.y,
              width: imageBlock.width,
              height: imageBlock.height,
            ),
            confidence: 0.5, // Lower confidence for scanned
            type: RegionType.text,
            isBalloon: false,
          ),
        );
      }
    }

    return regions;
  }

  RegionType _classifyRegion(TextBlock block) {
    // Classify based on label
    switch (block.label) {
      case DocItemLabel.title:
      case DocItemLabel.sectionHeader:
        return RegionType.title;
      case DocItemLabel.pageHeader:
        return RegionType.header;
      case DocItemLabel.pageFooter:
        return RegionType.footer;
      case DocItemLabel.caption:
        return RegionType.caption;
      case DocItemLabel.listItem:
        return RegionType.list;
      case DocItemLabel.code:
        return RegionType.code;
      case DocItemLabel.formula:
        return RegionType.formula;
      default:
        return RegionType.text;
    }
  }
}
