import '../entities/document_block.dart';

/// Language direction mapping
enum TextDirection { auto, ltr, rtl, vertical }

/// Typography configuration for a text block.
class TypographyConfig {
  final String fontFamily;
  final double fontSize;
  final FontWeight fontWeight;
  final bool isBold;
  final bool isItalic;
  final bool isUnderlined;
  final String? color;
  final String? backgroundColor;
  final double? strokeWidth;
  final double? shadowRadius;
  final TextDirection direction;

  const TypographyConfig({
    this.fontFamily = 'Noto Sans',
    this.fontSize = 14.0,
    this.fontWeight = FontWeight.normal,
    this.isBold = false,
    this.isItalic = false,
    this.isUnderlined = false,
    this.color,
    this.backgroundColor,
    this.strokeWidth,
    this.shadowRadius,
    this.direction = TextDirection.auto,
  });
}

enum FontWeight { normal, bold, light, medium, semiBold, extraBold }

/// Static utility engine for typography operations.
///
/// Handles text direction detection, font selection for multi-language support,
/// CSS style generation, auto-fitting text sizes, and applying typography
/// metadata to [DocumentBlock]s.
class TypographyEngine {
  /// Detect the appropriate text direction for a given language code.
  static TextDirection detectDirection(String languageCode) {
    const rtlLanguages = ['ar', 'fa', 'he', 'ur', 'yi', 'ps', 'sd', 'ug'];
    const verticalLanguages = ['ja', 'zh', 'zh-CN', 'zh-TW', 'ko'];

    final code = languageCode.toLowerCase().split('-').first;
    if (rtlLanguages.contains(code)) return TextDirection.rtl;
    if (verticalLanguages.contains(code)) return TextDirection.vertical;
    return TextDirection.ltr;
  }

  /// Get CSS direction for HTML output.
  static String getCssDirection(TextDirection direction) {
    switch (direction) {
      case TextDirection.rtl:
        return 'rtl';
      case TextDirection.ltr:
        return 'ltr';
      case TextDirection.vertical:
        return 'vertical-rl';
      case TextDirection.auto:
        return 'auto';
    }
  }

  /// Get best font for a specific language.
  static String getBestFont(String languageCode) {
    const fontMap = {
      'ar': 'Noto Naskh Arabic',
      'fa': 'Vazirmatn',
      'he': 'Noto Sans Hebrew',
      'ur': 'Noto Nastaliq Urdu',
      'ja': 'Noto Sans JP',
      'zh': 'Noto Sans SC',
      'zh-CN': 'Noto Sans SC',
      'zh-TW': 'Noto Sans TC',
      'ko': 'Noto Sans KR',
      'hi': 'Noto Sans Devanagari',
      'th': 'Noto Sans Thai',
      'en': 'Noto Sans',
    };
    return fontMap[languageCode.toLowerCase().split('-').first] ?? 'Noto Sans';
  }

  /// Auto-fit text size to fit within a bounding box width.
  static double autoFitFontSize({
    required String text,
    required double maxWidth,
    double minFontSize = 8.0,
    double maxFontSize = 48.0,
    double charWidthRatio = 0.6,
  }) {
    if (text.isEmpty) return maxFontSize;

    // Binary search for best font size
    double low = minFontSize;
    double high = maxFontSize;

    while (high - low > 0.5) {
      final mid = (low + high) / 2;
      final estimatedWidth = text.length * mid * charWidthRatio;

      if (estimatedWidth <= maxWidth) {
        low = mid;
      } else {
        high = mid;
      }
    }

    return low;
  }

  /// Generate CSS style string for a block.
  static String generateCssStyle({
    required TypographyConfig config,
    required String languageCode,
    double? containerWidth,
  }) {
    final direction = config.direction == TextDirection.auto
        ? detectDirection(languageCode)
        : config.direction;
    final font = config.fontFamily.isEmpty
        ? getBestFont(languageCode)
        : config.fontFamily;

    final buffer = StringBuffer();
    buffer.write('font-family: "$font", sans-serif;');
    buffer.write(' font-size: ${config.fontSize}px;');
    buffer.write(' direction: ${getCssDirection(direction)};');

    if (config.isBold) buffer.write(' font-weight: bold;');
    if (config.isItalic) buffer.write(' font-style: italic;');
    if (config.isUnderlined) buffer.write(' text-decoration: underline;');
    if (config.color != null) buffer.write(' color: ${config.color};');
    if (config.backgroundColor != null) {
      buffer.write(' background-color: ${config.backgroundColor};');
    }

    // Vertical writing
    if (direction == TextDirection.vertical) {
      buffer.write(' writing-mode: vertical-rl; text-orientation: mixed;');
    }

    return buffer.toString();
  }

  /// Apply typography to a DocumentBlock.
  static DocumentBlock applyTypography({
    required DocumentBlock block,
    required String targetLanguage,
    TypographyConfig? config,
  }) {
    final direction = detectDirection(targetLanguage);
    final font = getBestFont(targetLanguage);
    final resolvedConfig =
        config ??
        TypographyConfig(
          fontFamily: font,
          fontSize: 14.0,
          direction: direction,
        );

    final metadata = Map<String, String>.from(block.metadata);
    metadata['typography'] = generateCssStyle(
      config: resolvedConfig,
      languageCode: targetLanguage,
    );
    metadata['textDirection'] = getCssDirection(direction);
    metadata['fontFamily'] = resolvedConfig.fontFamily.isEmpty
        ? font
        : resolvedConfig.fontFamily;

    return block.copyWith(metadata: metadata);
  }
}
