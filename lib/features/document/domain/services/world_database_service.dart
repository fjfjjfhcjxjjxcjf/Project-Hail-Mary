import 'package:uuid/uuid.dart';
import 'package:logger/logger.dart';

import '../entities/document_analysis.dart';

final _uuid = Uuid();

/// Types of world entities.
enum WorldEntityType {
  place,
  country,
  organization,
  faction,
  weapon,
  magic,
  skill,
  item,
}

/// A world entity entry.
class WorldEntity {
  final String id;
  final String name;
  final WorldEntityType type;
  final String translatedName;
  final int mentionCount;
  final bool isNameLocked;

  const WorldEntity({
    required this.id,
    required this.name,
    required this.type,
    this.translatedName = '',
    this.mentionCount = 0,
    this.isNameLocked = false,
  });
}

/// World Database Service.
/// Automatically detects and maintains world-building elements.
class WorldDatabaseService {
  final Logger _logger = Logger(printer: PrettyPrinter(methodCount: 0));
  final Map<String, WorldEntity> _entities = {};

  /// Patterns for detecting world entities.
  static const Map<WorldEntityType, List<String>> _patterns = {
    WorldEntityType.weapon: [
      'sword',
      'blade',
      'dagger',
      'bow',
      'arrow',
      'staff',
      'wand',
      'gun',
      'rifle',
      'blade',
    ],
    WorldEntityType.magic: [
      'magic',
      'spell',
      'enchant',
      'curse',
      'power',
      'ability',
      'aura',
      'mana',
    ],
    WorldEntityType.skill: [
      'technique',
      'style',
      'form',
      'stance',
      'art',
      'martial',
    ],
    WorldEntityType.item: [
      'ring',
      'amulet',
      'potion',
      'artifact',
      'relic',
      'tome',
      'scroll',
    ],
    WorldEntityType.faction: [
      'guild',
      'order',
      'clan',
      'sect',
      'army',
      'rebellion',
      'council',
    ],
  };

  /// Auto-detect world entities from document.
  void autoDetect(DocumentAnalysis analysis) {
    _logger.i('Auto-detecting world entities...');

    for (final page in analysis.pages) {
      for (final block in page.blocks) {
        if (block.originalText.isEmpty) continue;
        _analyzeBlock(block.originalText, block.translatedText);
      }
    }

    _logger.i('Detected ${_entities.length} world entities');
  }

  void _analyzeBlock(String original, String? translated) {
    final words = original.split(RegExp(r'\s+'));

    for (final word in words) {
      final clean = word.replaceAll(RegExp(r'[^\w]'), '').toLowerCase();
      if (clean.isEmpty) continue;

      // Check against patterns
      for (final entry in _patterns.entries) {
        if (entry.value.any((pattern) => clean.contains(pattern))) {
          // This might be a world entity - check if it's a proper noun context
          if (word[0] == word[0].toUpperCase() && word.length > 3) {
            _addEntity(word, entry.key, translated);
          }
        }
      }
    }
  }

  void _addEntity(String name, WorldEntityType type, String? translated) {
    final existing = _entities.values.where((e) => e.name == name).firstOrNull;

    if (existing != null) {
      _entities[existing.id] = WorldEntity(
        id: existing.id,
        name: existing.name,
        type: existing.type,
        translatedName: existing.translatedName.isEmpty && translated != null
            ? translated
            : existing.translatedName,
        mentionCount: existing.mentionCount + 1,
        isNameLocked: existing.isNameLocked,
      );
    } else {
      final entity = WorldEntity(
        id: _uuid.v4(),
        name: name,
        type: type,
        translatedName: translated ?? '',
        mentionCount: 1,
      );
      _entities[entity.id] = entity;
    }
  }

  /// Get all entities by type.
  List<WorldEntity> getEntitiesByType(WorldEntityType type) {
    return _entities.values.where((e) => e.type == type).toList();
  }

  /// Get all entities.
  List<WorldEntity> get entities => _entities.values.toList();

  /// Generate world context for AI prompts.
  String generateWorldPrompt() {
    if (_entities.isEmpty) return '';

    final buffer = StringBuffer();
    buffer.writeln('--- WORLD ENTITIES ---');

    for (final entity in _entities.values) {
      if (entity.translatedName.isNotEmpty) {
        buffer.writeln(
          '  ${entity.type.name}: "${entity.name}" → "${entity.translatedName}"',
        );
      }
    }

    buffer.writeln('---');
    return buffer.toString();
  }
}
