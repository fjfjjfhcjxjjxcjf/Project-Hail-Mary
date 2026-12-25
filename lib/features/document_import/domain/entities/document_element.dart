import 'dart:typed_data';

import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:image/image.dart' as img;

part 'document_element.freezed.dart';

// ═══════════════════════════════════════════════════════════════════
// Core types inspired by Docling's architecture
// ═══════════════════════════════════════════════════════════════════

/// Bounding box with exact coordinates on a page.
class BoundingBox {
  final double left;
  final double top;
  final double width;
  final double height;

  const BoundingBox({
    required this.left,
    required this.top,
    required this.width,
    required this.height,
  });

  double get right => left + width;
  double get bottom => top + height;

  /// Check if this bbox overlaps with another.
  bool overlaps(BoundingBox other) =>
      left < other.right &&
      right > other.left &&
      top < other.bottom &&
      bottom > other.top;

  /// Check if point is inside bounding box.
  bool containsPoint(Point point) =>
      point.x >= left &&
      point.x <= right &&
      point.y >= top &&
      point.y <= bottom;

  /// Merge two bboxes into one that contains both.
  BoundingBox merge(BoundingBox other) => BoundingBox(
    left: left < other.left ? left : other.left,
    top: top < other.top ? top : other.top,
    width: (right > other.right ? right : other.right) - left,
    height: (bottom > other.bottom ? bottom : other.bottom) - top,
  );
}

/// Provenance: where this element came from (page, position, char span).
/// Every element should carry provenance for accurate translation mapping.
class ProvenanceItem {
  final int pageNo;
  final BoundingBox bbox;

  /// Character span in the original text: (start, end) inclusive.
  final (int, int)? charspan;

  const ProvenanceItem({
    required this.pageNo,
    required this.bbox,
    this.charspan,
  });
}

/// Content layer — where this element lives in the document hierarchy.
enum ContentLayer {
  body, // Main content
  furniture, // Headers, footers, page numbers
  notes, // Annotations, margin notes
}

/// Labels for different types of document elements.
/// Inspired by Docling's DocItemLabel.
enum DocItemLabel {
  text,
  paragraph,
  sectionHeader,
  title,
  subtitle,
  listItem,
  code,
  formula,
  caption,
  pageHeader,
  pageFooter,
  footnote,
  picture,
  table,
  checkbox,
  form,
  keyValueRegion,
  balloon,
  panel,
  effect,
  unknown,
}

/// Shape of a speech balloon (manga/comics).
enum BalloonShape { oval, rectangle, cloud, thought, shout, custom }

/// Type of visual effect (manga/comics).
enum EffectType {
  sfx, // Sound effect (BOOM, BAM)
  thought, // Thought bubble
  narration, // Narrator box
  emotion, // Emotional indicator (sweat, anger marks)
  action, // Action lines
}

/// Polygon with multiple vertices (for non-rectangular regions).
class Polygon {
  final List<Point> points;

  const Polygon({required this.points});

  /// Get bounding box that contains all points.
  BoundingBox get boundingBox {
    if (points.isEmpty)
      return const BoundingBox(left: 0, top: 0, width: 0, height: 0);
    double minX = points.first.x, maxX = points.first.x;
    double minY = points.first.y, maxY = points.first.y;
    for (final p in points) {
      if (p.x < minX) minX = p.x;
      if (p.x > maxX) maxX = p.x;
      if (p.y < minY) minY = p.y;
      if (p.y > maxY) maxY = p.y;
    }
    return BoundingBox(
      left: minX,
      top: minY,
      width: maxX - minX,
      height: maxY - minY,
    );
  }

  /// Check if point is inside polygon (ray casting algorithm).
  bool containsPoint(Point point) {
    bool inside = false;
    for (int i = 0, j = points.length - 1; i < points.length; j = i++) {
      if ((points[i].y > point.y) != (points[j].y > point.y) &&
          point.x <
              (points[j].x - points[i].x) *
                      (point.y - points[i].y) /
                      (points[j].y - points[i].y) +
                  points[i].x) {
        inside = !inside;
      }
    }
    return inside;
  }
}

/// A 2D point.
class Point {
  final double x;
  final double y;

  const Point({required this.x, required this.y});
}

// ═══════════════════════════════════════════════════════════════════
// Document Elements — the core data model
// ═══════════════════════════════════════════════════════════════════

/// Represents a single element on a page with its position and properties.
/// This is the core data model for layout-preserving translation.
@Freezed(makeCollectionsUnmodifiable: false)
class DocumentElement with _$DocumentElement {
  const DocumentElement._();

