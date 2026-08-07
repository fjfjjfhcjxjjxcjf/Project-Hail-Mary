/// Core object models for manga page layout and rendering.
class MangaRegion {
  final String id;
  final RegionType type;
  final double x, y, width, height;
  final String originalText;
  final String translatedText;
  final bool isSlanted;
  final double rotationAngle;

  const MangaRegion({
    required this.id,
    required this.type,
    required this.x,
    required this.y,
    required this.width,
    required this.height,
    required this.originalText,
    required this.translatedText,
    this.isSlanted = false,
    this.rotationAngle = 0.0,
  });

  factory MangaRegion.fromJson(Map<String, dynamic> json) {
    final box = (json['box'] as List<dynamic>?)?.cast<num>() ?? [];
    return MangaRegion(
      id: (json['id'] as String?) ?? '',
      type: _regionTypeFromString(json['type'] as String?),
      x: (box.isNotEmpty ? box[0] : 0).toDouble(),
      y: (box.length > 1 ? box[1] : 0).toDouble(),
      width: (box.length > 2 ? box[2] : 0).toDouble(),
      height: (box.length > 3 ? box[3] : 0).toDouble(),
      originalText: (json['text'] as String?) ?? '',
      translatedText: (json['translatedText'] as String?) ?? '',
    );
  }

  static RegionType _regionTypeFromString(String? s) {
    switch (s) {
      case 'narration':
        return RegionType.narration;
      case 'sfx':
        return RegionType.sfx;
      case 'sign':
        return RegionType.sign;
      default:
        return RegionType.speechBubble;
    }
  }
}

enum RegionType {
  speechBubble,
  narration,
  sfx,
  sign,
}

class RenderedPage {
  final int pageNumber;
  final String imagePath;
  final List<MangaRegion> regions;

  const RenderedPage({
    required this.pageNumber,
    required this.imagePath,
    required this.regions,
  });
}
