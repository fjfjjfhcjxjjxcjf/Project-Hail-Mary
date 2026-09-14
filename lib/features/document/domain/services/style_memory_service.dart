import 'package:logger/logger.dart';

import '../entities/style.dart';
import '../entities/document_analysis.dart';

/// Style Memory Service.
/// Detects and maintains writing style consistency across a project.
class StyleMemoryService {
  final Logger _logger = Logger(printer: PrettyPrinter(methodCount: 0));
  StyleProfile? _profile;

  /// Get current style profile.
  StyleProfile? get profile => _profile;

  /// Detect style from document analysis.
  StyleDetectionResult detectStyle(DocumentAnalysis analysis) {
    _logger.i('Detecting writing style...');

    final scores = <String, double>{};
    final indicators = <String>[];

    // Combine all text for analysis
    final allText = analysis.pages
        .expand((p) => p.blocks)
        .map((b) => b.text)
        .join('\n');

    // Detect based on indicators
    scores['formal'] = _scoreFormal(allText);
    scores['casual'] = _scoreCasual(allText);
    scores['literary'] = _scoreLiterary(allText);
    scores['manga'] = _scoreManga(allText);
    scores['comedy'] = _scoreComedy(allText);
    scores['horror'] = _scoreHorror(allText);
    scores['sciFi'] = _scoreSciFi(allText);
    scores['darkFantasy'] = _scoreDarkFantasy(allText);

    // Find primary style
    String primaryStyle = 'auto';
    double maxScore = 0;
    for (final entry in scores.entries) {
      if (entry.value > maxScore) {
        maxScore = entry.value;
        primaryStyle = entry.key;
      }
    }

    // Add indicators
    if (scores['manga']! > 0.3)
      indicators.add('Contains dialogue-heavy content');
    if (scores['formal']! > 0.5) indicators.add('Formal register detected');
    if (scores['casual']! > 0.5) indicators.add('Casual language detected');
    if (scores['literary']! > 0.5) indicators.add('Literary prose detected');
    if (scores['horror']! > 0.3) indicators.add('Horror/dark themes detected');

    final style = _mapStringToStyle(primaryStyle);
    final result = StyleDetectionResult(
      primaryStyle: style,
      confidence: maxScore.clamp(0.0, 1.0),
      allScores: scores,
      indicators: indicators,
    );

    // Update profile
    _profile = StyleProfile(
      projectId: '',
      detectedStyle: style,
      appliedStyle: style,
      confidence: maxScore.clamp(0.0, 1.0),
      styleScores: scores,
      detectedAt: DateTime.now(),
    );

    _logger.i(
      'Detected style: $primaryStyle (confidence: ${maxScore.toStringAsFixed(2)})',
    );
    return result;
  }

  WritingStyle _mapStringToStyle(String style) {
    switch (style) {
      case 'formal':
        return WritingStyle.formal;
      case 'casual':
        return WritingStyle.casual;
      case 'literary':
        return WritingStyle.literary;
      case 'manga':
        return WritingStyle.manga;
      case 'comedy':
        return WritingStyle.comedy;
      case 'horror':
        return WritingStyle.horror;
      case 'sciFi':
        return WritingStyle.sciFi;
      case 'darkFantasy':
        return WritingStyle.darkFantasy;
      default:
        return WritingStyle.auto;
    }
  }

  double _scoreFormal(String text) {
    int score = 0;
    final formalIndicators = [
      'furthermore',
      'consequently',
      'therefore',
      'nevertheless',
      'moreover',
      'henceforth',
      'accordingly',
      'whereas',
    ];
    for (final indicator in formalIndicators) {
      if (text.toLowerCase().contains(indicator)) score++;
    }
    // Check sentence length (formal tends to have longer sentences)
    final sentences = text.split(RegExp(r'[.!?]+'));
    final avgLength = sentences.isNotEmpty
        ? sentences
                  .map((s) => s.split(RegExp(r'\s+')).length)
                  .reduce((a, b) => a + b) /
              sentences.length
        : 0;
    if (avgLength > 15) score += 2;
    return (score / 8).clamp(0.0, 1.0);
  }

  double _scoreCasual(String text) {
    int score = 0;
    final casualIndicators = [
      'gonna',
      'wanna',
      'hey',
      'yeah',
      'nah',
      'dude',
      'lol',
      'omg',
      'btw',
      'tbh',
    ];
    for (final indicator in casualIndicators) {
      if (text.toLowerCase().contains(indicator)) score++;
    }
    // Short sentences suggest casual
    final sentences = text.split(RegExp(r'[.!?]+'));
    final avgLength = sentences.isNotEmpty
        ? sentences
                  .map((s) => s.split(RegExp(r'\s+')).length)
                  .reduce((a, b) => a + b) /
              sentences.length
        : 0;
    if (avgLength < 10) score += 2;
    return (score / 8).clamp(0.0, 1.0);
  }

