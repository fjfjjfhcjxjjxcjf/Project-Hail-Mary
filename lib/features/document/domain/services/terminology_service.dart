import 'dart:math';
import 'package:uuid/uuid.dart';
import 'package:logger/logger.dart';
import '../entities/terminology.dart';
import '../entities/document_block.dart';
import '../entities/document_analysis.dart';

final _uuid = Uuid();

/// Core Terminology & Consistency Engine.
/// Handles auto-detection, glossary management, fuzzy matching,
/// and consistency checking across entire projects.
class TerminologyService {
  final Logger _logger = Logger(printer: PrettyPrinter(methodCount: 0));
  final Map<String, TermEntry> _glossary = {};

  /// Get all glossary entries.
  List<TermEntry> get entries => _glossary.values.toList();

  /// Get locked entries only.
  List<TermEntry> get lockedEntries => _glossary.values.where((e) => e.isLocked).toList();

  // ─── AUTO GLOSSARY ──────────────────────────────────────

  /// Scan translated blocks and auto-detect proper nouns / terms.
  void autoDetectTerms(DocumentAnalysis analysis) {
    _logger.i('Auto-detecting terminology...');

    for (final page in analysis.pages) {
      for (final block in page.blocks) {
        if (block.originalText.isEmpty) continue;
        if (block.translatedText == null) continue;

        // Extract proper nouns from original text
        final terms = _extractProperNouns(block.originalText);
        final translatedTerms = _extractProperNouns(block.translatedText!);

        for (int i = 0; i < terms.length; i++) {
          final source = terms[i];
          final translation = i < translatedTerms.length ? translatedTerms[i] : '';

          if (translation.isNotEmpty) {
            addOrUpdateTerm(
              sourceTerm: source,
              translatedTerm: translation,
              pageNumber: page.pageNumber,
            );
          }
        }
      }
    }

    _logger.i('Auto-detected ${_glossary.length} terms');
  }

  /// Extract proper nouns from text (capitalized words that aren't sentence starts).
  List<String> _extractProperNouns(String text) {
    final terms = <String>[];
    final words = text.split(RegExp(r'\s+'));

    for (int i = 0; i < words.length; i++) {
      final word = words[i].replaceAll(RegExp(r'[^\w]'), '');
      if (word.isEmpty) continue;

      // Check if word starts with uppercase (but isn't first word of sentence)
      final isFirstWord = i == 0 || (i > 0 && words[i - 1].contains(RegExp(r'[.!?]$')));
      if (word[0] == word[0].toUpperCase() && word[0] != word[0].toLowerCase() && !isFirstWord) {
        // Likely a proper noun
        if (word.length > 1 && !_isCommonWord(word)) {
          terms.add(word);
        }
      }
    }

    return terms;
  }

  bool _isCommonWord(String word) {
    const common = {'The', 'This', 'That', 'There', 'Their', 'What', 'When', 'Where', 'Which', 'While', 'After', 'Before', 'Between', 'Under', 'Over', 'Into', 'With', 'From', 'About', 'Would', 'Could', 'Should', 'Have', 'Been', 'Were', 'Being', 'Will', 'Shall', 'Can', 'May', 'Might', 'Must'};
    return common.contains(word);
  }

  // ─── GLOSSARY MANAGEMENT ────────────────────────────────

  /// Add or update a term in the glossary.
  void addOrUpdateTerm({
    required String sourceTerm,
    required String translatedTerm,
    int? pageNumber,
    TermType type = TermType.custom,
    bool isLocked = false,
  }) {
    final normalizedSource = sourceTerm.trim();
    if (normalizedSource.isEmpty) return;

    // Check fuzzy match
    final existing = findFuzzy(normalizedSource);
    if (existing != null) {
      // Update existing entry
      final updated = existing.copyWith(
        translatedTerm: translatedTerm,
        occurrenceCount: existing.occurrenceCount + 1,
        lastSeen: DateTime.now(),
      );
      _glossary[existing.id] = updated;
      _logger.d('Updated term: $normalizedSource → $translatedTerm (count: ${updated.occurrenceCount})');
    } else {
      // Create new entry
      final entry = TermEntry(
        id: _uuid.v4(),
        sourceTerm: normalizedSource,
        translatedTerm: translatedTerm,
        type: type,
        isLocked: isLocked,
        occurrenceCount: 1,
        firstSeen: DateTime.now(),
        lastSeen: DateTime.now(),
      );
      _glossary[entry.id] = entry;
      _logger.d('New term: $normalizedSource → $translatedTerm');
    }
  }

