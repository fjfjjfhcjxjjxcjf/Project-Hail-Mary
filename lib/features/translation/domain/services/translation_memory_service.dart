import 'dart:convert';

import 'package:hive/hive.dart';

class TmEntry {
  final String id;
  final String sourceText;
  final String targetText;
  final String sourceLang;
  final String targetLang;
  final String? characterName;
  final bool isGlossaryTerm;

  const TmEntry({
    required this.id,
    required this.sourceText,
    required this.targetText,
    required this.sourceLang,
    required this.targetLang,
    this.characterName,
    this.isGlossaryTerm = false,
  });

  Map<String, dynamic> toJson() => {
    'id': id,
    'sourceText': sourceText,
    'targetText': targetText,
    'sourceLang': sourceLang,
    'targetLang': targetLang,
    'characterName': characterName,
    'isGlossaryTerm': isGlossaryTerm,
  };

  factory TmEntry.fromJson(Map<String, dynamic> json) => TmEntry(
    id: json['id'],
    sourceText: json['sourceText'],
    targetText: json['targetText'],
    sourceLang: json['sourceLang'],
    targetLang: json['targetLang'],
    characterName: json['characterName'],
    isGlossaryTerm: json['isGlossaryTerm'] ?? false,
  );
}

class TranslationMemoryService {
  static const String _boxName = 'translation_memory';
  late Box<String> _box;

  Future<void> init() async {
    _box = await Hive.openBox<String>(_boxName);
  }

  Future<void> store({
    required String sourceText,
    required String targetText,
    required String sourceLang,
    required String targetLang,
    String? characterName,
    bool isGlossaryTerm = false,
  }) async {
    final id = '${sourceLang}_${targetLang}_${sourceText.hashCode}';
    final entry = TmEntry(
      id: id,
      sourceText: sourceText,
      targetText: targetText,
      sourceLang: sourceLang,
      targetLang: targetLang,
      characterName: characterName,
      isGlossaryTerm: isGlossaryTerm,
    );
    await _box.put(id, jsonEncode(entry.toJson()));
  }

  Future<String?> getCached({
    required String sourceText,
    required String sourceLang,
    required String targetLang,
  }) async {
    final id = '${sourceLang}_${targetLang}_${sourceText.hashCode}';
    final raw = _box.get(id);
    if (raw != null) {
      return TmEntry.fromJson(jsonDecode(raw)).targetText;
    }
    return null;
  }

  /// Extracts all glossary terms to inject into the LLM prompt.
  List<TmEntry> getGlossaryTerms(String sourceLang, String targetLang) {
    final terms = <TmEntry>[];
    for (final key in _box.keys) {
      final raw = _box.get(key);
      if (raw != null) {
        final entry = TmEntry.fromJson(jsonDecode(raw));
        if (entry.isGlossaryTerm &&
            entry.sourceLang == sourceLang &&
            entry.targetLang == targetLang) {
          terms.add(entry);
        }
      }
    }
    return terms;
  }
}
