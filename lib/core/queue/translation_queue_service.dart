import 'package:uuid/uuid.dart';
import 'package:logger/logger.dart';

const _uuid = Uuid();

/// Queue item status.
enum QueueItemStatus { pending, running, paused, completed, failed, cancelled }

/// A single translation queue item.
class TranslationQueueItem {
  final String id;
  final String projectId;
  final String description;
  final QueueItemStatus status;
  final int priority;
  final DateTime createdAt;
  final DateTime? startedAt;
  final DateTime? completedAt;
  final String? error;

  const TranslationQueueItem({
    required this.id,
    required this.projectId,
    required this.description,
    this.status = QueueItemStatus.pending,
    this.priority = 0,
    required this.createdAt,
    this.startedAt,
    this.completedAt,
    this.error,
  });
}

/// Translation Queue Service.
/// Manages multiple translation projects with pause/resume/cancel.
class TranslationQueueService {
  final Logger _logger = Logger(printer: PrettyPrinter(methodCount: 0));
  final List<TranslationQueueItem> _queue = [];

  /// Add a project to the queue.
  String addToQueue({
    required String projectId,
    required String description,
    int priority = 0,
  }) {
    final id = _uuid.v4();
    _queue.add(TranslationQueueItem(
      id: id,
      projectId: projectId,
      description: description,
      priority: priority,
      createdAt: DateTime.now(),
    ));
    _logger.i('Added to queue: $description');
    return id;
  }

  /// Start processing an item.
  void startItem(String itemId) {
    final index = _queue.indexWhere((i) => i.id == itemId);
    if (index != -1) {
      final item = _queue[index];
      _queue[index] = TranslationQueueItem(
        id: item.id,
        projectId: item.projectId,
        description: item.description,
        status: QueueItemStatus.running,
        priority: item.priority,
        createdAt: item.createdAt,
        startedAt: DateTime.now(),
      );
    }
  }

  /// Pause an item.
  void pauseItem(String itemId) {
    final index = _queue.indexWhere((i) => i.id == itemId);
    if (index != -1) {
      final item = _queue[index];
      _queue[index] = TranslationQueueItem(
        id: item.id,
        projectId: item.projectId,
        description: item.description,
        status: QueueItemStatus.paused,
        priority: item.priority,
        createdAt: item.createdAt,
        startedAt: item.startedAt,
      );
    }
  }

  /// Complete an item.
  void completeItem(String itemId) {
    final index = _queue.indexWhere((i) => i.id == itemId);
    if (index != -1) {
      final item = _queue[index];
      _queue[index] = TranslationQueueItem(
        id: item.id,
        projectId: item.projectId,
        description: item.description,
        status: QueueItemStatus.completed,
        priority: item.priority,
        createdAt: item.createdAt,
        startedAt: item.startedAt,
        completedAt: DateTime.now(),
      );
    }
  }

  /// Fail an item.
  void failItem(String itemId, String error) {
    final index = _queue.indexWhere((i) => i.id == itemId);
    if (index != -1) {
      final item = _queue[index];
      _queue[index] = TranslationQueueItem(
        id: item.id,
        projectId: item.projectId,
        description: item.description,
        status: QueueItemStatus.failed,
        priority: item.priority,
        createdAt: item.createdAt,
        startedAt: item.startedAt,
        error: error,
      );
    }
  }

  /// Cancel an item.
  void cancelItem(String itemId) {
    final index = _queue.indexWhere((i) => i.id == itemId);
    if (index != -1) {
      final item = _queue[index];
      _queue[index] = TranslationQueueItem(
        id: item.id,
        projectId: item.projectId,
        description: item.description,
        status: QueueItemStatus.cancelled,
        priority: item.priority,
        createdAt: item.createdAt,
      );
    }
  }

  /// Retry a failed item.
  void retryItem(String itemId) {
    final index = _queue.indexWhere((i) => i.id == itemId);
    if (index != -1) {
      final item = _queue[index];
      _queue[index] = TranslationQueueItem(
        id: item.id,
        projectId: item.projectId,
        description: item.description,
        status: QueueItemStatus.pending,
        priority: item.priority,
        createdAt: DateTime.now(),
      );
    }
  }

  /// Get queue sorted by priority.
  List<TranslationQueueItem> get sortedQueue {
    final sorted = List<TranslationQueueItem>.from(_queue);
    sorted.sort((a, b) => b.priority.compareTo(a.priority));
    return sorted;
  }

  /// Get next pending item.
  TranslationQueueItem? get nextPending {
    final pending = _queue.where((i) => i.status == QueueItemStatus.pending).toList();
    if (pending.isEmpty) return null;
    pending.sort((a, b) => b.priority.compareTo(a.priority));
    return pending.first;
  }

  /// Get queue stats.
  Map<String, int> getStats() {
    return {
      'total': _queue.length,
      'pending': _queue.where((i) => i.status == QueueItemStatus.pending).length,
      'running': _queue.where((i) => i.status == QueueItemStatus.running).length,
      'completed': _queue.where((i) => i.status == QueueItemStatus.completed).length,
      'failed': _queue.where((i) => i.status == QueueItemStatus.failed).length,
    };
  }
}
