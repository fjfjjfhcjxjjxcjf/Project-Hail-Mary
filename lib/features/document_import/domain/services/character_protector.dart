import 'dart:typed_data';

import '../entities/document_element.dart';

/// Character protection mask.
/// Protects character faces from being erased during text removal.
class ProtectionMask {
  final int width;
  final int height;
  final Uint8List mask; // 0 = unprotected, 255 = protected

  const ProtectionMask({
    required this.width,
    required this.height,
    required this.mask,
  });

  /// Check if a pixel is protected.
  bool isProtected(int x, int y) {
    if (x < 0 || x >= width || y < 0 || y >= height) return false;
    return mask[y * width + x] > 128;
  }

  /// Check if a region is protected.
  bool isRegionProtected(int startX, int startY, int endX, int endY) {
    for (int y = startY; y < endY; y++) {
      for (int x = startX; x < endX; x++) {
        if (isProtected(x, y)) return true;
      }
    }
    return false;
  }

  /// Create union of two masks.
  ProtectionMask union(ProtectionMask other) {
    final result = Uint8List(width * height);
    for (int i = 0; i < result.length; i++) {
      result[i] = (mask[i] > other.mask[i]) ? mask[i] : other.mask[i];
    }
    return ProtectionMask(width: width, height: height, mask: result);
  }

  /// Create intersection of two masks.
  ProtectionMask intersection(ProtectionMask other) {
    final result = Uint8List(width * height);
    for (int i = 0; i < result.length; i++) {
      result[i] = (mask[i] < other.mask[i]) ? mask[i] : other.mask[i];
    }
    return ProtectionMask(width: width, height: height, mask: result);
  }

  /// Expand mask by a given radius.
  ProtectionMask expand(int radius) {
    final result = Uint8List(width * height);

    for (int y = 0; y < height; y++) {
      for (int x = 0; x < width; x++) {
        // Check if any protected pixel is within radius
        bool protected = false;
        for (int dy = -radius; dy <= radius; dy++) {
          for (int dx = -radius; dx <= radius; dx++) {
            if (dx * dx + dy * dy <= radius * radius) {
              if (isProtected(x + dx, y + dy)) {
                protected = true;
                break;
              }
            }
          }
          if (protected) break;
        }

        result[y * width + x] = protected ? 255 : 0;
      }
    }

    return ProtectionMask(width: width, height: height, mask: result);
  }
}

/// Character Protector Service.
/// Protects character faces from being erased during text removal.
///
/// Approach:
/// 1. Detect faces (ML Kit or similar)
/// 2. Create protection mask
/// 3. Only remove text outside mask
/// 4. Inpaint only text regions
class CharacterProtector {
  /// Create protection mask for characters in an image.
  ///
  /// This is a simplified implementation.
  /// For production, integrate with ML Kit Face Detection or similar.
  ProtectionMask createProtectionMask({
    required int imageWidth,
    required int imageHeight,
    required List<BoundingBox> faceRegions,
    int expansionRadius = 20,
  }) {
    final mask = Uint8List(imageWidth * imageHeight);

    // Mark face regions as protected
    for (final face in faceRegions) {
      final startX = face.left.toInt().clamp(0, imageWidth - 1);
      final startY = face.top.toInt().clamp(0, imageHeight - 1);
      final endX = face.right.toInt().clamp(0, imageWidth);
      final endY = face.bottom.toInt().clamp(0, imageHeight);

      for (int y = startY; y < endY; y++) {
        for (int x = startX; x < endX; x++) {
          mask[y * imageWidth + x] = 255;
        }
      }
    }

    // Expand mask to include surrounding area
    final baseMask = ProtectionMask(
      width: imageWidth,
      height: imageHeight,
      mask: mask,
    );

    return baseMask.expand(expansionRadius);
  }

  /// Create protection mask from balloon regions.
  /// Protects text inside balloons while allowing background removal.
  ProtectionMask createBalloonProtectionMask({
    required int imageWidth,
    required int imageHeight,
    required List<BalloonBlock> balloons,
  }) {
    final mask = Uint8List(imageWidth * imageHeight);

    // Mark balloon interiors as UNprotected (text can be removed)
    // Mark balloon borders as protected (preserve balloon shape)

    for (final balloon in balloons) {
      // Mark border region as protected
      final borderWidth = 3;

      // Top border
      for (
        int x = balloon.x.toInt();
        x < (balloon.x + balloon.width).toInt();
        x++
      ) {
        for (
          int y = balloon.y.toInt();
          y < (balloon.y + borderWidth).toInt();
          y++
        ) {
          if (x >= 0 && x < imageWidth && y >= 0 && y < imageHeight) {
            mask[y * imageWidth + x] = 255;
          }
        }
      }

      // Bottom border
      for (
        int x = balloon.x.toInt();
        x < (balloon.x + balloon.width).toInt();
        x++
      ) {
        for (
          int y = (balloon.y + balloon.height - borderWidth).toInt();
          y < (balloon.y + balloon.height).toInt();
          y++
        ) {
          if (x >= 0 && x < imageWidth && y >= 0 && y < imageHeight) {
            mask[y * imageWidth + x] = 255;
          }
        }
      }

      // Left border
      for (
        int y = balloon.y.toInt();
        y < (balloon.y + balloon.height).toInt();
        y++
      ) {
        for (
          int x = balloon.x.toInt();
          x < (balloon.x + borderWidth).toInt();
          x++
        ) {
          if (x >= 0 && x < imageWidth && y >= 0 && y < imageHeight) {
            mask[y * imageWidth + x] = 255;
          }
        }
      }

      // Right border
      for (
        int y = balloon.y.toInt();
        y < (balloon.y + balloon.height).toInt();
        y++
      ) {
        for (
          int x = (balloon.x + balloon.width - borderWidth).toInt();
          x < (balloon.x + balloon.width).toInt();
          x++
        ) {
          if (x >= 0 && x < imageWidth && y >= 0 && y < imageHeight) {
            mask[y * imageWidth + x] = 255;
          }
        }
      }
    }

    return ProtectionMask(width: imageWidth, height: imageHeight, mask: mask);
  }

  /// Apply protection mask to image editing.
  /// Returns true if the region can be edited, false if protected.
  bool canEditRegion({
    required ProtectionMask mask,
    required int x,
    required int y,
    required int width,
    required int height,
  }) {
    return !mask.isRegionProtected(x, y, x + width, y + height);
  }

  /// Get safe inpainting regions (unprotected areas).
  List<BoundingBox> getSafeInpaintingRegions({
    required ProtectionMask mask,
    required List<BoundingBox> textRegions,
    int minRegionSize = 10,
  }) {
    final safeRegions = <BoundingBox>[];

    for (final region in textRegions) {
      final startX = region.left.toInt().clamp(0, mask.width - 1);
      final startY = region.top.toInt().clamp(0, mask.height - 1);
      final endX = region.right.toInt().clamp(0, mask.width);
      final endY = region.bottom.toInt().clamp(0, mask.height);

      // Check if region is completely unprotected
      bool safe = true;
      for (int y = startY; y < endY && safe; y++) {
        for (int x = startX; x < endX && safe; x++) {
          if (mask.isProtected(x, y)) {
            safe = false;
          }
        }
      }

      if (safe &&
          (endX - startX) >= minRegionSize &&
          (endY - startY) >= minRegionSize) {
        safeRegions.add(
          BoundingBox(
            left: startX.toDouble(),
            top: startY.toDouble(),
            width: (endX - startX).toDouble(),
            height: (endY - startY).toDouble(),
          ),
        );
      }
    }

    return safeRegions;
  }
}
