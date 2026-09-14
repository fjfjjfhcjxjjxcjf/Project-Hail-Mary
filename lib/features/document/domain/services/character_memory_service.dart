import 'package:uuid/uuid.dart';
import 'package:logger/logger.dart';

import '../entities/character.dart';
import '../entities/document_analysis.dart';

final _uuid = Uuid();

/// Character Memory Service.
/// Automatically detects and remembers characters across a project.
class CharacterMemoryService {
  final Logger _logger = Logger(printer: PrettyPrinter(methodCount: 0));
  final Map<String, Character> _characters = {};

  /// Get all detected characters.
  List<Character> get characters => _characters.values.toList();

  /// Auto-detect characters from translated blocks.
  void autoDetectCharacters(DocumentAnalysis analysis) {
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
    // Extract proper nouns
    final terms = _extractProperNouns(original);
    final translatedTerms = translated != null
        ? _extractProperNouns(translated)
        : <String>[];

    for (int i = 0; i < terms.length; i++) {
      final name = terms[i];
      final existing = findCharacter(name);

      if (existing != null) {
        // Update existing character
        final updated = existing.copyWith(
          mentionCount: existing.mentionCount + 1,
          lastSeen: DateTime.now(),
          // Add translation if new
          translatedName:
              existing.translatedName.isEmpty && i < translatedTerms.length
              ? translatedTerms[i]
              : existing.translatedName,
        );
        _characters[existing.id] = updated;
      } else {
        // New character
        final character = Character(
          id: _uuid.v4(),
          name: name,
          translatedName: i < translatedTerms.length ? translatedTerms[i] : '',
          mentionCount: 1,
          firstSeen: DateTime.now(),
          lastSeen: DateTime.now(),
        );
        _characters[character.id] = character;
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
      'And',
      'But',
      'For',
      'Not',
      'You',
      'All',
      'Any',
      'Few',
      'More',
      'Most',
      'Other',
      'Some',
      'Such',
      'Than',
      'Too',
      'Very',
      'Just',
      'Also',
      'Now',
      'Then',
      'Here',
      'How',
      'Its',
    };
    return common.contains(word);
  }

  /// Find a character by name (fuzzy matching).
  Character? findCharacter(String name) {
    final normalized = name.trim().toLowerCase();

    // Exact match
    for (final c in _characters.values) {
      if (c.name.toLowerCase() == normalized) return c;
      if (c.aliases.any((a) => a.toLowerCase() == normalized)) return c;
      if (c.nicknames.any((n) => n.toLowerCase() == normalized)) return c;
    }

    // Prefix match
    for (final c in _characters.values) {
      if (c.name.toLowerCase().startsWith(normalized) ||
          normalized.startsWith(c.name.toLowerCase())) {
        return c;
      }
    }

    return null;
  }

  /// Add a character manually.
  void addCharacter(Character character) {
    _characters[character.id] = character;
  }

  /// Update character's translated name.
  void setTranslatedName(String characterId, String translatedName) {
    final c = _characters[characterId];
    if (c != null) {
      _characters[characterId] = c.copyWith(
        translatedName: translatedName,
        isNameLocked: true,
      );
    }
  }

  /// Add alias to a character.
  void addAlias(String characterId, String alias) {
    final c = _characters[characterId];
    if (c != null && !c.aliases.contains(alias)) {
      _characters[characterId] = c.copyWith(aliases: [...c.aliases, alias]);
    }
  }

  /// Add nickname to a character.
  void addNickname(String characterId, String nickname) {
    final c = _characters[characterId];
    if (c != null && !c.nicknames.contains(nickname)) {
      _characters[characterId] = c.copyWith(
        nicknames: [...c.nicknames, nickname],
      );
    }
  }

  /// Set character relationship.
  void setRelationship(
    String characterId,
    String targetName,
    String relationship,
  ) {
    final c = _characters[characterId];
    if (c != null) {
      final rels = Map<String, String>.from(c.relationships);
      rels[targetName] = relationship;
      _characters[characterId] = c.copyWith(relationships: rels);
    }
  }

  /// Get all translated names as a map.
  Map<String, String> getTranslationMap() {
    final map = <String, String>{};
    for (final c in _characters.values) {
      if (c.translatedName.isNotEmpty) {
        map[c.name] = c.translatedName;
        for (final alias in c.aliases) {
          map[alias] = c.translatedName;
        }
        for (final nick in c.nicknames) {
          map[nick] = c.translatedName;
        }
      }
    }
    return map;
  }

  /// Generate character context for AI prompts.
  String generateCharacterPrompt() {
    if (_characters.isEmpty) return '';

    final buffer = StringBuffer();
    buffer.writeln('--- CHARACTER NAMES (use these exact translations) ---');

    for (final c in _characters.values) {
      if (c.translatedName.isNotEmpty) {
        final lock = c.isNameLocked ? ' [LOCKED]' : '';
        buffer.writeln('  "${c.name}" → "${c.translatedName}"$lock');
        if (c.aliases.isNotEmpty) {
          buffer.writeln('    Aliases: ${c.aliases.join(", ")}');
        }
        if (c.nicknames.isNotEmpty) {
          buffer.writeln('    Nicknames: ${c.nicknames.join(", ")}');
        }
      }
    }

    buffer.writeln(
      '--- Use the above character name translations consistently. ---',
    );
    return buffer.toString();
  }

  /// Get statistics.
  Map<String, dynamic> getStats() {
    return {
      'totalCharacters': _characters.length,
      'namedCharacters': _characters.values
          .where((c) => c.translatedName.isNotEmpty)
          .length,
      'totalMentions': _characters.values.fold<int>(
        0,
        (sum, c) => sum + c.mentionCount,
      ),
    };
  }
}
