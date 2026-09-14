import 'package:flutter/painting.dart';

class MangaRegion {
  final String id;
  final Rect boundingBox;
  final String originalText;
  final String? translatedText;

  // NEW: Enterprise Spatial & Typographic Data
  final double rotationAngle; // Determines if text is slanted (e.g., SFX)
  final bool
  isVertical; // True for traditional Japanese right-to-left vertical text
  final FontWeight fontWeight;
  final String? inferredBackgroundPrompt; // e.g., "screentone, spiky hair, explosion" for AI generation

  const MangaRegion({
    required this.id,
    required this.boundingBox,
    required this.originalText,
    this.translatedText,
    this.rotationAngle = 0.0,
    this.isVertical = false,
    this.fontWeight = FontWeight.normal,
    this.inferredBackgroundPrompt,
  });

  MangaRegion copyWith({
    String? translatedText,
    double? rotationAngle,
    bool? isVertical,
    FontWeight? fontWeight,
    String? inferredBackgroundPrompt,
  }) {
    return MangaRegion(
      id: id,
      boundingBox: boundingBox,
      originalText: originalText,
      translatedText: translatedText ?? this.translatedText,
      rotationAngle: rotationAngle ?? this.rotationAngle,
      isVertical: isVertical ?? this.isVertical,
      fontWeight: fontWeight ?? this.fontWeight,
      inferredBackgroundPrompt:
          inferredBackgroundPrompt ?? this.inferredBackgroundPrompt,
    );
  }
}