  /// Lock a term (prevent AI from changing it).
  void lockTerm(String entryId) {
    final entry = _glossary[entryId];
    if (entry != null) {
      _glossary[entryId] = entry.copyWith(isLocked: true);
    }
  }

  /// Unlock a term.
  void unlockTerm(String entryId) {
    final entry = _glossary[entryId];
    if (entry != null) {
      _glossary[entryId] = entry.copyWith(isLocked: false);
    }
  }

  /// Update a term's translation (user override).
  void updateTranslation(String entryId, String newTranslation) {
    final entry = _glossary[entryId];
    if (entry != null) {
      _glossary[entryId] = entry.copyWith(
        translatedTerm: newTranslation,
        isLocked: true, // Lock when user manually edits
      );
    }
  }

  /// Delete a term from the glossary.
  void deleteTerm(String entryId) {
    _glossary.remove(entryId);
  }

  /// Get term by source text.
  TermEntry? getTerm(String sourceTerm) {
    return _glossary.values.where((e) => e.sourceTerm == sourceTerm).firstOrNull;
  }

  // ─── FUZZY MATCHING ────────────────────────────────────

  /// Find a glossary entry that fuzzy-matches the given term.
  TermEntry? findFuzzy(String term) {
    final normalized = term.trim().toLowerCase();

    // Exact match
    for (final entry in _glossary.values) {
      if (entry.sourceTerm.toLowerCase() == normalized) return entry;
    }

    // Case-insensitive match
    for (final entry in _glossary.values) {
      if (entry.sourceTerm.toLowerCase() == normalized) return entry;
    }

    // Prefix match (e.g., "Michael's" matches "Michael")
    for (final entry in _glossary.values) {
      final entryLower = entry.sourceTerm.toLowerCase();
      if (normalized.startsWith(entryLower) || entryLower.startsWith(normalized)) {
        if ((normalized.length - entryLower.length).abs() <= 3) {
          return entry;
        }
      }
    }

    // Levenshtein distance match (small spelling variations)
    for (final entry in _glossary.values) {
      final distance = _levenshtein(entry.sourceTerm.toLowerCase(), normalized);
      if (distance <= 2 && normalized.length > 3) {
        return entry;
      }
    }

    return null;
  }

  /// Calculate Levenshtein distance between two strings.
  int _levenshtein(String a, String b) {
    if (a.isEmpty) return b.length;
    if (b.isEmpty) return a.length;

    final matrix = List.generate(
      a.length + 1,
      (i) => List.generate(b.length + 1, (j) => 0),
    );

    for (int i = 0; i <= a.length; i++) matrix[i][0] = i;
    for (int j = 0; j <= b.length; j++) matrix[0][j] = j;

    for (int i = 1; i <= a.length; i++) {
      for (int j = 1; j <= b.length; j++) {
        final cost = a[i - 1] == b[j - 1] ? 0 : 1;
        matrix[i][j] = min(
          min(matrix[i - 1][j] + 1, matrix[i][j - 1] + 1),
          matrix[i - 1][j - 1] + cost,
        );
      }
    }

    return matrix[a.length][b.length];
  }

  // ─── AI PROMPT GENERATION ───────────────────────────────