  const factory DocumentElement.textBlock({
    required String text,

    /// Original text (preserved during translation). If null, use [text].
    String? orig,
    @Default(0.0) double x,
    @Default(0.0) double y,
    @Default(0.0) double width,
    @Default(0.0) double height,
    @Default(12.0) double fontSize,
    @Default('normal') String fontWeight,
    @Default('normal') String fontStyle,
    @Default('serif') String fontFamily,
    @Default(0xFF000000) int color,
    @Default('') String language,
    @Default(DocItemLabel.text) DocItemLabel label,
    @Default(ContentLayer.body) ContentLayer contentLayer,

    /// Unique self-reference path (e.g., "#/body/texts/0").
    @Default('') String selfRef,

    /// Reading order index across all pages.
    @Default(0) int readingOrder,
  }) = TextBlock;

  const factory DocumentElement.imageBlock({
    required Uint8List imageBytes,
    @Default(0.0) double x,
    @Default(0.0) double y,
    @Default(0.0) double width,
    @Default(0.0) double height,
    @Default('image/png') String mimeType,
    @Default('') String altText,
    @Default(DocItemLabel.picture) DocItemLabel label,
    @Default(ContentLayer.body) ContentLayer contentLayer,
    @Default('') String selfRef,
    @Default(0) int readingOrder,
  }) = ImageBlock;

  const factory DocumentElement.tableBlock({
    required List<List<String>> rows,
    @Default(0.0) double x,
    @Default(0.0) double y,
    @Default(0.0) double width,
    @Default(0.0) double height,

    /// Cell-level positions: list of (row, col, bbox) for each cell.
    @Default([]) List<TableCellPosition> cellPositions,
    @Default(DocItemLabel.table) DocItemLabel label,
    @Default(ContentLayer.body) ContentLayer contentLayer,
    @Default('') String selfRef,
    @Default(0) int readingOrder,
  }) = TableBlock;

  /// Balloon/speech bubble (manga/comics).
  const factory DocumentElement.balloonBlock({
    required String text,
    String? orig,
    @Default(0.0) double x,
    @Default(0.0) double y,
    @Default(0.0) double width,
    @Default(0.0) double height,
    @Default(BalloonShape.oval) BalloonShape shape,
    @Default([]) List<Point> boundary, // Polygon vertices
    @Default(12.0) double fontSize,
    @Default('normal') String fontWeight,
    @Default('normal') String fontStyle,
    @Default('serif') String fontFamily,
    @Default(0xFF000000) int color,
    @Default('') String language,
    @Default(DocItemLabel.balloon) DocItemLabel label,
    @Default(ContentLayer.body) ContentLayer contentLayer,
    @Default('') String selfRef,
    @Default(0) int readingOrder,
    @Default('') String characterName, // Which character is speaking
  }) = BalloonBlock;

  /// Panel (comic/manga frame).
  const factory DocumentElement.panelBlock({
    @Default(0.0) double x,
    @Default(0.0) double y,
    @Default(0.0) double width,
    @Default(0.0) double height,
    @Default(0) int panelIndex, // Reading order within page
    @Default([]) List<DocumentElement> children, // Elements inside panel
    @Default(DocItemLabel.panel) DocItemLabel label,
    @Default(ContentLayer.body) ContentLayer contentLayer,
    @Default('') String selfRef,
    @Default(0) int readingOrder,
  }) = PanelBlock;

  /// Visual effect (sound effects, emotions, etc.).
  const factory DocumentElement.effectBlock({
    required String text,
    @Default(EffectType.sfx) EffectType effectType,
    @Default(0.0) double x,
    @Default(0.0) double y,
    @Default(0.0) double width,
    @Default(0.0) double height,
    @Default(12.0) double fontSize,
    @Default('bold') String fontWeight,
    @Default(0xFF000000) int color,
    @Default(DocItemLabel.effect) DocItemLabel label,
    @Default(ContentLayer.body) ContentLayer contentLayer,
    @Default('') String selfRef,
    @Default(0) int readingOrder,
  }) = EffectBlock;

  /// Get provenance for this element.
  ProvenanceItem? get provenance {
    final bbox = BoundingBox(left: x, top: y, width: width, height: height);
    return ProvenanceItem(pageNo: 0, bbox: bbox); // pageNo set by pipeline
  }

  /// Check if this element has been translated (has orig set).
  bool get isTranslated =>
      this is TextBlock && (this as TextBlock).orig != null;
}

/// Position of a table cell.
class TableCellPosition {
  final int row;
  final int col;
  final BoundingBox bbox;

  const TableCellPosition({
    required this.row,
    required this.col,
    required this.bbox,
  });
}

// ═══════════════════════════════════════════════════════════════════
// Page & Document Layout
// ═══════════════════════════════════════════════════════════════════

