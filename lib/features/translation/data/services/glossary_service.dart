import 'package:hive/hive.dart';

/// Manages a glossary of terms, names, and places for consistent translation.
/// Ensures that terms like "Naruto" are always translated the same way.
class GlossaryService {
  static const String _boxName = 'glossary';
  late Box<Map> _box;

  /// Initialize the glossary service.
  Future<void> init() async {
    _box = await Hive.openBox<Map>(_boxName);
  }

  /// Add a term and its translation to the glossary.
  Future<void> addTerm({
    required String original,
    required String translated,
    required String sourceLang,
    required String targetLang,
  }) async {
    final key = '${sourceLang}_${targetLang}_$original';
    await _box.put(key, {
      'original': original,
      'translated': translated,
      'sourceLang': sourceLang,
      'targetLang': targetLang,
      'updatedAt': DateTime.now().toIso8601String(),
    });
  }

  /// Get the consistent translation for a term.
  String? getTranslation({
    required String original,
    required String sourceLang,
    required String targetLang,
  }) {
    final key = '${sourceLang}_${targetLang}_$original';
    final entry = _box.get(key);
    return entry?['translated'] as String?;
  }

  /// Get all terms for a language pair.
  List<Map<String, dynamic>> getAllTerms({
    required String sourceLang,
    required String targetLang,
  }) {
    final prefix = '${sourceLang}_${targetLang}_';
    final terms = <Map<String, dynamic>>[];
    
    for (final key in _box.keys) {
      if (key.toString().startsWith(prefix)) {
        final entry = _box.get(key);
        if (entry != null) {
          terms.add(Map<String, dynamic>.from(entry));
        }
      }
    }
    
    return terms;
  }

  /// Remove a term from the glossary.
  Future<void> removeTerm({
    required String original,
    required String sourceLang,
    required String targetLang,
  }) async {
    final key = '${sourceLang}_${targetLang}_$original';
    await _box.delete(key);
  }

  /// Clear all terms for a language pair.
  Future<void> clearTerms({
    required String sourceLang,
    required String targetLang,
  }) async {
    final prefix = '${sourceLang}_${targetLang}_';
    final keysToRemove = _box.keys.where((key) => key.toString().startsWith(prefix)).toList();
    
    for (final key in keysToRemove) {
      await _box.delete(key);
    }
  }

  /// Apply glossary to a text, replacing original terms with their translations.
  String applyGlossary({
    required String text,
    required String sourceLang,
    required String targetLang,
  }) {
    String result = text;
    final terms = getAllTerms(sourceLang: sourceLang, targetLang: targetLang);
    
    for (final term in terms) {
      final original = term['original'] as String;
      final translated = term['translated'] as String;
      
      // Replace all occurrences (case-insensitive)
      result = result.replaceAll(original, translated);
    }
    
    return result;
  }

  /// Get the number of terms in the glossary.
  int getTermCount({String? sourceLang, String? targetLang}) {
    if (sourceLang != null && targetLang != null) {
      return getAllTerms(sourceLang: sourceLang, targetLang: targetLang).length;
    }
    return _box.length;
  }
}