  /// Generate glossary context for AI translation prompts.
  String generateGlossaryPrompt() {
    if (_glossary.isEmpty) return '';

    final buffer = StringBuffer();
    buffer.writeln('--- TERMINOLOGY GLOSSARY (MUST use these exact translations) ---');

    for (final entry in _glossary.values) {
      final lock = entry.isLocked ? ' [LOCKED]' : '';
      buffer.writeln('  "${entry.sourceTerm}" → "${entry.translatedTerm}"$lock');
    }

    buffer.writeln('--- IMPORTANT: Use the above translations consistently. Never translate a locked term differently. ---');
    return buffer.toString();
  }

  /// Get locked terms as a map (for quick lookup).
  Map<String, String> get lockedTermsMap {
    final map = <String, String>{};
    for (final entry in _glossary.values) {
      if (entry.isLocked) {
        map[entry.sourceTerm] = entry.translatedTerm;
      }
    }
    return map;
  }

  // ─── CONSISTENCY CHECK ──────────────────────────────────

  /// Check all translated blocks for terminology consistency.
  TerminologyReport checkConsistency(DocumentAnalysis analysis) {
    _logger.i('Checking terminology consistency...');

    final translationsBySource = <String, Map<String, List<int>>>{};

    for (final page in analysis.pages) {
      for (final block in page.blocks) {
        if (block.originalText.isEmpty || block.translatedText == null) continue;

        // Find terms in this block
        final terms = _extractProperNouns(block.originalText);
        final translatedTerms = _extractProperNouns(block.translatedText!);

        for (int i = 0; i < terms.length && i < translatedTerms.length; i++) {
          final source = terms[i];
          final translation = translatedTerms[i];

          translationsBySource.putIfAbsent(source, () => {});
          translationsBySource[source]!.putIfAbsent(translation, () => []);
          translationsBySource[source]![translation]!.add(page.pageNumber);
        }
      }
    }

    // Find inconsistencies
    final inconsistencies = <TermInconsistency>[];
    int consistent = 0;

    for (final entry in translationsBySource.entries) {
      if (entry.value.length > 1) {
        // Multiple different translations for same source
        inconsistencies.add(TermInconsistency(
          sourceTerm: entry.key,
          translations: entry.value.keys.toList(),
          pageNumbers: entry.value.values.expand((l) => l).toList(),
          suggestedFix: entry.value.keys.first, // Use most common translation
        ));
      } else {
        consistent++;
      }
    }

    return TerminologyReport(
      inconsistencies: inconsistencies,
      totalTerms: translationsBySource.length,
      consistentTerms: consistent,
      inconsistentTerms: inconsistencies.length,
    );
  }

  /// Apply one-click normalization: fix all inconsistencies using the most common translation.
  int normalizeInconsistencies(DocumentAnalysis analysis) {
    final report = checkConsistency(analysis);
    int fixedCount = 0;

    for (final issue in report.inconsistencies) {
      if (issue.suggestedFix.isEmpty) continue;

      // Lock the suggested translation
      addOrUpdateTerm(
        sourceTerm: issue.sourceTerm,
        translatedTerm: issue.suggestedFix,
        isLocked: true,
      );
      fixedCount++;
    }

    _logger.i('Normalized $fixedCount terminology inconsistencies');
    return fixedCount;
  }

  // ─── IMPORT / EXPORT ────────────────────────────────────

  /// Export glossary as JSON string.
  String exportGlossary() {
    final entries = _glossary.values.map((e) => e.toJson()).toList();
    return '"${entries.length}" entries';
  }

  /// Import glossary from list of entries.
  void importGlossary(List<TermEntry> entries) {
    for (final entry in entries) {
      _glossary[entry.id] = entry;
    }
    _logger.i('Imported ${entries.length} glossary entries');
  }

  /// Get statistics.
  Map<String, dynamic> getStats() {
    return {
      'totalTerms': _glossary.length,
      'lockedTerms': lockedEntries.length,
      'unlockedTerms': _glossary.length - lockedEntries.length,
      'types': _glossary.values.fold<Map<String, int>>({}, (map, e) {
        map[e.type.name] = (map[e.type.name] ?? 0) + 1;
        return map;
      }),
    };
  }
}