/// Represents a page layout with all its elements and their positions.
@Freezed(makeCollectionsUnmodifiable: false)
class PageLayout with _$PageLayout {
  const PageLayout._();
  const factory PageLayout({
    required int pageNumber,
    required List<DocumentElement> elements,
    @Default(612.0) double pageWidth,
    @Default(792.0) double pageHeight,
  }) = _PageLayout;

  /// Get text elements only.
  List<TextBlock> get textBlocks => elements.whereType<TextBlock>().toList();

  /// Get balloon elements only.
  List<BalloonBlock> get balloonBlocks =>
      elements.whereType<BalloonBlock>().toList();

  /// Get panel elements only.
  List<PanelBlock> get panelBlocks => elements.whereType<PanelBlock>().toList();

  /// Get effect elements only.
  List<EffectBlock> get effectBlocks =>
      elements.whereType<EffectBlock>().toList();

  /// Get image elements only.
  List<ImageBlock> get imageBlocks => elements.whereType<ImageBlock>().toList();

  /// Get table elements only.
  List<TableBlock> get tableBlocks => elements.whereType<TableBlock>().toList();

  /// Total element count.
  int get elementCount => elements.length;
}

/// Represents an extracted cover or inline image anchored to a specific paragraph index.
class ExtractedImage {
  final Uint8List bytes;
  final bool isCover;

  /// Zero-based global [TextBlock] index after which this image appeared (`-1` before first block / cover).
  final int afterBlockIndex;
  final String mimeType;
  final String name;
  final int width;
  final int height;

  const ExtractedImage({
    required this.bytes,
    this.isCover = false,
    this.afterBlockIndex = -1,
    this.mimeType = 'image/jpeg',
    this.name = '',
    this.width = 0,
    this.height = 0,
  });

  static final RegExp _junkImageNameRegex = RegExp(
    r'(fuente|logo|ex_libris|exlibris|watermark|bullet|separator|divider|dot|dropcap|icon|sigil)',
    caseSensitive: false,
  );

  /// Fast header-only dimension probe without full pixel decode when supported.
  static ({int width, int height}) probeDimensions(Uint8List bytes) {
    if (bytes.isEmpty) return const (width: 0, height: 0);
    try {
      final decoder = img.findDecoderForData(bytes);
      final info = decoder?.startDecode(bytes);
      if (info != null && info.width > 0 && info.height > 0) {
        return (width: info.width, height: info.height);
      }
      final decoded = img.decodeImage(bytes);
      if (decoded != null) {
        return (width: decoded.width, height: decoded.height);
      }
    } catch (_) {}
    return const (width: 0, height: 0);
  }

  /// Keeps genuine plates/figures (`width > 300 && height > 300` OR `byteLength >= 5120`)
  /// while filtering out tiny icons and publisher logos/watermarks.
  static bool isJunkImage(
    String name,
    int byteLength, {
    int width = 0,
    int height = 0,
  }) {
    if (name.trim().isNotEmpty &&
        _junkImageNameRegex.hasMatch(name.toLowerCase())) {
      return true;
    }
    if (width > 300 && height > 300) return false;
    return byteLength < 5120;
  }
}

/// Represents a full document layout containing multiple pages.
/// This is the top-level representation (equivalent to Docling's DoclingDocument).
@Freezed(makeCollectionsUnmodifiable: false)
class DocumentLayout with _$DocumentLayout {
  const DocumentLayout._();
  const factory DocumentLayout({
    required List<PageLayout> pages,
    @Default('') String title,
    @Default('') String author,
    @Default('ltr') String defaultDirection,
    @Default(0) int totalPages,
    @Default('') String sourceFormat,
    @Default(<ExtractedImage>[]) List<ExtractedImage> extractedImages,
  }) = _DocumentLayout;

  /// Returns the primary cover image if present.
  ExtractedImage? get coverImage {
    for (final img in extractedImages) {
      if (img.isCover &&
          !ExtractedImage.isJunkImage(
            img.name,
            img.bytes.length,
            width: img.width,
            height: img.height,
          )) {
        return img;
      }
    }
    return null;
  }

  /// Get all text blocks across all pages.
  List<TextBlock> get allTextBlocks =>
      pages.expand((p) => p.textBlocks).toList();

  /// Get all elements sorted by reading order.
  List<DocumentElement> get allElementsSorted {
    final all = pages.expand((p) => p.elements).toList();
    all.sort((a, b) => a.readingOrder.compareTo(b.readingOrder));
    return all;
  }

  /// Total element count across all pages.
  int get totalElements => pages.fold(0, (sum, p) => sum + p.elementCount);

  /// Get elements by label type.
  List<DocumentElement> getElementsOfType(DocItemLabel label) =>
      pages.expand((p) => p.elements).where((e) => e.label == label).toList();
}
