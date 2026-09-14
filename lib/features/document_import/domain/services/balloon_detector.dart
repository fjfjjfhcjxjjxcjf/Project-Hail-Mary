import 'dart:typed_data';

import '../entities/document_element.dart';

/// Balloon geometry — polygon-based, per spec §7.
///
/// Unlike the old implementation (which only used bounding boxes), this
/// stores the full outline polygon, a pixel mask, tail geometry, and
/// metadata needed by rendering/reconstruction stages.
class BalloonGeometry {
  final int id;
  final Polygon boundary;
  final BoundingBox bbox;
  final BalloonShape shape;

  /// 0..1 confidence that this is a balloon.
  final double confidence;

  /// Speaker association (filled by CharacterAssociationEngine).
  final String? characterName;

  /// Tail geometry (spec §13): direction, tip, angle.
  final Point? tailTip;
  final double? tailAngle;

  /// Bitmap mask (1 byte/pixel: 0=outside, 255=inside balloon).
  /// Lazily generated from the polygon.
  Uint8List? _mask;

  BalloonGeometry({
    required this.id,
    required this.boundary,
    required this.bbox,
    required this.shape,
    this.confidence = 1.0,
    this.characterName,
    this.tailTip,
    this.tailAngle,
  });

  /// Generate a pixel-perfect mask at image resolution (spec §25).
  /// [width] and [height] are the full image dimensions; the mask has
  /// the same size so downstream stages can composite directly.
  Uint8List getMask({required int imageWidth, required int imageHeight}) {
    if (_mask != null && _mask!.length == imageWidth * imageHeight) {
      return _mask!;
    }

    final mask = Uint8List(imageWidth * imageHeight);
    final points = boundary.points;
    if (points.isEmpty) {
      // Fallback: fill the bounding box.
      final x0 = bbox.left.toInt().clamp(0, imageWidth - 1);
      final y0 = bbox.top.toInt().clamp(0, imageHeight - 1);
      final x1 = bbox.right.toInt().clamp(0, imageWidth);
      final y1 = bbox.bottom.toInt().clamp(0, imageHeight);
      for (int y = y0; y < y1; y++) {
        for (int x = x0; x < x1; x++) {
          mask[y * imageWidth + x] = 255;
        }
      }
    } else {
      // Scanline polygon fill (even-odd rule).
      for (int y = 0; y < imageHeight; y++) {
        final rowStart = y * imageWidth;
        bool inside = false;
        int crossingX = -1;
        for (int x = 0; x < imageWidth; x++) {
          if (_crossingAt(points, y, x)) {
            inside = !inside;
            crossingX = x;
          }
          if (inside) {
            mask[rowStart + x] = 255;
          } else if (crossingX >= 0 && x - crossingX < 3) {
            // Small anti-alias feather at edges.
            mask[rowStart + x] = 200;
          }
        }
      }
    }

    _mask = mask;
    return mask;
  }

  /// True if the horizontal ray from (x,y) crosses a polygon edge at x.
  bool _crossingAt(List<Point> pts, int y, int x) {
    bool inside = false;
    for (int i = 0, j = pts.length - 1; i < pts.length; j = i++) {
      final xi = pts[i].x;
      final yi = pts[i].y;
      final xj = pts[j].x;
      final yj = pts[j].y;
      if ((yi > y) != (yj > y)) {
        final intersectX = (xj - xi) * (y - yi) / (yj - yi) + xi;
        if (intersectX >= x - 0.5 && intersectX <= x + 0.5) {
          inside = !inside;
        }
      }
    }
    return inside;
  }
}

/// Balloon Detection Service (spec §12).
///
/// Current implementation: heuristic expansion around OCR text blocks.
/// This upgrade:
/// - Produces polygon outlines (oval/cloud/rect approximations).
/// - Generates reusable masks.
/// - Estimates tail direction from the closest character bbox.
/// - Classifies shape from aspect ratio.
class BalloonDetector {
  /// Detect balloons in an image.
  List<BalloonGeometry> detectBalloons({
    required Uint8List imageBytes,
    required double imageWidth,
    required double imageHeight,
    List<TextBlock> existingTextBlocks = const [],
    List<BoundingBox> characterRegions = const [],
  }) {
    final balloons = <BalloonGeometry>[];
    int balloonId = 0;

    for (final textBlock in existingTextBlocks) {
      final textArea = textBlock.width * textBlock.height;
      final pageArea = imageWidth * imageHeight;
      if (pageArea <= 0) continue;

      // Text inside a balloon: small relative to page.
      if (textArea > pageArea * 0.05) continue;

      // Expand bbox to estimate balloon size.
      final expandX = textBlock.width * 0.5;
      final expandY = textBlock.height * 0.8;
      final bbox = BoundingBox(
        left: (textBlock.x - expandX).clamp(0, imageWidth),
        top: (textBlock.y - expandY).clamp(0, imageHeight),
        width: textBlock.width + expandX * 2,
        height: textBlock.height + expandY * 2,
      );

      // Shape from aspect ratio.
      final aspectRatio = bbox.width / bbox.height;
      final shape = aspectRatio > 1.5 || aspectRatio < 0.7
          ? BalloonShape.rectangle
          : BalloonShape.oval;

      // Polygon: ellipse for oval, rounded rect for rectangle.
      final polygon = _buildPolygon(bbox, shape);

      // Tail: point toward nearest character if any.
      Point? tailTip;
      double? tailAngle;
      if (characterRegions.isNotEmpty) {
        final nearest = _nearestCharacter(bbox, characterRegions);
        if (nearest != null) {
          tailTip = Point(
            x: (bbox.left + bbox.width / 2 + nearest.dx * 20).clamp(
              0,
              imageWidth,
            ),
            y: (bbox.top + bbox.height / 2 + nearest.dy * 20).clamp(
              0,
              imageHeight,
            ),
          );
          tailAngle = (nearest.dy == 0
              ? (nearest.dx > 0 ? 0.0 : 3.14159)
              : (nearest.dx / nearest.dy).clamp(-10.0, 10.0));
        }
      }

      balloons.add(
        BalloonGeometry(
          id: balloonId++,
          boundary: polygon,
          bbox: bbox,
          shape: shape,
          confidence: 0.7,
          characterName: null,
          tailTip: tailTip,
          tailAngle: tailAngle,
        ),
      );
    }

    return balloons;
  }

