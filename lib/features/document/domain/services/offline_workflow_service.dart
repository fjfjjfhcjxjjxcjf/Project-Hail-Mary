import 'package:logger/logger.dart';

import '../entities/document_block.dart';
import '../entities/document_analysis.dart';

/// Queued translation job for offline mode.
class QueuedJob {
  final String id;
  final String blockId;
  final String text;
  final String sourceLanguage;
  final String targetLanguage;
  final DateTime createdAt;
  final bool isCompleted;
  final String? result;

  const QueuedJob({
    required this.id,
    required this.blockId,
    required this.text,
    required this.sourceLanguage,
    required this.targetLanguage,
    required this.createdAt,
    this.isCompleted = false,
    this.result,
  });
}

/// Offline Workflow Service.
/// Supports offline project editing and queues translation.
class OfflineWorkflowService {
  final Logger _logger = Logger(printer: PrettyPrinter(methodCount: 0));
  final List<QueuedJob> _queue = [];
  bool _isOnline = true;

  /// Check if online.
  bool get isOnline => _isOnline;

  /// Set online status.
  void setOnlineStatus(bool online) {
    _isOnline = online;
    if (online) {
      _logger.i('Back online - processing queue...');
    }
  }

  /// Queue a translation job for later.
  void queueTranslation({
    required String blockId,
    required String text,
    required String sourceLanguage,
    required String targetLanguage,
  }) {
    final job = QueuedJob(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      blockId: blockId,
      text: text,
      sourceLanguage: sourceLanguage,
      targetLanguage: targetLanguage,
      createdAt: DateTime.now(),
    );

    _queue.add(job);
    _logger.d('Queued translation for block $blockId');
  }

  /// Get pending jobs.
  List<QueuedJob> get pendingJobs =>
      _queue.where((j) => !j.isCompleted).toList();

  /// Get completed jobs.
  List<QueuedJob> get completedJobs =>
      _queue.where((j) => j.isCompleted).toList();

  /// Process queued jobs (when online).
  Future<List<QueuedJob>> processQueue({
    required Future<String> Function(String text, String source, String target)
    translator,
  }) async {
    if (!_isOnline) {
      _logger.w('Cannot process queue while offline');
      return [];
    }

    final pending = pendingJobs;
    _logger.i('Processing ${pending.length} queued jobs...');

    final processed = <QueuedJob>[];

    for (final job in pending) {
      try {
        final result = await translator(
          job.text,
          job.sourceLanguage,
          job.targetLanguage,
        );

        final updatedJob = QueuedJob(
          id: job.id,
          blockId: job.blockId,
          text: job.text,
          sourceLanguage: job.sourceLanguage,
          targetLanguage: job.targetLanguage,
          createdAt: job.createdAt,
          isCompleted: true,
          result: result,
        );

        final index = _queue.indexWhere((j) => j.id == job.id);
        if (index != -1) {
          _queue[index] = updatedJob;
        }

        processed.add(updatedJob);
      } catch (e) {
        _logger.e('Failed to process job ${job.id}: $e');
      }
    }

    _logger.i('Processed ${processed.length} jobs');
    return processed;
  }

  /// Clear completed jobs.
  void clearCompleted() {
    _queue.removeWhere((j) => j.isCompleted);
  }

  /// Get queue statistics.
  Map<String, dynamic> getStats() {
    return {
      'total': _queue.length,
      'pending': pendingJobs.length,
      'completed': completedJobs.length,
      'isOnline': _isOnline,
    };
  }
}
