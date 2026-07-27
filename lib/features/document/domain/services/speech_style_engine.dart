import 'package:logger/logger.dart';
import '../entities/document_block.dart';
import '../entities/document_analysis.dart';

/// Speech styles for characters.
enum SpeechStyle {
  formal,
  rude,
  child,
  oldMan,
  noble,
  villain,
  shonen,
  tsundere,
  kuudere,
  yandere,
  auto,
}

/// Speech Style Engine.
/// Ensures each character maintains consistent speech patterns.
class SpeechStyleEngine {
  final Logger _logger = Logger(printer: PrettyPrinter(methodCount: 0));
  final Map<String, SpeechStyle> _characterStyles = {};

  /// Detect speech style for a text block.
  SpeechStyle detectStyle(String text) {
    final lower = text.toLowerCase();

    // Child-like speech
    if (lower.contains('nya') || lower.contains('uwu') || lower.contains('owo') ||
        text.split('').where((c) => c == '!').length > 2) {
      return SpeechStyle.child;
    }

    // Rude speech
    if (lower.contains('damn') || lower.contains('hell') || lower.contains('stupid') ||
        lower.contains('idiot') || lower.contains('shut up')) {
      return SpeechStyle.rude;
    }

    // Formal speech
    if (lower.contains('therefore') || lower.contains('furthermore') ||
        lower.contains('i shall') || lower.contains('i would')) {
      return SpeechStyle.formal;
    }

    // Noble speech
    if (lower.contains('i claim') || lower.contains('by my honor') ||
        lower.contains('i decree') || lower.contains('noble')) {
      return SpeechStyle.noble;
    }

    // Villain speech
    if (lower.contains('fool') || lower.contains('pathetic') ||
        lower.contains('destroy') || lower.contains('bow down')) {
      return SpeechStyle.villain;
    }

    // Old man speech
    if (lower.contains('young') || lower.contains('back in my day') ||
        lower.contains('hmm') || lower.contains('grumble')) {
      return SpeechStyle.oldMan;
    }

    return SpeechStyle.auto;
  }

  /// Get style instructions for AI prompts.
  String getStyleInstructions(SpeechStyle style) {
    switch (style) {
      case SpeechStyle.formal:
        return 'Use formal, polite language. Complete sentences. No contractions.';
      case SpeechStyle.rude:
        return 'Use crude, impolite language. Short sentences. Disrespectful tone.';
      case SpeechStyle.child:
        return 'Use simple, childlike language. Short words. Excited tone. Add exclamations.';
      case SpeechStyle.oldMan:
        return 'Use wise, experienced tone. Slightly archaic language. Reflective.';
      case SpeechStyle.noble:
        return 'Use dignified, noble language. Formal but not stiff. Authoritative.';
      case SpeechStyle.villain:
        return 'Use menacing, threatening language. Dark humor. Condescending.';
      case SpeechStyle.shonen:
        return 'Use energetic, determined speech. Exclamation marks. Fighting spirit.';
      case SpeechStyle.tsundere:
        return 'Use tsundere speech patterns. Initially cold/hostile but caring underneath. Use "b-baka" type patterns.';
      case SpeechStyle.kuudere:
        return 'Use kuudere speech patterns. Cold, emotionless on surface. Minimal words.';
      case SpeechStyle.yandere:
        return 'Use yandere speech patterns. Obsessive love. Alternating sweet and threatening.';
      default:
        return '';
    }
  }

  /// Assign speech style to a character.
  void setCharacterStyle(String characterName, SpeechStyle style) {
    _characterStyles[characterName] = style;
  }

  /// Get speech style for a character.
  SpeechStyle? getCharacterStyle(String characterName) {
    return _characterStyles[characterName];
  }

  /// Generate speech style prompt for a block.
  String generateStyleContext({
    required String? speakerName,
    required String text,
  }) {
    if (speakerName == null) return '';

    // Check if we know this character's style
    final knownStyle = _characterStyles[speakerName];
    if (knownStyle != null && knownStyle != SpeechStyle.auto) {
      return '\n--- Speaker: $speakerName (${knownStyle.name} style) ---\n${getStyleInstructions(knownStyle)}\n';
    }

    // Auto-detect from text
    final detected = detectStyle(text);
    if (detected != SpeechStyle.auto) {
      _characterStyles[speakerName] = detected;
      return '\n--- Speaker: $speakerName (${detected.name} style) ---\n${getStyleInstructions(detected)}\n';
    }

    return '';
  }
}
