import 'dart:convert';
import 'package:hive/hive.dart';

/// Terminology entry.
/// Stores character names, technical terms, and custom vocabulary.
class TermEntry {
  final String id;
  final String sourceTerm;
  final String targetTerm;
  final String sourceLang;
  final String targetLang;
  final TermType type;
  final String? context; // Additional context (e.g., "character name", "technical term")
  final int priority; // Higher priority = always use this translation
  final DateTime createdAt;
  final DateTime lastUsedAt;
  
  const TermEntry({
    required this.id,
    required this.sourceTerm,
    required this.targetTerm,
    required this.sourceLang,
    required this.targetLang,
    this.type = TermType.character,
    this.context,
    this.priority = 0,
    required this.createdAt,
    required this.lastUsedAt,
  });
  
  /// Convert to JSON for storage.
  Map<String, dynamic> toJson() => {
    'id': id,
    'sourceTerm': sourceTerm,
    'targetTerm': targetTerm,
    'sourceLang': sourceLang,
    'targetLang': targetLang,
    'type': type.name,
    'context': context,
    'priority': priority,
    'createdAt': createdAt.toIso8601String(),
    'lastUsedAt': lastUsedAt.toIso8601String(),
  };
  
  /// Create from JSON.
  factory TermEntry.fromJson(Map<String, dynamic> json) => TermEntry(
    id: json['id'] as String,
    sourceTerm: json['sourceTerm'] as String,
    targetTerm: json['targetTerm'] as String,
    sourceLang: json['sourceLang'] as String,
    targetLang: json['targetLang'] as String,
    type: TermType.values.firstWhere(
      (e) => e.name == json['type'],
      orElse: () => TermType.character,
    ),
    context: json['context'] as String?,
    priority: json['priority'] as int? ?? 0,
    createdAt: DateTime.parse(json['createdAt'] as String),
    lastUsedAt: DateTime.parse(json['lastUsedAt'] as String),
  );
}

/// Type of term.
enum TermType {
  character,    // Character name (e.g., "スライム" → "اسلایم")
  place,        // Place name (e.g., "東京" → "توکیو")
  technical,    // Technical term (e.g., "API" → "رابط برنامه‌نویسی")
  custom,       // User-defined custom term
}

/// Terminology Service.
/// Maintains consistent character names, terms across document.
/// 
/// Features:
/// - User-defined glossary (character names, technical terms)
/// - Auto-detect names from context
/// - Force consistent translation for terms
/// - Export/import glossary
class TerminologyService {
  static const String _boxName = 'terminology';
  late Box<String> _box;
  
  /// Initialize the service.
  Future<void> init() async {
    _box = await Hive.openBox<String>(_boxName);
  }
  
  /// Add a term to the glossary.
  Future<void> addTerm({
    required String sourceTerm,
    required String targetTerm,
    required String sourceLang,
    required String targetLang,
    TermType type = TermType.character,
    String? context,
    int priority = 0,
  }) async {
    final id = _generateId(sourceTerm, sourceLang, targetLang);
    final now = DateTime.now();
    
    final entry = TermEntry(
      id: id,
      sourceTerm: sourceTerm,
      targetTerm: targetTerm,
      sourceLang: sourceLang,
      targetLang: targetLang,
      type: type,
      context: context,
      priority: priority,
      createdAt: now,
      lastUsedAt: now,
    );
    
    await _box.put(id, jsonEncode(entry.toJson()));
  }
  
  /// Find translation for a term.
  TermEntry? findTerm({
    required String sourceTerm,
    required String sourceLang,
    required String targetLang,
  }) {
    for (final key in _box.keys) {
      final entry = _getEntry(key.toString());
      if (entry == null) continue;
      
      if (entry.sourceTerm.toLowerCase() == sourceTerm.toLowerCase() &&
          entry.sourceLang == sourceLang &&
          entry.targetLang == targetLang) {
        return entry;
      }
    }
    return null;
  }
  
  /// Find all terms that match the given text.
  /// Returns terms sorted by priority (highest first).
  List<TermEntry> findTermsInText({
    required String text,
    required String sourceLang,
    required String targetLang,
  }) {
    final matches = <TermEntry>[];
    
    for (final key in _box.keys) {
      final entry = _getEntry(key.toString());
      if (entry == null) continue;
      
      if (entry.sourceLang != sourceLang || entry.targetLang != targetLang) {
        continue;
      }
      
      // Check if term appears in text (case-insensitive)
      if (text.toLowerCase().contains(entry.sourceTerm.toLowerCase())) {
        matches.add(entry);
      }
    }
    
    // Sort by priority (highest first)
    matches.sort((a, b) => b.priority.compareTo(a.priority));
    
    return matches;
  }
  
