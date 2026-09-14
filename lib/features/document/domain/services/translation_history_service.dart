import 'package:uuid/uuid.dart';
import 'package:logger/logger.dart';

import '../entities/document_block.dart';
import '../entities/document_analysis.dart';

final _uuid = Uuid();

/// A translation revision entry.
class TranslationRevision {
  final String id;
  final String blockId;
  final String originalText;
  final String previousTranslation;
  final String newTranslation;
  final DateTime timestamp;
  final String reason;

  const TranslationRevision({
    required this.id,
    required this.blockId,
    required this.originalText,
    required this.previousTranslation,
    required this.newTranslation,
    required this.timestamp,
    this.reason = '',
  });
}

/// Translation History Service.
/// Keeps translation history with undo/restore/compare support.
class TranslationHistoryService {
  final Logger _logger = Logger(printer: PrettyPrinter(methodCount: 0));
  final Map<String, List<TranslationRevision>> _history = {};

  /// Record a translation change.
  void recordChange({
    required String blockId,
    required String originalText,
    required String previousTranslation,
    required String newTranslation,
    String reason = '',
  }) {
    final revision = TranslationRevision(
      id: _uuid.v4(),
      blockId: blockId,
      originalText: originalText,
      previousTranslation: previousTranslation,
      newTranslation: newTranslation,
      timestamp: DateTime.now(),
      reason: reason,
    );

    _history.putIfAbsent(blockId, () => []);
    _history[blockId]!.add(revision);
  }

  /// Get history for a specific block.
  List<TranslationRevision> getBlockHistory(String blockId) {
    return _history[blockId] ?? [];
  }

  /// Get the last translation for a block.
  TranslationRevision? getLastRevision(String blockId) {
    final history = _history[blockId];
    if (history == null || history.isEmpty) return null;
    return history.last;
  }

  /// Undo the last change for a block.
  TranslationRevision? undoLastChange(String blockId) {
    final history = _history[blockId];
    if (history == null || history.isEmpty) return null;

    final lastRevision = history.last;
    history.removeLast();

    _logger.i('Undone change for block $blockId');
    return lastRevision;
  }

  /// Restore a specific revision.
  TranslationRevision? restoreRevision(String blockId, String revisionId) {
    final history = _history[blockId];
    if (history == null) return null;

    final revision = history.firstWhere(
      (r) => r.id == revisionId,
      orElse: () => throw Exception('Revision not found'),
    );

    _logger.i('Restored revision $revisionId for block $blockId');
    return revision;
  }

  /// Compare two revisions.
  Map<String, dynamic> compareRevisions(
    TranslationRevision a,
    TranslationRevision b,
  ) {
    return {
      'previous': a.newTranslation,
      'current': b.newTranslation,
      'timeDiff': b.timestamp.difference(a.timestamp).inMinutes,
      'changed': a.newTranslation != b.newTranslation,
    };
  }

  /// Get all revisions for comparison.
  List<TranslationRevision> getAllRevisions(String blockId) {
    return _history[blockId] ?? [];
  }

  /// Get overall history stats.
  Map<String, dynamic> getStats() {
    int totalRevisions = 0;
    int blocksWithHistory = 0;

    for (final entry in _history.entries) {
      if (entry.value.isNotEmpty) {
        blocksWithHistory++;
        totalRevisions += entry.value.length;
      }
    }

    return {
      'totalRevisions': totalRevisions,
      ' blocksWithHistory': blocksWithHistory,
    };
  }

  /// Clear history for a block.
  void clearBlockHistory(String blockId) {
    _history.remove(blockId);
  }

  /// Clear all history.
  void clearAll() {
    _history.clear();
  }
}
