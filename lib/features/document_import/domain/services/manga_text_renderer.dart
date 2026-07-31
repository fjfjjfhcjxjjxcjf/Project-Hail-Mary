import 'dart:typed_data';
import '../entities/document_element.dart';
import 'typography_engine.dart';

/// Manga text rendering style.
class MangaTextStyle {
  final bool vertical; // Vertical text (Japanese style)
  final bool outlined; // Text with outline
  final bool shadowed; // Text with shadow
  final bool glowing; // Text with glow effect
  final int outlineColor;
  final int shadowColor;
  final int glowColor;
  final double outlineWidth;
  final double shadowOffset;
  final double glowRadius;
  
  const MangaTextStyle({
    this.vertical = false,
    this.outlined = false,
    this.shadowed = false,
    this.glowing = false,
    this.outlineColor = 0xFF000000,
    this.shadowColor = 0x80000000,
    this.glowColor = 0xFFFFFFFF,
    this.outlineWidth = 2.0,
    this.shadowOffset = 2.0,
    this.glowRadius = 4.0,
  });
}

/// Manga Text Renderer.
/// Renders translated text in manga style.
/// 
/// Features:
/// - Match original font style (bold, outlined, etc.)
/// - Handle vertical text (Japanese style)
/// - Text effects (shadow, outline, glow)
/// - Balloon fitting (auto-scale to balloon size)
class MangaTextRenderer {
  /// Render text for manga balloon.
  String renderBalloonText({
    required String text,
    required BalloonBlock balloon,
    MangaTextStyle? style,
    TypographyProfile? typography,
  }) {
    final effectiveStyle = style ?? _detectStyleFromText(text);
    final effectiveTypography = typography ?? _defaultTypography();
    
    // Generate HTML/CSS for manga text
    final containerStyle = _generateContainerStyle(balloon, effectiveStyle);
    final textStyle = _generateTextStyle(effectiveTypography, effectiveStyle);
    
    return '''
<div style="$containerStyle">
  <div style="$textStyle">${_escapeHtml(text)}</div>
</div>
''';
  }
  
  /// Render sound effect (SFX).
  String renderSfx({
    required String text,
    required double x,
    required double y,
    required double fontSize,
    int color = 0xFF000000,
    double rotation = 0.0,
  }) {
    final style = '''
position: absolute;
left: ${x}px;
top: ${y}px;
font-size: ${fontSize}px;
font-weight: bold;
color: ${_colorToHex(color)};
transform: rotate(${rotation}deg);
text-shadow: 2px 2px 0px white, -2px -2px 0px white, 2px -2px 0px white, -2px 2px 0px white;
''';
    
    return '<div style="$style">${_escapeHtml(text)}</div>';
  }
  
  /// Auto-scale text to fit balloon.
  String autoScaleText({
    required String text,
    required BalloonBlock balloon,
    MangaTextStyle? style,
  }) {
    final effectiveStyle = style ?? _detectStyleFromText(text);
    
    // Calculate optimal font size
    final optimalSize = _calculateOptimalFontSize(
      text: text,
      availableWidth: balloon.width - 16, // Padding
      availableHeight: balloon.height - 16,
      vertical: effectiveStyle.vertical,
    );
    
    final textStyle = '''
font-size: ${optimalSize}px;
line-height: 1.2;
text-align: center;
''';
    
    return '<div style="$textStyle">${_escapeHtml(text)}</div>';
  }
  
  MangaTextStyle _detectStyleFromText(String text) {
    // Heuristic: Determine style from text characteristics
    
    // Check for SFX (all caps, special characters)
    if (text == text.toUpperCase() && text.length < 10) {
      return const MangaTextStyle(
        outlined: true,
        glowRadius: 3.0,
      );
    }
    
    // Check for Japanese text (vertical is common)
    bool hasJapanese = false;
    for (final char in text.runes) {
      if (char >= 0x3040 && char <= 0x9FFF) {
        hasJapanese = true;
        break;
      }
    }
    
    if (hasJapanese && text.length < 20) {
      return const MangaTextStyle(vertical: true);
    }
    
    return const MangaTextStyle();
  }
  
  TypographyProfile _defaultTypography() {
    return const TypographyProfile(
      fontFamily: 'NotoSans',
      fontSize: 12.0,
      fontWeight: FontWeight.normal,
      fontStyle: FontStyle.normal,
      color: 0xFF000000,
    );
  }
  
  String _generateContainerStyle(BalloonBlock balloon, MangaTextStyle style) {
    final parts = <String>[];
    
    parts.add('position: absolute');
    parts.add('left: ${balloon.x}px');
    parts.add('top: ${balloon.y}px');
    parts.add('width: ${balloon.width}px');
    parts.add('height: ${balloon.height}px');
    parts.add('display: flex');
    parts.add('align-items: center');
    parts.add('justify-content: center');
    parts.add('padding: 8px');
    parts.add('box-sizing: border-box');
    
    if (style.vertical) {
      parts.add('writing-mode: vertical-rl');
    }
    
    return parts.join('; ');
  }
  
  String _generateTextStyle(TypographyProfile typography, MangaTextStyle style) {
    final parts = <String>[];
    
    parts.add('font-family: ${typography.fontFamily}');
    parts.add('color: ${_colorToHex(typography.color)}');
    parts.add('text-align: center');
    
    // Text effects
    if (style.outlined) {
      parts.add('-webkit-text-stroke: ${style.outlineWidth}px ${_colorToHex(style.outlineColor)}');
    }
    
    if (style.shadowed) {
      parts.add('text-shadow: ${style.shadowOffset}px ${style.shadowOffset}px 0px ${_colorToHex(style.shadowColor)}');
    }
    
    if (style.glowing) {
      parts.add('text-shadow: 0 0 ${style.glowRadius}px ${_colorToHex(style.glowColor)}');
    }
    
    return parts.join('; ');
  }
  
  double _calculateOptimalFontSize({
    required String text,
    required double availableWidth,
    required double availableHeight,
    required bool vertical,
  }) {
    // Start with a reasonable size and reduce until it fits
    double fontSize = 24.0;
    final minFontSize = 8.0;
    
    while (fontSize > minFontSize) {
      final charWidth = fontSize * 0.6;
      final lineHeight = fontSize * 1.2;
      
      if (vertical) {
        // Vertical text: height is width, width is height
        final textHeight = text.length * charWidth;
        final lines = (textHeight / availableWidth).ceil();
        final textWidth = lines * lineHeight;
        
        if (textWidth <= availableHeight) {
          return fontSize;
        }
      } else {
        // Horizontal text
        final textWidth = text.length * charWidth;
        final lines = (textWidth / availableWidth).ceil();
        final textHeight = lines * lineHeight;
        
        if (textWidth <= availableWidth && textHeight <= availableHeight) {
          return fontSize;
        }
      }
      
      fontSize -= 1.0;
    }
    
    return minFontSize;
  }
  
  String _colorToHex(int color) {
    return '#${color.toRadixString(16).padLeft(6, '0').substring(2)}';
  }
  
  String _escapeHtml(String text) {
    return text
        .replaceAll('&', '&amp;')
        .replaceAll('<', '&lt;')
        .replaceAll('>', '&gt;')
        .replaceAll('"', '&quot;')
        .replaceAll("'", '&#039;');
  }
}
