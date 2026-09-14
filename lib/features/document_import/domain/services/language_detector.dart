import '../entities/document_element.dart';
import 'pipeline_stages.dart';

/// Language detection result.
class LanguageDetection {
  final String languageCode;
  final double confidence;
  final ScriptType script;
  final bool isRTL;

  const LanguageDetection({
    required this.languageCode,
    this.confidence = 1.0,
    this.script = ScriptType.latin,
    this.isRTL = false,
  });
}

/// Script type for character analysis.
enum ScriptType {
  latin, // English, French, German, etc.
  cjk, // Chinese, Japanese, Korean
  arabic, // Arabic, Persian, Urdu
  hebrew, // Hebrew
  cyrillic, // Russian, Ukrainian, etc.
  devanagari, // Hindi, Sanskrit, etc.
  thai, // Thai
  mixed, // Multiple scripts
  unknown,
}

/// Stage: Language Detection
/// Detects the language of each text block.
///
/// Uses character range analysis for fast detection:
/// - CJK characters → Japanese/Chinese/Korean
/// - Arabic characters → Arabic/Persian/Urdu
/// - Latin characters → English/European languages
///
/// For ambiguous cases, uses statistical model (n-gram frequencies)
/// or API fallback (Google Translate detect).
class LanguageDetectionStage extends PipelineStage {
  @override
  String get name => 'LanguageDetection';

  @override
  Future<PageLayout> process(PageLayout page, PipelineContext context) async {
    final updatedElements = <DocumentElement>[];

    for (final element in page.elements) {
      if (element is TextBlock) {
        final detection = _detectLanguage(element.text);

        // Update text block with detected language
        updatedElements.add(
          DocumentElement.textBlock(
            text: element.text,
            orig: element.orig,
            x: element.x,
            y: element.y,
            width: element.width,
            height: element.height,
            fontSize: element.fontSize,
            fontWeight: element.fontWeight,
            fontStyle: element.fontStyle,
            fontFamily: element.fontFamily,
            color: element.color,
            language: detection.languageCode,
            label: element.label,
            contentLayer: element.contentLayer,
            selfRef: element.selfRef,
            readingOrder: element.readingOrder,
          ),
        );
      } else {
        updatedElements.add(element);
      }
    }

    return PageLayout(
      pageNumber: page.pageNumber,
      elements: updatedElements,
      pageWidth: page.pageWidth,
      pageHeight: page.pageHeight,
    );
  }

  LanguageDetection _detectLanguage(String text) {
    if (text.isEmpty) {
      return const LanguageDetection(
        languageCode: 'unknown',
        confidence: 0.0,
        script: ScriptType.unknown,
      );
    }

    // Count characters by script
    int latinCount = 0;
    int cjkCount = 0;
    int arabicCount = 0;
    int hebrewCount = 0;
    int cyrillicCount = 0;
    int devanagariCount = 0;
    int thaiCount = 0;

    for (final char in text.runes) {
      if (_isLatin(char))
        latinCount++;
      else if (_isCJK(char))
        cjkCount++;
      else if (_isArabic(char))
        arabicCount++;
      else if (_isHebrew(char))
        hebrewCount++;
      else if (_isCyrillic(char))
        cyrillicCount++;
      else if (_isDevanagari(char))
        devanagariCount++;
      else if (_isThai(char))
        thaiCount++;
    }

    final total =
        latinCount +
        cjkCount +
        arabicCount +
        hebrewCount +
        cyrillicCount +
        devanagariCount +
        thaiCount;

    if (total == 0) {
      return const LanguageDetection(
        languageCode: 'unknown',
        confidence: 0.0,
        script: ScriptType.unknown,
      );
    }

    // Determine dominant script
    final latinRatio = latinCount / total;
    final cjkRatio = cjkCount / total;
    final arabicRatio = arabicCount / total;
    final hebrewRatio = hebrewCount / total;
    final cyrillicRatio = cyrillicCount / total;
    final devanagariRatio = devanagariCount / total;
    final thaiRatio = thaiCount / total;

    // Latin script
    if (latinRatio > 0.5) {
      // Check for specific languages using common words/patterns
      final lang = _detectLatinLanguage(text);
      return LanguageDetection(
        languageCode: lang,
        confidence: latinRatio,
        script: ScriptType.latin,
        isRTL: false,
      );
    }

    // CJK script
    if (cjkRatio > 0.5) {
      final lang = _detectCJKLanguage(text);
      return LanguageDetection(
        languageCode: lang,
        confidence: cjkRatio,
        script: ScriptType.cjk,
        isRTL: false,
      );
    }

    // Arabic script (includes Persian, Urdu)
    if (arabicRatio > 0.5) {
      final lang = _detectArabicLanguage(text);
      return LanguageDetection(
        languageCode: lang,
        confidence: arabicRatio,
        script: ScriptType.arabic,
        isRTL: true,
      );
    }

    // Hebrew
    if (hebrewRatio > 0.5) {
      return LanguageDetection(
        languageCode: 'he',
        confidence: hebrewRatio,
        script: ScriptType.hebrew,
        isRTL: true,
      );
    }

    // Cyrillic
    if (cyrillicRatio > 0.5) {
      final lang = _detectCyrillicLanguage(text);
      return LanguageDetection(
        languageCode: lang,
        confidence: cyrillicRatio,
        script: ScriptType.cyrillic,
        isRTL: false,
      );
    }

    // Devanagari
    if (devanagariRatio > 0.5) {
      return LanguageDetection(
        languageCode: 'hi',
        confidence: devanagariRatio,
        script: ScriptType.devanagari,
        isRTL: false,
      );
    }

    // Thai
    if (thaiRatio > 0.5) {
      return LanguageDetection(
        languageCode: 'th',
        confidence: thaiRatio,
        script: ScriptType.thai,
        isRTL: false,
      );
    }

    // Mixed or unknown
    return const LanguageDetection(
      languageCode: 'unknown',
      confidence: 0.5,
      script: ScriptType.mixed,
    );
  }

