import 'package:uuid/uuid.dart';
import 'package:logger/logger.dart';

final _uuid = Uuid();

/// Learned glossary entry.
class LearnedEntry {
  final String id;
  final String sourceTerm;
  final String approvedTranslation;
  final int approvalCount;
  final DateTime firstApproved;
  final DateTime lastApproved;
  final bool isLocked;

  const LearnedEntry({
    required this.id,
    required this.sourceTerm,
    required this.approvedTranslation,
    this.approvalCount = 1,
    required this.firstApproved,
    required this.lastApproved,
    this.isLocked = false,
  });
}

/// Self-learning Glossary Service.
/// Learns user corrections and reuses them in future projects.
class SelfLearningGlossaryService {
  final Logger _logger = Logger(printer: PrettyPrinter(methodCount: 0));
  final Map<String, LearnedEntry> _learned = {};

  /// Record a user-approved translation.
  void approveTranslation({
    required String sourceTerm,
    required String translation,
  }) {
    final existing = _learned.values
        .where((e) => e.sourceTerm == sourceTerm)
        .firstOrNull;

    if (existing != null) {
      _learned[existing.id] = LearnedEntry(
        id: existing.id,
        sourceTerm: existing.sourceTerm,
        approvedTranslation: existing.approvedTranslation == translation
            ? translation
            : translation, // User corrected to new translation
        approvalCount: existing.approvalCount + 1,
        firstApproved: existing.firstApproved,
        lastApproved: DateTime.now(),
        isLocked: existing.approvedTranslation == translation,
      );
    } else {
      final entry = LearnedEntry(
        id: _uuid.v4(),
        sourceTerm: sourceTerm,
        approvedTranslation: translation,
        firstApproved: DateTime.now(),
        lastApproved: DateTime.now(),
      );
      _learned[entry.id] = entry;
    }

    _logger.d('Learned: $sourceTerm → $translation');
  }

  /// Get approved translation for a term.
  String? getApprovedTranslation(String sourceTerm) {
    return _learned.values
        .where((e) => e.sourceTerm == sourceTerm)
        .firstOrNull
        ?.approvedTranslation;
  }

  /// Check if a term has been approved before.
  bool hasApprovedTranslation(String sourceTerm) {
    return _learned.values.any((e) => e.sourceTerm == sourceTerm);
  }

  /// Get all learned entries.
  List<LearnedEntry> get entries => _learned.values.toList();

  /// Get highly-approved entries (3+ approvals).
  List<LearnedEntry> get highConfidenceEntries {
    return _learned.values.where((e) => e.approvalCount >= 3).toList();
  }

  /// Generate glossary prompt from learned entries.
  String generateLearnedPrompt() {
    if (_learned.isEmpty) return '';

    final buffer = StringBuffer();
    buffer.writeln('--- PREVIOUSLY APPROVED TRANSLATIONS ---');

    for (final entry in _learned.values) {
      final confidence = entry.approvalCount >= 3 ? ' [HIGH CONFIDENCE]' : '';
      buffer.writeln(
        '  "${entry.sourceTerm}" → "${entry.approvedTranslation}"$confidence',
      );
    }

    buffer.writeln('---');
    return buffer.toString();
  }

  /// Export learned glossary.
  List<LearnedEntry> exportGlossary() {
    return _learned.values.toList();
  }

  /// Import learned glossary.
  void importGlossary(List<LearnedEntry> entries) {
    for (final entry in entries) {
      _learned[entry.id] = entry;
    }
  }
}
