import 'dart:convert';
import 'package:hive/hive.dart';
import 'package:logger/logger.dart';

/// Translation Memory service for caching and consistency.
class TranslationMemoryService {
  final Logger _logger = Logger(printer: PrettyPrinter(methodCount: 0));
  static const String _cacheBoxName = 'translation_memory_cache';
  static const String _glossaryBoxName = 'translation_glossary';
  static const String _characterBoxName = 'translation_characters';
  static const int _maxCacheSize = 10000;
  static const Duration _cacheExpiry = Duration(days: 30);

  Box<Map>? _cacheBox;
  Box<Map>? _glossaryBox;
  Box<Map>? _characterBox;

  /// Initialize translation memory.
  Future<void> init() async {
    try {
      _cacheBox = await Hive.openBox<Map>(_cacheBoxName);
      _glossaryBox = await Hive.openBox<Map>(_glossaryBoxName);
      _characterBox = await Hive.openBox<Map>(_characterBoxName);
      _logger.i('TranslationMemory initialized');
    } catch (e) {
      _logger.e('Failed to initialize TranslationMemory: $e');
    }
  }

  /// Get cached translation if available.
  Future<String?> getCached({
    required String sourceText,
    required String sourceLang,
    required String targetLang,
  }) async {
    if (_cacheBox == null) return null;

    final key = _generateCacheKey(sourceText, sourceLang, targetLang);
    final cached = _cacheBox!.get(key);

    if (cached != null) {
      final timestamp = cached['timestamp'] as DateTime?;
      if (timestamp != null && DateTime.now().difference(timestamp) < _cacheExpiry) {
        _logger.d('Translation cache hit for: ${sourceText.substring(0, sourceText.length.clamp(0, 50))}...');
        return cached['translation'] as String?;
      }
    }

    return null;
  }

  /// Cache a translation.
  Future<void> cache({
    required String sourceText,
    required String sourceLang,
    required String targetLang,
    required String translation,
  }) async {
    if (_cacheBox == null) return;

    // Evict old entries if cache is full
    if (_cacheBox!.length >= _maxCacheSize) {
      await _evictOldEntries();
    }

    final key = _generateCacheKey(sourceText, sourceLang, targetLang);
    await _cacheBox!.put(key, {
      'source': sourceText,
      'translation': translation,
      'sourceLang': sourceLang,
      'targetLang': targetLang,
      'timestamp': DateTime.now(),
    });
  }

  /// Get glossary for a specific language pair.
  Map<String, String> getGlossary(String sourceLang, String targetLang) {
    if (_glossaryBox == null) return {};

    final key = '${sourceLang}_$targetLang';
    final glossary = _glossaryBox!.get(key);
    if (glossary == null) return {};

    return glossary.map((k, v) => MapEntry(k, v.toString()));
  }

  /// Add glossary term.
  Future<void> addGlossaryTerm({
    required String sourceLang,
    required String targetLang,
    required String sourceTerm,
    required String targetTerm,
  }) async {
    if (_glossaryBox == null) return;

    final key = '${sourceLang}_$targetLang';
    final glossary = Map<String, String>.from(
      (_glossaryBox!.get(key) ?? {}).map((k, v) => MapEntry(k, v.toString())),
    );

    glossary[sourceTerm] = targetTerm;
    await _glossaryBox!.put(key, glossary);
  }

  /// Remove glossary term.
  Future<void> removeGlossaryTerm({
    required String sourceLang,
    required String targetLang,
    required String sourceTerm,
  }) async {
    if (_glossaryBox == null) return;

    final key = '${sourceLang}_$targetLang';
    final glossary = Map<String, String>.from(
      (_glossaryBox!.get(key) ?? {}).map((k, v) => MapEntry(k, v.toString())),
    );

    glossary.remove(sourceTerm);
    await _glossaryBox!.put(key, glossary);
  }

  /// Get character name mappings.
  Map<String, String> getCharacterNames(String projectName) {
    if (_characterBox == null) return {};

    final names = _characterBox!.get(projectName);
    if (names == null) return {};

    return names.map((k, v) => MapEntry(k, v.toString()));
  }

  /// Add character name mapping.
  Future<void> addCharacterName({
    required String projectName,
    required String originalName,
    required String translatedName,
  }) async {
    if (_characterBox == null) return;

    final names = Map<String, String>.from(
      (_characterBox!.get(projectName) ?? {}).map((k, v) => MapEntry(k, v.toString())),
    );

    names[originalName] = translatedName;
    await _characterBox!.put(projectName, names);
  }

  /// Remove character name mapping.
  Future<void> removeCharacterName({
    required String projectName,
    required String originalName,
  }) async {
    if (_characterBox == null) return;

    final names = Map<String, String>.from(
      (_characterBox!.get(projectName) ?? {}).map((k, v) => MapEntry(k, v.toString())),
    );

    names.remove(originalName);
    await _characterBox!.put(projectName, names);
  }

  /// Clear all translation memory.
  Future<void> clearAll() async {
    await _cacheBox?.clear();
    await _glossaryBox?.clear();
    await _characterBox?.clear();
    _logger.i('TranslationMemory cleared');
  }

  /// Clear cache only.
  Future<void> clearCache() async {
    await _cacheBox?.clear();
    _logger.i('Translation cache cleared');
  }

  /// Get cache statistics.
  Map<String, dynamic> getStats() {
    return {
      'cacheSize': _cacheBox?.length ?? 0,
      'glossarySize': _glossaryBox?.length ?? 0,
      'characterSize': _characterBox?.length ?? 0,
    };
  }

  String _generateCacheKey(String source, String sourceLang, String targetLang) {
    final content = '$source|$sourceLang|$targetLang';
    // Simple hash for cache key
    var hash = 0;
    for (int i = 0; i < content.length; i++) {
      hash = ((hash << 5) - hash + content.codeUnitAt(i)) & 0xFFFFFFFF;
    }
    return 'cache_${hash.toRadixString(16)}';
  }

  Future<void> _evictOldEntries() async {
    if (_cacheBox == null || _cacheBox!.length < _maxCacheSize) return;

    final entries = _cacheBox!.toMap().entries.toList();
    entries.sort((a, b) {
      final aTime = (a.value as Map)['timestamp'] as DateTime? ?? DateTime(2000);
      final bTime = (b.value as Map)['timestamp'] as DateTime? ?? DateTime(2000);
      return aTime.compareTo(bTime);
    });

    // Remove oldest 10%
    final toRemove = entries.take(entries.length ~/ 10).map((e) => e.key).toList();
    await _cacheBox!.deleteAll(toRemove);
    _logger.d('Evicted ${toRemove.length} old cache entries');
  }
}
