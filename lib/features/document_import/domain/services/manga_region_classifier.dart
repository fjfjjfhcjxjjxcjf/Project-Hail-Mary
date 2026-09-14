import 'dart:math' as math;

/// Region types for manga/comic text areas (Volume II §11, §19-21).
enum MangaRegionKind {
  speechBalloon, // Dialogue balloon with tail
  thoughtBalloon, // Cloud-like / dotted thought bubble
  narrationBox, // Rectangular narrator box
  caption, // Short caption or label
  sfx, // Sound effect (BOOM, ドン)
  sign, // Street signs, shop names, posters
  name, // Character name / role tag
  ui, // UI elements, screens, phones
  handwriting, // Handwritten notes/letters
  decorative, // Logos, titles, chapter numbers
  background, // Background text
  unknown,
}

/// Classification features extracted from an OCR region
/// (mirrors the spec's RegionCandidate: bbox, aspect ratio, solidity, ...).
class RegionFeatures {
  final double width;
  final double height;
  final double area;
  final double aspectRatio;
  final double solidity; // 0..1 — how rectangular the region is
  final String text;
  final double confidence;

  const RegionFeatures({
    required this.width,
    required this.height,
    required this.area,
    required this.aspectRatio,
    required this.solidity,
    required this.text,
    required this.confidence,
  });

  int get textLength => text.length;

  bool get isSquareish => aspectRatio >= 0.5 && aspectRatio <= 2.2;

  bool get isWide => aspectRatio > 2.2;

  bool get isTall => aspectRatio < 0.5;

  double get textDensity => area > 0 ? textLength / area : 0;
}

/// Deterministic rule-based classifier for manga text regions.
///
/// Implements the spec's "Semantic Classification" stage:
/// - SFX detection (§19): all-caps short tokens, repeated letters ("BOOOOM"),
///   katakana-heavy strings, exclamation-heavy, non-word chars.
/// - Speech balloon vs thought balloon vs narration (§12, §16).
/// - Handwriting heuristics (irregular spacing, mixed case noise).
///
/// Pure Dart, no Flutter imports — unit-testable on VM.
class MangaRegionClassifier {
  const MangaRegionClassifier();

  static const Set<String> _sfxTokens = {
    'boom',
    'bam',
    'bang',
    'pow',
    'crash',
    'thud',
    'smash',
    'whoosh',
    'wham',
    'zap',
    'crack',
    'pop',
    'ding',
    'gong',
    'clang',
    'snap',
    'fwoosh',
    'kaboom',
    'buzz',
    'hum',
    'slam',
    'clash',
    'stomp',
    'gasp',
    'sigh',
    'sob',
    'huff',
    'puff',
    'grr',
    'argh',
    'ugh',
    'ドン',
    'バン',
    'ガン',
    'ゴゴゴ',
    'ドドド',
    'ギャ',
    'ボン',
    'ズズ',
    'ドス',
    'バキ',
    'パン',
    'グワッ',
    'ピシ',
    'バチ',
    'カチ',
    'ザザ',
    'ゴゴ',
    'ドド',
    'バリ',
    'メキ',
    'どん',
    'ばん',
    'がん',
    'ごごご',
    'どどど',
    'ぎゃ',
    'ぼん',
    'ずず',
  };

  static const Set<String> _punctuation = {
    '.',
    ',',
    '!',
    '?',
    '。',
    '！',
    '？',
    '、',
  };

  /// Classify a region based on its features.
  MangaRegionKind classify(RegionFeatures features) {
    // Empty text → unknown (nothing to classify).
    if (features.text.trim().isEmpty) return MangaRegionKind.unknown;

    // ── Handwriting first: irregular geometry + longer text ──
    if (_looksHandwritten(features)) return MangaRegionKind.handwriting;

    // ── SFX: short, loud, stylized ──
    if (_looksLikeSfx(features)) return MangaRegionKind.sfx;

    // ── Short text heuristics ──
    if (features.textLength <= 6) {
      // "BAM!", "ZAP" already caught as SFX. What remains is likely a name tag,
      // a one-word caption, or a tiny sign.
      if (_isNameTag(features)) return MangaRegionKind.name;
      if (features.isWide) return MangaRegionKind.sign;
      return MangaRegionKind.caption;
    }

    // ── Long text: narration vs speech ──
    // Narration boxes are typically wide rectangles with dense text.
    if (features.textLength >= 25 &&
        features.isWide &&
        features.solidity > 0.85) {
      return MangaRegionKind.narrationBox;
    }

    // Default for in-balloon dialogue.
    return MangaRegionKind.speechBalloon;
  }