  /// Apply terminology to translated text.
  /// Replaces any source terms with their target translations.
  String applyTerminology({
    required String text,
    required String sourceLang,
    required String targetLang,
  }) {
    final terms = findTermsInText(
      text: text,
      sourceLang: sourceLang,
      targetLang: targetLang,
    );
    
    String result = text;
    
    for (final term in terms) {
      // Replace source term with target term
      result = result.replaceAll(
        RegExp(term.sourceTerm, caseSensitive: false),
        term.targetTerm,
      );
    }
    
    return result;
  }
  
  /// Get all terms for a language pair.
  List<TermEntry> getAllTerms({
    required String sourceLang,
    required String targetLang,
  }) {
    final terms = <TermEntry>[];
    
    for (final key in _box.keys) {
      final entry = _getEntry(key.toString());
      if (entry == null) continue;
      
      if (entry.sourceLang == sourceLang && entry.targetLang == targetLang) {
        terms.add(entry);
      }
    }
    
    // Sort by type and priority
    terms.sort((a, b) {
      final typeCompare = a.type.name.compareTo(b.type.name);
      if (typeCompare != 0) return typeCompare;
      return b.priority.compareTo(a.priority);
    });
    
    return terms;
  }
  
  /// Delete a term.
  Future<void> deleteTerm(String id) async {
    await _box.delete(id);
  }
  
  /// Update a term.
  Future<void> updateTerm({
    required String id,
    String? targetTerm,
    TermType? type,
    String? context,
    int? priority,
  }) async {
    final existing = _getEntry(id);
    if (existing == null) return;
    
    final updated = TermEntry(
      id: existing.id,
      sourceTerm: existing.sourceTerm,
      targetTerm: targetTerm ?? existing.targetTerm,
      sourceLang: existing.sourceLang,
      targetLang: existing.targetLang,
      type: type ?? existing.type,
      context: context ?? existing.context,
      priority: priority ?? existing.priority,
      createdAt: existing.createdAt,
      lastUsedAt: DateTime.now(),
    );
    
    await _box.put(id, jsonEncode(updated.toJson()));
  }
  
  /// Export glossary as JSON.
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
  
  /// Import glossary from JSON.
  Future<void> importJson(String json) async {
    final entries = jsonDecode(json) as List<dynamic>;
    
    for (final entryJson in entries) {
      final entry = TermEntry.fromJson(entryJson as Map<String, dynamic>);
      await _box.put(entry.id, jsonEncode(entry.toJson()));
    }
  }
  
  /// Get statistics.
  TermStats getStats() {
    int totalTerms = 0;
    int characterTerms = 0;
    int placeTerms = 0;
    int technicalTerms = 0;
    int customTerms = 0;
    
    for (final key in _box.keys) {
      final entry = _getEntry(key.toString());
      if (entry == null) continue;
      
      totalTerms++;
      switch (entry.type) {
        case TermType.character:
          characterTerms++;
          break;
        case TermType.place:
          placeTerms++;
          break;
        case TermType.technical:
          technicalTerms++;
          break;
        case TermType.custom:
          customTerms++;
          break;
      }
    }
    
    return TermStats(
      totalTerms: totalTerms,
      characterTerms: characterTerms,
      placeTerms: placeTerms,
      technicalTerms: technicalTerms,
      customTerms: customTerms,
    );
  }
  
  TermEntry? _getEntry(String key) {
    final json = _box.get(key);
    if (json == null) return null;
    
    try {
      return TermEntry.fromJson(jsonDecode(json) as Map<String, dynamic>);
    } catch (e) {
      return null;
    }
  }
  
  String _generateId(String source, String sourceLang, String targetLang) {
    final content = '$source|$sourceLang|$targetLang';
    return content.hashCode.toString();
  }
}

/// Terminology statistics.
class TermStats {
  final int totalTerms;
  final int characterTerms;
  final int placeTerms;
  final int technicalTerms;
  final int customTerms;
  
  const TermStats({
    required this.totalTerms,
    required this.characterTerms,
    required this.placeTerms,
    required this.technicalTerms,
    required this.customTerms,
  });
}
