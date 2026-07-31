import 'dart:convert';
import 'package:hive/hive.dart';

/// Translation Memory entry.
/// Stores source text → target text mappings for leveraging previous translations.
class TmEntry {
  final String id;
  final String sourceText;
  final String targetText;
  final String sourceLang;
  final String targetLang;
  final String? characterName; // For manga consistency
  final String? documentId;
  final double confidence;
  final DateTime createdAt;
  final DateTime lastUsedAt;
  final int useCount;
  
  const TmEntry({
    required this.id,
    required this.sourceText,
    required this.targetText,
    required this.sourceLang,
    required this.targetLang,
    this.characterName,
    this.documentId,
    this.confidence = 1.0,
    required this.createdAt,
    required this.lastUsedAt,
    this.useCount = 0,
  });
  
  /// Convert to JSON for storage.
  Map<String, dynamic> toJson() => {
    'id': id,
    'sourceText': sourceText,
    'targetText': targetText,
    'sourceLang': sourceLang,
    'targetLang': targetLang,
    'characterName': characterName,
    'documentId': documentId,
    'confidence': confidence,
    'createdAt': createdAt.toIso8601String(),
    'lastUsedAt': lastUsedAt.toIso8601String(),
    'useCount': useCount,
  };
  
  /// Create from JSON.
  factory TmEntry.fromJson(Map<String, dynamic> json) => TmEntry(
    id: json['id'] as String,
    sourceText: json['sourceText'] as String,
    targetText: json['targetText'] as String,
    sourceLang: json['sourceLang'] as String,
    targetLang: json['targetLang'] as String,
    characterName: json['characterName'] as String?,
    documentId: json['documentId'] as String?,
    confidence: (json['confidence'] as num).toDouble(),
    createdAt: DateTime.parse(json['createdAt'] as String),
    lastUsedAt: DateTime.parse(json['lastUsedAt'] as String),
    useCount: json['useCount'] as int? ?? 0,
  );
}

/// Fuzzy match result.
class FuzzyMatch {
  final TmEntry entry;
  final double similarity; // 0.0 - 1.0
  final MatchType type;
  
  const FuzzyMatch({
    required this.entry,
    required this.similarity,
    required this.type,
  });
}

/// Type of match.
enum MatchType {
  exact,      // 100% match
  fuzzy,      // 80-99% match
  partial,    // 50-79% match
  context,    // Same character/context
}

/// Translation Memory Service.
/// Stores and leverages previous translations (CAT tool feature).
/// 
/// Features:
/// - Store every translation with source text, target text, context
/// - Fuzzy match: Find similar previous translations
/// - Leverage: Before calling AI, check TM first
/// - Consistency: Same source → same translation (unless context differs)
class TranslationMemoryService {
  static const String _boxName = 'translation_memory';
  late Box<String> _box;
  
  /// Initialize the service.
  Future<void> init() async {
    _box = await Hive.openBox<String>(_boxName);
  }
  
  /// Store a translation in memory.
  Future<void> store({
    required String sourceText,
    required String targetText,
    required String sourceLang,
    required String targetLang,
    String? characterName,
    String? documentId,
    double confidence = 1.0,
  }) async {
    final id = _generateId(sourceText, targetText, sourceLang, targetLang);
    final now = DateTime.now();
    
    // Check if entry already exists
    final existing = _getEntry(id);
    if (existing != null) {
      // Update existing entry
      final updated = TmEntry(
        id: id,
        sourceText: sourceText,
        targetText: targetText,
        sourceLang: sourceLang,
        targetLang: targetLang,
        characterName: characterName,
        documentId: documentId,
        confidence: confidence,
        createdAt: existing.createdAt,
        lastUsedAt: now,
        useCount: existing.useCount + 1,
      );
      await _box.put(id, jsonEncode(updated.toJson()));
    } else {
      // Create new entry
      final entry = TmEntry(
        id: id,
        sourceText: sourceText,
        targetText: targetText,
        sourceLang: sourceLang,
        targetLang: targetLang,
        characterName: characterName,
        documentId: documentId,
        confidence: confidence,
        createdAt: now,
        lastUsedAt: now,
        useCount: 1,
      );
      await _box.put(id, jsonEncode(entry.toJson()));
    }
  }
  
  /// Find exact match for source text.
  TmEntry? findExact({
    required String sourceText,
    required String sourceLang,
    required String targetLang,
    String? characterName,
  }) {
    for (final key in _box.keys) {
      final entry = _getEntry(key.toString());
      if (entry == null) continue;
      
      if (entry.sourceText == sourceText &&
          entry.sourceLang == sourceLang &&
          entry.targetLang == targetLang) {
        // Check character context if provided
        if (characterName != null && entry.characterName != null) {
          if (entry.characterName != characterName) continue;
        }
        
        return entry;
      }
    }
    return null;
  }
  
  /// Find fuzzy matches for source text.
  /// Returns matches sorted by similarity (highest first).
  List<FuzzyMatch> findFuzzy({
    required String sourceText,
    required String sourceLang,
    required String targetLang,
    String? characterName,
    double minSimilarity = 0.8,
    int maxResults = 5,
  }) {
    final matches = <FuzzyMatch>[];
    
    for (final key in _box.keys) {
      final entry = _getEntry(key.toString());
      if (entry == null) continue;
      
      if (entry.sourceLang != sourceLang || entry.targetLang != targetLang) {
        continue;
      }
      
      // Check character context if provided
      if (characterName != null && entry.characterName != null) {
        if (entry.characterName != characterName) continue;
      }
      
      // Calculate similarity
      final similarity = _calculateSimilarity(sourceText, entry.sourceText);
      
      if (similarity >= minSimilarity) {
        final type = similarity >= 0.99 ? MatchType.exact :
                     similarity >= 0.8 ? MatchType.fuzzy :
                     MatchType.partial;
        
        matches.add(FuzzyMatch(
          entry: entry,
          similarity: similarity,
          type: type,
        ));
      }
    }
    
    // Sort by similarity (highest first)
    matches.sort((a, b) => b.similarity.compareTo(a.similarity));
    
    return matches.take(maxResults).toList();
  }
  
