import '../entities/document_element.dart';
import 'pipeline_stages.dart';

/// Typography profile for a text block.
class TypographyProfile {
  final String fontFamily;
  final double fontSize;
  final FontWeight fontWeight;
  final FontStyle fontStyle;
  final double letterSpacing;
  final double lineHeight;
  final TextAlign alignment;
  final int color;
  final bool isVertical;
  
  const TypographyProfile({
    this.fontFamily = 'serif',
    this.fontSize = 12.0,
    this.fontWeight = FontWeight.normal,
    this.fontStyle = FontStyle.normal,
    this.letterSpacing = 0.0,
    this.lineHeight = 1.2,
    this.alignment = TextAlign.left,
    this.color = 0xFF000000,
    this.isVertical = false,
  });
}

/// Font weight options.
enum FontWeight {
  thin,
  light,
  normal,
  medium,
  bold,
  black,
}

/// Font style options.
enum FontStyle {
  normal,
  italic,
  oblique,
}

/// Text alignment options.
enum TextAlign {
  left,
  center,
  right,
  justify,
}

/// Stage: Typography Analysis
/// Analyzes and matches typography properties for text blocks.
/// 
/// Features:
/// - Detect font properties from PDF/DOCX
/// - Match equivalent fonts (source → target language)
/// - Handle CJK vertical text
/// - RTL text shaping
class TypographyAnalysisStage extends PipelineStage {
  @override
  String get name => 'TypographyAnalysis';
  
  @override
  Future<PageLayout> process(PageLayout page, PipelineContext context) async {
    final typographyProfiles = <int, TypographyProfile>{};
    
    for (final element in page.elements) {
      if (element is TextBlock) {
        final profile = _analyzeTypography(element);
        typographyProfiles[element.readingOrder] = profile;
      }
    }
    
    // Store profiles in context
    context.setState('typography_${page.pageNumber}', typographyProfiles);
    
    return page;
  }
  
  TypographyProfile _analyzeTypography(TextBlock block) {
    // Parse font weight
    final weight = _parseFontWeight(block.fontWeight);
    
    // Parse font style
    final style = _parseFontStyle(block.fontStyle);
    
    // Check for vertical text (CJK)
    final isVertical = _isVerticalText(block);
    
    // Calculate line height based on font size
    final lineHeight = _calculateLineHeight(block.fontSize);
    
    // Determine alignment
    final alignment = _detectAlignment(block);
    
    return TypographyProfile(
      fontFamily: block.fontFamily,
      fontSize: block.fontSize,
      fontWeight: weight,
      fontStyle: style,
      letterSpacing: 0.0,
      lineHeight: lineHeight,
      alignment: alignment,
      color: block.color,
      isVertical: isVertical,
    );
  }
  
  FontWeight _parseFontWeight(String weight) {
    switch (weight.toLowerCase()) {
      case 'thin':
      case '100':
        return FontWeight.thin;
      case 'light':
      case '300':
        return FontWeight.light;
      case 'normal':
      case '400':
        return FontWeight.normal;
      case 'medium':
      case '500':
        return FontWeight.medium;
      case 'bold':
      case '700':
        return FontWeight.bold;
      case 'black':
      case '900':
        return FontWeight.black;
      default:
        return FontWeight.normal;
    }
  }
  
  FontStyle _parseFontStyle(String style) {
    switch (style.toLowerCase()) {
      case 'italic':
        return FontStyle.italic;
      case 'oblique':
        return FontStyle.oblique;
      default:
        return FontStyle.normal;
    }
  }
  
  bool _isVerticalText(TextBlock block) {
    // Check for CJK characters that might be vertical
    for (final char in block.text.runes) {
      // CJK characters
      if (char >= 0x4E00 && char <= 0x9FFF) {
        // Check if block is taller than wide (vertical text indicator)
        if (block.height > block.width * 2) {
          return true;
        }
      }
    }
    return false;
  }
  
  double _calculateLineHeight(double fontSize) {
    // Standard line height ratios
    if (fontSize < 10) return 1.4; // Small text needs more line height
    if (fontSize < 14) return 1.3; // Body text
    if (fontSize < 20) return 1.2; // Subheadings
    return 1.1; // Headings
  }
  
  TextAlign _detectAlignment(TextBlock block) {
    // Simple heuristic: if text is centered in its bounding box
    // This is a simplification - real implementation would analyze text positions
    
    // Default to left alignment
    return TextAlign.left;
  }
  
  /// Match font for target language.
  /// Returns appropriate font family for the target language.
  static String matchFontForLanguage(String sourceFont, String targetLanguage) {
    // Common font matching rules
    switch (targetLanguage) {
      case 'ja':
      case 'zh':
      case 'ko':
        // CJK fonts
        return 'NotoSansCJK';
      case 'ar':
      case 'fa':
      case 'ur':
        // Arabic script fonts
        return 'NotoSansArabic';
      case 'he':
        // Hebrew fonts
        return 'NotoSansHebrew';
      case 'hi':
      case 'sa':
        // Devanagari fonts
        return 'NotoSansDevanagari';
      case 'th':
        // Thai fonts
        return 'NotoSansThai';
      default:
        // Latin fonts - try to match style
        if (sourceFont.toLowerCase().contains('serif')) {
          return 'NotoSerif';
        }
        return 'NotoSans';
    }
  }
  
  /// Adjust font size for target language.
  /// Some languages need larger/smaller fonts for readability.
  static double adjustFontSize(double sourceSize, String targetLanguage) {
    switch (targetLanguage) {
      case 'ja':
      case 'zh':
        // CJK characters are typically displayed slightly smaller
        return sourceSize * 0.95;
      case 'ar':
      case 'fa':
        // Arabic script needs slightly more space
        return sourceSize * 1.05;
      default:
        return sourceSize;
    }
  }
}
