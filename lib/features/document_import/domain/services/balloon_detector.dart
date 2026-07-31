import 'dart:typed_data';
import '../entities/document_element.dart';
import 'pipeline_stages.dart';

/// Detected balloon in manga/comic.
class DetectedBalloon {
  final int id;
  final Polygon boundary;
  final BoundingBox bbox;
  final BalloonShape shape;
  final double confidence;
  final String? characterName;
  
  const DetectedBalloon({
    required this.id,
    required this.boundary,
    required this.bbox,
    required this.shape,
    this.confidence = 1.0,
    this.characterName,
  });
}

/// Balloon Detection Service.
/// Detects speech balloons in manga/comics.
/// 
/// Approach:
/// 1. Edge detection (Canny-like)
/// 2. Contour finding
/// 3. Filter by shape (oval, rectangle, cloud)
/// 4. Check for text inside
/// 5. Associate with character
class BalloonDetector {
  /// Detect balloons in an image.
  /// 
  /// This is a simplified implementation using heuristics.
  /// For production, integrate with OpenCV or ML model.
  List<DetectedBalloon> detectBalloons({
    required Uint8List imageBytes,
    required double imageWidth,
    required double imageHeight,
    List<TextBlock> existingTextBlocks = const [],
  }) {
    final balloons = <DetectedBalloon>[];
    
    // Heuristic: Look for white/light regions that could be balloons
    // This is a simplified approach - real implementation would use
    // edge detection and contour finding
    
    // For now, we'll use existing text blocks as potential balloon centers
    // and expand outward to find balloon boundaries
    
    int balloonId = 0;
    
    for (final textBlock in existingTextBlocks) {
      // Assume text is inside a balloon if:
      // 1. Text is relatively small compared to page
      // 2. Text has some margin around it
      
      final textArea = textBlock.width * textBlock.height;
      final pageArea = imageWidth * imageHeight;
      
      // If text is less than 5% of page, it might be in a balloon
      if (textArea < pageArea * 0.05) {
        // Expand bounding box to estimate balloon size
        final expandX = textBlock.width * 0.5;
        final expandY = textBlock.height * 0.8;
        
        final balloonBbox = BoundingBox(
          left: (textBlock.x - expandX).clamp(0, imageWidth),
          top: (textBlock.y - expandY).clamp(0, imageHeight),
          width: textBlock.width + expandX * 2,
          height: textBlock.height + expandY * 2,
        );
        
        // Create polygon from bounding box
        final polygon = Polygon(points: [
          Point(x: balloonBbox.left, y: balloonBbox.top),
          Point(x: balloonBbox.right, y: balloonBbox.top),
          Point(x: balloonBbox.right, y: balloonBbox.bottom),
          Point(x: balloonBbox.left, y: balloonBbox.bottom),
        ]);
        
        // Determine balloon shape based on aspect ratio
        final aspectRatio = balloonBbox.width / balloonBbox.height;
        BalloonShape shape;
        if (aspectRatio > 1.5) {
          shape = BalloonShape.rectangle; // Wide balloon
        } else if (aspectRatio < 0.7) {
          shape = BalloonShape.rectangle; // Tall balloon
        } else {
          shape = BalloonShape.oval; // Roughly square → oval
        }
        
        balloons.add(DetectedBalloon(
          id: balloonId++,
          boundary: polygon,
          bbox: balloonBbox,
          shape: shape,
          confidence: 0.7,
          characterName: null, // Would need face detection to associate
        ));
      }
    }
    
    return balloons;
  }
  
  /// Convert detected balloons to DocumentElement balloon blocks.
  List<DocumentElement> toBalloonBlocks(List<DetectedBalloon> balloons, List<TextBlock> textBlocks) {
    final blocks = <DocumentElement>[];
    
    for (final balloon in balloons) {
      // Find text block inside this balloon
      String text = '';
      String orig = '';
      
      for (final textBlock in textBlocks) {
        if (balloon.bbox.containsPoint(Point(x: textBlock.x + textBlock.width / 2, 
                                              y: textBlock.y + textBlock.height / 2))) {
          text = textBlock.text;
          orig = textBlock.orig ?? textBlock.text;
          break;
        }
      }
      
      blocks.add(DocumentElement.balloonBlock(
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
      ));
    }
    
    return blocks;
  }
  
  /// Check if a point is inside any balloon.
  bool isInsideBalloon(Point point, List<DetectedBalloon> balloons) {
    for (final balloon in balloons) {
      if (balloon.boundary.containsPoint(point)) {
        return true;
      }
    }
    return false;
  }
  
  /// Get balloon at a specific point.
  DetectedBalloon? getBalloonAtPoint(Point point, List<DetectedBalloon> balloons) {
    for (final balloon in balloons) {
      if (balloon.boundary.containsPoint(point)) {
        return balloon;
      }
    }
    return null;
  }
}