  double _scoreLiterary(String text) {
    int score = 0;
    final literaryIndicators = [
      'whispered',
      'murmured',
      'gazed',
      'sighed',
      'trembled',
      'glistened',
      'enchanting',
      'melancholy',
    ];
    for (final indicator in literaryIndicators) {
      if (text.toLowerCase().contains(indicator)) score++;
    }
    return (score / 8).clamp(0.0, 1.0);
  }

  double _scoreManga(String text) {
    int score = 0;
    final mangaIndicators = ['!', '?!', '...', '-'];
    for (final indicator in mangaIndicators) {
      if (text.contains(indicator)) score++;
    }
    // Dialogue heavy
    if (text.split('"').length > 5) score += 2;
    return (score / 8).clamp(0.0, 1.0);
  }

  double _scoreComedy(String text) {
    int score = 0;
    final comedyIndicators = [
      'laughed',
      'chuckled',
      'grinned',
      'snickered',
      'hilarious',
      'funny',
      'joke',
    ];
    for (final indicator in comedyIndicators) {
      if (text.toLowerCase().contains(indicator)) score++;
    }
    return (score / 8).clamp(0.0, 1.0);
  }

  double _scoreHorror(String text) {
    int score = 0;
    final horrorIndicators = [
      'darkness',
      'shadow',
      'screamed',
      'blood',
      'horror',
      'terrified',
      'monster',
      'ghost',
      'dead',
    ];
    for (final indicator in horrorIndicators) {
      if (text.toLowerCase().contains(indicator)) score++;
    }
    return (score / 8).clamp(0.0, 1.0);
  }

  double _scoreSciFi(String text) {
    int score = 0;
    final sciFiIndicators = [
      'spaceship',
      'alien',
      'android',
      'laser',
      'planet',
      'galaxy',
      'cyber',
      'robot',
      'quantum',
    ];
    for (final indicator in sciFiIndicators) {
      if (text.toLowerCase().contains(indicator)) score++;
    }
    return (score / 8).clamp(0.0, 1.0);
  }

  double _scoreDarkFantasy(String text) {
    int score = 0;
    final darkIndicators = [
      'dark',
      'shadow',
      'curse',
      'death',
      'evil',
      'demon',
      'wraith',
      'doom',
      'corruption',
    ];
    for (final indicator in darkIndicators) {
      if (text.toLowerCase().contains(indicator)) score++;
    }
    return (score / 8).clamp(0.0, 1.0);
  }

  /// Set applied style (user override).
  void setAppliedStyle(WritingStyle style) {
    if (_profile != null) {
      _profile = _profile!.copyWith(appliedStyle: style);
    }
  }

  /// Generate style context for AI prompts.
  String generateStylePrompt() {
    if (_profile == null) return '';

    final style = _profile!.appliedStyle;
    if (style == WritingStyle.auto) return '';

    return '''
--- WRITING STYLE (maintain this throughout) ---
Style: ${style.name}
${_getStyleInstructions(style)}
--- Maintain this writing style consistently. ---
''';
  }

  String _getStyleInstructions(WritingStyle style) {
    switch (style) {
      case WritingStyle.formal:
        return 'Use formal register. Professional language. No contractions.';
      case WritingStyle.casual:
        return 'Use casual, conversational language. Contractions OK. Natural speech patterns.';
      case WritingStyle.literary:
        return 'Use literary prose. Beautiful, flowing language. Rich descriptions.';
      case WritingStyle.manga:
        return 'Use manga-style dialogue. Short, punchy. Expressive. Sound effects.';
      case WritingStyle.lightNovel:
        return 'Use light novel style. First-person perspective. Casual but descriptive.';
      case WritingStyle.movieSubtitle:
        return 'Use subtitle style. Concise. Natural speech. No narration.';
      case WritingStyle.darkFantasy:
        return 'Use dark, atmospheric language. Gothic tone. Heavy descriptions.';
      case WritingStyle.comedy:
        return 'Use comedic timing. Humor. Wordplay. Light-hearted tone.';
      case WritingStyle.horror:
        return 'Use horror atmosphere. Tension. Fear. Unease. Dark imagery.';
      case WritingStyle.sciFi:
        return 'Use sci-fi terminology. Technical but accessible. Futuristic tone.';
      default:
        return '';
    }
  }
}