  /// Heuristic: text that reads like a speech bubble.
  bool _looksLikeSfx(RegionFeatures f) {
    if (f.textLength > 12) return false;
    if (f.textLength <= 1) return false;

    final text = f.text.trim();
    final lower = text.toLowerCase();

    // Katakana/Hiragana run → likely SFX (or a name in Japanese).
    final kanaCount = text.runes
        .where(
          (r) => (r >= 0x30A0 && r <= 0x30FF) || (r >= 0x3040 && r <= 0x309F),
        )
        .length;
    final totalRunes = text.runes.length;
    if (kanaCount > 0 && kanaCount >= totalRunes * 0.7) {
      return true;
    }

    // All-caps short word → classic SFX.
    if (lower == text && text == text.toUpperCase()) {
      // Exclude simple interjections that are dialogue ("OK", "NO").
      if (const {'ok', 'no', 'go', 'hi', 'oh'}.contains(lower)) return false;
      return true;
    }

    // Known SFX token.
    if (_sfxTokens.contains(lower)) return true;

    // Repeated letters: BOOOOM, GGGGRRRR, ドドドド.
    if (_hasRepeatedChar(text, minRepeat: 3)) return true;

    // Non-word characters (stars, hearts, symbols) → stylized SFX.
    final wordChars = RegExp(r'[a-zA-Z\u3040-\u30FF\u4E00-\u9FFF]')
        .allMatches(text)
        .length;
    if (wordChars == 0 && totalRunes >= 2) return true;

    return false;
  }

  bool _hasRepeatedChar(String text, {int minRepeat = 3}) {
    if (text.length < minRepeat) return false;
    int run = 1;
    for (int i = 1; i < text.length; i++) {
      if (text[i] == text[i - 1]) {
        run++;
        if (run >= minRepeat) return true;
      } else {
        run = 1;
      }
    }
    return false;
  }

  /// Very short labels (2-6 chars) that look like character names.
  bool _isNameTag(RegionFeatures f) {
    final text = f.text.trim();
    // "A", "B" single letters in a box → usually a name tag.
    if (text.length == 1 && RegExp(r'[A-Za-z]').hasMatch(text)) return true;
    // Short word with no trailing punctuation and not all-caps → name.
    if (text.length <= 6 &&
        !_punctuation.contains(text[text.length - 1]) &&
        !(text == text.toUpperCase() && text.length >= 4)) {
      return true;
    }
    return false;
  }

  /// Rough handwriting detector: irregular spacing / mixed-case runts.
  bool _looksHandwritten(RegionFeatures f) {
    if (f.textLength < 8) return false;

    final text = f.text;
    // Words with unusual internal capitalization ("HeLLo wOrld") →
    // more likely stylized/handwritten.
    int mixedCase = 0;
    for (final word in text.split(RegExp(r'\s+'))) {
      if (word.length < 2) continue;
      final hasUpper = word != word.toLowerCase();
      final hasLower = word != word.toUpperCase();
      if (hasUpper && hasLower) {
        // "Hello" is fine; "HeLLo" has 3+ case switches.
        int switches = 0;
        for (int i = 1; i < word.length; i++) {
          final prevUpper = word[i - 1].toUpperCase() == word[i - 1];
          final curUpper = word[i].toUpperCase() == word[i];
          if (prevUpper != curUpper) switches++;
        }
        if (switches >= 3) mixedCase++;
      }
    }
    return mixedCase >= 2;
  }
}

/// Convenience: classify by simple geometry + text (used by MangaTranslator).
MangaRegionKind classifyMangaRegion({
  required String text,
  required double left,
  required double top,
  required double right,
  required double bottom,
  double confidence = 1.0,
}) {
  final width = math.max(0.0, right - left);
  final height = math.max(0.0, bottom - top);
  final area = width * height;
  final aspectRatio = height > 0 ? width / height : 1.0;
  // Rectangular OCR boxes: solidity approximated as 1.0.
  final solidity = 1.0;

  return const MangaRegionClassifier().classify(
    RegionFeatures(
      width: width,
      height: height,
      area: area,
      aspectRatio: aspectRatio,
      solidity: solidity,
      text: text,
      confidence: confidence,
    ),
  );
}

/// Human-readable label for UI.
String mangaRegionKindLabel(MangaRegionKind kind) {
  switch (kind) {
    case MangaRegionKind.speechBalloon:
      return 'speech balloon';
    case MangaRegionKind.thoughtBalloon:
      return 'thought balloon';
    case MangaRegionKind.narrationBox:
      return 'narration box';
    case MangaRegionKind.caption:
      return 'caption';
    case MangaRegionKind.sfx:
      return 'SFX';
    case MangaRegionKind.sign:
      return 'sign';
    case MangaRegionKind.name:
      return 'name tag';
    case MangaRegionKind.ui:
      return 'UI';
    case MangaRegionKind.handwriting:
      return 'handwriting';
    case MangaRegionKind.decorative:
      return 'decorative';
    case MangaRegionKind.background:
      return 'background';
    case MangaRegionKind.unknown:
      return 'unknown';
  }
}