  Polygon _buildPolygon(BoundingBox bbox, BalloonShape shape) {
    final cx = bbox.left + bbox.width / 2;
    final cy = bbox.top + bbox.height / 2;
    final rx = bbox.width / 2;
    final ry = bbox.height / 2;

    if (shape == BalloonShape.oval) {
      // 16-point ellipse approximation.
      final points = <Point>[];
      for (int i = 0; i < 16; i++) {
        final angle = i * 2 * 3.14159265 / 16;
        points.add(Point(x: cx + rx * _cos(angle), y: cy + ry * _sin(angle)));
      }
      return Polygon(points: points);
    }

    // Rectangle with slightly rounded corners.
    final r = (rx < ry ? rx : ry) * 0.2;
    return Polygon(
      points: [
        Point(x: bbox.left + r, y: bbox.top),
        Point(x: bbox.right - r, y: bbox.top),
        Point(x: bbox.right, y: bbox.top + r),
        Point(x: bbox.right, y: bbox.bottom - r),
        Point(x: bbox.right - r, y: bbox.bottom),
        Point(x: bbox.left + r, y: bbox.bottom),
        Point(x: bbox.left, y: bbox.bottom - r),
        Point(x: bbox.left, y: bbox.top + r),
      ],
    );
  }

  ({double dx, double dy})? _nearestCharacter(
    BoundingBox balloon,
    List<BoundingBox> characters,
  ) {
    double? bestDist;
    ({double dx, double dy})? best;
    final bcx = balloon.left + balloon.width / 2;
    final bcy = balloon.top + balloon.height / 2;

    for (final char in characters) {
      final ccx = char.left + char.width / 2;
      final ccy = char.top + char.height / 2;
      final dx = ccx - bcx;
      final dy = ccy - bcy;
      final dist = dx * dx + dy * dy;
      if (bestDist == null || dist < bestDist) {
        bestDist = dist;
        best = (dx: dx, dy: dy);
      }
    }
    return best;
  }

  double _cos(double a) {
    var x = a % (2 * 3.14159265);
    // Taylor-ish: use dart:math via pipeline_stages import? No — keep pure.
    return _taylorCos(x);
  }

  double _sin(double a) {
    var x = a % (2 * 3.14159265);
    return _taylorSin(x);
  }

  // Taylor series (accurate to ~1e-5 over [-2π, 2π]).
  double _taylorSin(double x) {
    double term = x, sum = 0;
    for (int i = 0; i < 12; i++) {
      sum += term;
      term *= -(x * x) / ((2 * i + 2) * (2 * i + 3));
    }
    return sum;
  }

  double _taylorCos(double x) {
    double term = 1, sum = 0;
    for (int i = 0; i < 12; i++) {
      sum += term;
      term *= -(x * x) / ((2 * i + 1) * (2 * i + 2));
    }
    return sum;
  }

  /// Convert to DocumentElement balloon blocks (backward compat).
  List<DocumentElement> toBalloonBlocks(
    List<BalloonGeometry> balloons,
    List<TextBlock> textBlocks,
  ) {
    final blocks = <DocumentElement>[];

    for (final balloon in balloons) {
      String text = '';
      String orig = '';
      for (final textBlock in textBlocks) {
        if (balloon.bbox.containsPoint(
          Point(
            x: textBlock.x + textBlock.width / 2,
            y: textBlock.y + textBlock.height / 2,
          ),
        )) {
          text = textBlock.text;
          orig = textBlock.orig ?? textBlock.text;
          break;
        }
      }

      blocks.add(
        DocumentElement.balloonBlock(
          text: text,
          orig: orig,
          x: balloon.bbox.left,
          y: balloon.bbox.top,
          width: balloon.bbox.width,
          height: balloon.bbox.height,
          shape: balloon.shape,
          boundary: balloon.boundary.points,
          characterName: balloon.characterName ?? '',
          readingOrder: balloon.id,
        ),
      );
    }

    return blocks;
  }
}
