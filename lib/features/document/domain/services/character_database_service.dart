import 'package:uuid/uuid.dart';
import 'package:logger/logger.dart';

import '../entities/document_analysis.dart';

final _uuid = Uuid();

/// Character profile for the database.
class CharacterProfile {
  final String id;
  final String name;
  final String gender;
  final String pronouns;
  final List<String> aliases;
  final List<String> nicknames;
  final String honorific;
  final String translatedName;
  final Map<String, String> relationships;
  final int mentionCount;
  final int firstAppearancePage;
  final int lastAppearancePage;
  final String speechStyle;
  final bool isNameLocked;

  const CharacterProfile({
    required this.id,
    required this.name,
    this.gender = '',
    this.pronouns = '',
    this.aliases = const [],
    this.nicknames = const [],
    this.honorific = '',
    this.translatedName = '',
    this.relationships = const {},
    this.mentionCount = 0,
    this.firstAppearancePage = 0,
    this.lastAppearancePage = 0,
    this.speechStyle = '',
    this.isNameLocked = false,
  });
}

/// Character Database Service.
/// Automatically maintains character profiles across a project.
class CharacterDatabaseService {
  final Logger _logger = Logger(printer: PrettyPrinter(methodCount: 0));
  final Map<String, CharacterProfile> _characters = {};

  /// Auto-detect characters from document analysis.
  void autoDetect(DocumentAnalysis analysis) {
    _logger.i('Auto-detecting characters...');

    for (final page in analysis.pages) {
      for (final block in page.blocks) {
        if (block.originalText.isEmpty) continue;
        _analyzeBlock(
          block.originalText,
          block.translatedText,
          page.pageNumber,
        );
      }
    }

    _logger.i('Detected ${_characters.length} characters');
  }

  void _analyzeBlock(String original, String? translated, int pageNumber) {
    final terms = _extractProperNouns(original);

    for (final name in terms) {
      final existing = _findCharacter(name);

      if (existing != null) {
        _characters[existing.id] = CharacterProfile(
          id: existing.id,
          name: existing.name,
          gender: existing.gender,
          pronouns: existing.pronouns,
          aliases: existing.aliases,
          nicknames: existing.nicknames,
          honorific: existing.honorific,
          translatedName: existing.translatedName.isEmpty && translated != null
              ? _extractFirstProperNouns(translated) ?? ''
              : existing.translatedName,
          relationships: existing.relationships,
          mentionCount: existing.mentionCount + 1,
          firstAppearancePage: existing.firstAppearancePage,
          lastAppearancePage: pageNumber,
          speechStyle: existing.speechStyle,
          isNameLocked: existing.isNameLocked,
        );
      } else {
        final profile = CharacterProfile(
          id: _uuid.v4(),
          name: name,
          translatedName: translated != null
              ? _extractFirstProperNouns(translated) ?? ''
              : '',
          mentionCount: 1,
          firstAppearancePage: pageNumber,
          lastAppearancePage: pageNumber,
        );
        _characters[profile.id] = profile;
      }
    }
  }

  List<String> _extractProperNouns(String text) {
    final terms = <String>[];
    final words = text.split(RegExp(r'\s+'));

    for (int i = 0; i < words.length; i++) {
      final word = words[i].replaceAll(RegExp(r'[^\w]'), '');
      if (word.isEmpty || word.length < 2) continue;

      final isFirstWord =
          i == 0 || (i > 0 && words[i - 1].contains(RegExp(r'[.!?]$')));
      if (word[0] == word[0].toUpperCase() &&
          word[0] != word[0].toLowerCase() &&
          !isFirstWord) {
        if (!_isCommonWord(word)) {
          terms.add(word);
        }
      }
    }

    return terms;
  }

  String? _extractFirstProperNouns(String text) {
    final terms = _extractProperNouns(text);
    return terms.isNotEmpty ? terms.first : null;
  }

  bool _isCommonWord(String word) {
    const common = {
      'The',
      'This',
      'That',
      'There',
      'Their',
      'What',
      'When',
      'Where',
      'Which',
      'While',
      'After',
      'Before',
      'Between',
      'Under',
      'Over',
      'Into',
      'With',
      'From',
      'About',
      'Would',
      'Could',
      'Should',
      'Have',
      'Been',
      'Were',
      'Being',
      'Will',
      'Shall',
      'Can',
      'May',
      'Might',
      'Must',
    };
    return common.contains(word);
  }

  CharacterProfile? _findCharacter(String name) {
    final normalized = name.toLowerCase();
    for (final c in _characters.values) {
      if (c.name.toLowerCase() == normalized) return c;
      if (c.aliases.any((a) => a.toLowerCase() == normalized)) return c;
      if (c.nicknames.any((n) => n.toLowerCase() == normalized)) return c;
    }
    return null;
  }

  /// Get all characters.
  List<CharacterProfile> get characters => _characters.values.toList();

  /// Get translation map for all characters.
  Map<String, String> getTranslationMap() {
    final map = <String, String>{};
    for (final c in _characters.values) {
      if (c.translatedName.isNotEmpty) {
        map[c.name] = c.translatedName;
      }
    }
    return map;
  }

  /// Generate character context for AI prompts.
  String generateCharacterPrompt() {
    if (_characters.isEmpty) return '';

    final buffer = StringBuffer();
    buffer.writeln('--- CHARACTER NAMES ---');

    for (final c in _characters.values) {
      if (c.translatedName.isNotEmpty) {
        buffer.writeln('  "${c.name}" → "${c.translatedName}"');
      }
    }

    buffer.writeln('---');
    return buffer.toString();
  }
}