  /// Leverage translation memory.
  /// Returns the best translation if found, null otherwise.
  String? leverage({
    required String sourceText,
    required String sourceLang,
    required String targetLang,
    String? characterName,
    double minConfidence = 0.8,
  }) {
    // Try exact match first
    final exact = findExact(
      sourceText: sourceText,
      sourceLang: sourceLang,
      targetLang: targetLang,
      characterName: characterName,
    );
    
    if (exact != null && exact.confidence >= minConfidence) {
      return exact.targetText;
    }
    
    // Try fuzzy match
    final fuzzy = findFuzzy(
      sourceText: sourceText,
      sourceLang: sourceLang,
      targetLang: targetLang,
      characterName: characterName,
      minSimilarity: 0.9,
    );
    
    if (fuzzy.isNotEmpty && fuzzy.first.similarity >= 0.9) {
      return fuzzy.first.entry.targetText;
    }
    
    return null;
  }
  
  /// Get cached translation (alias for leverage).
  Future<String?> getCached({
    required String sourceText,
    required String sourceLang,
    required String targetLang,
  }) async {
    return leverage(
      sourceText: sourceText,
      sourceLang: sourceLang,
      targetLang: targetLang,
    );
  }
  
  /// Cache a translation (alias for store).
  Future<void> cache({
    required String sourceText,
    required String sourceLang,
    required String targetLang,
    required String translation,
  }) async {
    await store(
      sourceText: sourceText,
      targetText: translation,
      sourceLang: sourceLang,
      targetLang: targetLang,
    );
  }
  
  /// Get statistics about the translation memory.
  TmStats getStats() {
    int totalEntries = 0;
    int exactMatches = 0;
    int fuzzyMatches = 0;
    
    for (final key in _box.keys) {
      final entry = _getEntry(key.toString());
      if (entry == null) continue;
      
      totalEntries++;
      if (entry.useCount > 1) {
        exactMatches++;
      }
    }
    
    return TmStats(
      totalEntries: totalEntries,
      exactMatches: exactMatches,
      fuzzyMatches: fuzzyMatches,
    );
  }
  
  /// Clear old entries (older than specified days).
  Future<void> clearOld({int daysOld = 90}) async {
    final cutoff = DateTime.now().subtract(Duration(days: daysOld));
    final keysToRemove = <String>[];
    
    for (final key in _box.keys) {
      final entry = _getEntry(key.toString());
      if (entry == null) continue;
      
      if (entry.lastUsedAt.isBefore(cutoff)) {
        keysToRemove.add(key.toString());
      }
    }
    
    for (final key in keysToRemove) {
      await _box.delete(key);
    }
  }
  
  /// Export translation memory as JSON.
  String exportJson() {
    final entries = <Map<String, dynamic>>[];
    
    for (final key in _box.keys) {
      final entry = _getEntry(key.toString());
      if (entry != null) {
        entries.add(entry.toJson());
      }
    }
    
    return jsonEncode(entries);
  }
  
  /// Import translation memory from JSON.
  Future<void> importJson(String json) async {
    final entries = jsonDecode(json) as List<dynamic>;
    
    for (final entryJson in entries) {
      final entry = TmEntry.fromJson(entryJson as Map<String, dynamic>);
      await _box.put(entry.id, jsonEncode(entry.toJson()));
    }
  }
  
  TmEntry? _getEntry(String key) {
    final json = _box.get(key);
    if (json == null) return null;
    
    try {
      return TmEntry.fromJson(jsonDecode(json) as Map<String, dynamic>);
    } catch (e) {
      return null;
    }
  }
  
  String _generateId(String source, String target, String sourceLang, String targetLang) {
    final content = '$source|$target|$sourceLang|$targetLang';
    return content.hashCode.toString();
  }
  
  /// Calculate similarity between two strings (Levenshtein distance based).
  double _calculateSimilarity(String a, String b) {
    if (a == b) return 1.0;
    if (a.isEmpty || b.isEmpty) return 0.0;
    
    final aLower = a.toLowerCase();
    final bLower = b.toLowerCase();
    
    if (aLower == bLower) return 1.0;
    
    // Levenshtein distance
    final matrix = List.generate(
      aLower.length + 1,
      (i) => List.generate(bLower.length + 1, (j) => 0),
    );
    
    for (int i = 0; i <= aLower.length; i++) {
      matrix[i][0] = i;
    }
    for (int j = 0; j <= bLower.length; j++) {
      matrix[0][j] = j;
    }
    
    for (int i = 1; i <= aLower.length; i++) {
      for (int j = 1; j <= bLower.length; j++) {
        final cost = aLower[i - 1] == bLower[j - 1] ? 0 : 1;
        matrix[i][j] = [
          matrix[i - 1][j] + 1,
          matrix[i][j - 1] + 1,
          matrix[i - 1][j - 1] + cost,
        ].reduce((a, b) => a < b ? a : b);
      }
    }
    
    final distance = matrix[aLower.length][bLower.length];
    final maxLength = aLower.length > bLower.length ? aLower.length : bLower.length;
    
    return 1.0 - (distance / maxLength);
  }
}

/// Translation Memory statistics.
class TmStats {
  final int totalEntries;
  final int exactMatches;
  final int fuzzyMatches;
  
  const TmStats({
    required this.totalEntries,
    required this.exactMatches,
    required this.fuzzyMatches,
  });
}