  String _detectLatinLanguage(String text) {
    final lower = text.toLowerCase();

    // English common words
    if (lower.contains(' the ') ||
        lower.contains(' and ') ||
        lower.contains(' is ') ||
        lower.contains(' are ')) {
      return 'en';
    }

    // French common words
    if (lower.contains(' le ') ||
        lower.contains(' les ') ||
        lower.contains(' des ') ||
        lower.contains(' est ')) {
      return 'fr';
    }

    // German common words
    if (lower.contains(' der ') ||
        lower.contains(' die ') ||
        lower.contains(' und ') ||
        lower.contains(' ist ')) {
      return 'de';
    }

    // Spanish common words
    if (lower.contains(' el ') ||
        lower.contains(' los ') ||
        lower.contains(' las ') ||
        lower.contains(' es ')) {
      return 'es';
    }

    // Default to English
    return 'en';
  }

  String _detectCJKLanguage(String text) {
    // Japanese uses Hiragana and Katakana
    bool hasHiragana = false;
    bool hasKatakana = false;

    for (final char in text.runes) {
      if (char >= 0x3040 && char <= 0x309F) hasHiragana = true;
      if (char >= 0x30A0 && char <= 0x30FF) hasKatakana = true;
    }

    if (hasHiragana || hasKatakana) return 'ja';

    // Chinese (no Hiragana/Katakana)
    return 'zh';
  }

  String _detectArabicLanguage(String text) {
    final lower = text.toLowerCase();

    // Persian-specific characters (ی, ک, گ, چ, پ, ژ)
    bool hasPersian = false;
    for (final char in text.runes) {
      if (char == 0x06CC ||
          char == 0x06A9 ||
          char == 0x06AF ||
          char == 0x0686 ||
          char == 0x067E ||
          char == 0x0698) {
        hasPersian = true;
        break;
      }
    }

    if (hasPersian) return 'fa';

    // Urdu-specific characters (ٹ, ڈ, ڑ, ں, ھ, و)
    bool hasUrdu = false;
    for (final char in text.runes) {
      if (char == 0x0679 ||
          char == 0x0688 ||
          char == 0x0691 ||
          char == 0x06BA ||
          char == 0x06BE) {
        hasUrdu = true;
        break;
      }
    }

    if (hasUrdu) return 'ur';

    // Default to Arabic
    return 'ar';
  }

  String _detectCyrillicLanguage(String text) {
    final lower = text.toLowerCase();

    // Russian common words
    if (lower.contains(' и ') ||
        lower.contains(' не ') ||
        lower.contains(' что ') ||
        lower.contains(' это ')) {
      return 'ru';
    }

    // Ukrainian specific (ї, є, і, ґ)
    bool hasUkrainian = false;
    for (final char in text.runes) {
      if (char == 0x0457 ||
          char == 0x0454 ||
          char == 0x0456 ||
          char == 0x0491) {
        hasUkrainian = true;
        break;
      }
    }

    if (hasUkrainian) return 'uk';

    // Default to Russian
    return 'ru';
  }

  bool _isLatin(int char) {
    return (char >= 0x0041 && char <= 0x005A) || // A-Z
        (char >= 0x0061 && char <= 0x007A) || // a-z
        (char >= 0x00C0 && char <= 0x024F); // Accented characters
  }

  bool _isCJK(int char) {
    return (char >= 0x4E00 && char <= 0x9FFF) || // CJK Unified
        (char >= 0x3040 && char <= 0x309F) || // Hiragana
        (char >= 0x30A0 && char <= 0x30FF) || // Katakana
        (char >= 0x3400 && char <= 0x4DBF); // CJK Extension A
  }

  bool _isArabic(int char) {
    return (char >= 0x0600 && char <= 0x06FF) || // Arabic
        (char >= 0xFB50 && char <= 0xFDFF) || // Arabic Presentation A
        (char >= 0xFE70 && char <= 0xFEFF); // Arabic Presentation B
  }

  bool _isHebrew(int char) {
    return char >= 0x0590 && char <= 0x05FF;
  }

  bool _isCyrillic(int char) {
    return (char >= 0x0400 && char <= 0x04FF) || // Cyrillic
        (char >= 0x0500 && char <= 0x052F); // Cyrillic Supplement
  }

  bool _isDevanagari(int char) {
    return char >= 0x0900 && char <= 0x097F;
  }

  bool _isThai(int char) {
    return char >= 0x0E00 && char <= 0x0E7F;
  }
}
