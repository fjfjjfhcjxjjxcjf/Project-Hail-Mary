import 'dart:convert';
import 'dart:io';

import 'package:uuid/uuid.dart';
import 'package:logger/logger.dart';

const _uuid = Uuid();

enum QueueItemStatus { pending, running, paused, completed, failed, cancelled }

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

  Map<String, dynamic> toJson() => {
    'id': id,
    'projectId': projectId,
    'description': description,
    'status': status.index,
    'priority': priority,
    'createdAt': createdAt.toIso8601String(),
    'startedAt': startedAt?.toIso8601String(),
    'completedAt': completedAt?.toIso8601String(),
    'error': error,
  };

  factory TranslationQueueItem.fromJson(Map<String, dynamic> json) =>
      TranslationQueueItem(
        id: json['id'],
        projectId: json['projectId'],
        description: json['description'],
        status: QueueItemStatus.values[json['status']],
        priority: json['priority'],
        createdAt: DateTime.parse(json['createdAt']),
        startedAt: json['startedAt'] != null
            ? DateTime.parse(json['startedAt'])
            : null,
        completedAt: json['completedAt'] != null
            ? DateTime.parse(json['completedAt'])
            : null,
        error: json['error'],
      );
}

/// Persistent Translation Queue Service for Crash Recovery.
class TranslationQueueService {
  final Logger _logger = Logger(printer: PrettyPrinter(methodCount: 0));
  List<TranslationQueueItem> _queue = [];
  final String _storagePath = 'translation_queue_state.json';

  TranslationQueueService() {
    _loadState();
  }

  Future<void> _loadState() async {
    try {
      final file = File(_storagePath);
      if (await file.exists()) {
        final data = await file.readAsString();
        final List<dynamic> jsonList = jsonDecode(data);
        _queue = jsonList.map((e) => TranslationQueueItem.fromJson(e)).toList();

        // Auto-resume items that were running during a crash
        for (int i = 0; i < _queue.length; i++) {
          if (_queue[i].status == QueueItemStatus.running) {
            _queue[i] = _updateItemStatus(_queue[i], QueueItemStatus.pending);
          }
        }
        _logger.i(
          '[Queue] State restored successfully. ${_queue.length} items loaded.',
        );
        _saveState();
      }
    } catch (e) {
      _logger.e('[Queue] Failed to load state: $e');
    }
  }

  Future<void> _saveState() async {
    try {
      final file = File(_storagePath);
      final jsonString = jsonEncode(_queue.map((e) => e.toJson()).toList());
      await file.writeAsString(jsonString);
    } catch (e) {
      _logger.e('[Queue] Failed to save state: $e');
    }
  }

  TranslationQueueItem _updateItemStatus(
    TranslationQueueItem item,
    QueueItemStatus newStatus, {
    String? error,
    DateTime? startedAt,
    DateTime? completedAt,
  }) {
    return TranslationQueueItem(
      id: item.id,
      projectId: item.projectId,
      description: item.description,
      status: newStatus,
      priority: item.priority,
      createdAt: item.createdAt,
      startedAt: startedAt ?? item.startedAt,
      completedAt: completedAt ?? item.completedAt,
      error: error ?? item.error,
    );
  }

  String addToQueue({
    required String projectId,
    required String description,
    int priority = 0,
  }) {
    final id = _uuid.v4();
    _queue.add(
      TranslationQueueItem(
        id: id,
        projectId: projectId,
        description: description,
        priority: priority,
        createdAt: DateTime.now(),
      ),
    );
    _logger.i('Added to queue: $description');
    _saveState();
    return id;
  }

  void startItem(String itemId) {
    final index = _queue.indexWhere((i) => i.id == itemId);
    if (index != -1) {
      _queue[index] = _updateItemStatus(
        _queue[index],
        QueueItemStatus.running,
        startedAt: DateTime.now(),
      );
      _saveState();
    }
  }

  void pauseItem(String itemId) {
    final index = _queue.indexWhere((i) => i.id == itemId);
    if (index != -1) {
      _queue[index] = _updateItemStatus(_queue[index], QueueItemStatus.paused);
      _saveState();
    }
  }

  void completeItem(String itemId) {
    final index = _queue.indexWhere((i) => i.id == itemId);
    if (index != -1) {
      _queue[index] = _updateItemStatus(
        _queue[index],
        QueueItemStatus.completed,
        completedAt: DateTime.now(),
      );
      _saveState();
    }
  }

  void failItem(String itemId, String error) {
    final index = _queue.indexWhere((i) => i.id == itemId);
    if (index != -1) {
      _queue[index] = _updateItemStatus(
        _queue[index],
        QueueItemStatus.failed,
        error: error,
      );
      _saveState();
    }
  }

  void cancelItem(String itemId) {
    final index = _queue.indexWhere((i) => i.id == itemId);
    if (index != -1) {
      _queue[index] = _updateItemStatus(
        _queue[index],
        QueueItemStatus.cancelled,
      );
      _saveState();
    }
  }

  void retryItem(String itemId) {
    final index = _queue.indexWhere((i) => i.id == itemId);
    if (index != -1) {
      _queue[index] = TranslationQueueItem(
        id: _queue[index].id,
        projectId: _queue[index].projectId,
        description: _queue[index].description,
        status: QueueItemStatus.pending,
        priority: _queue[index].priority,
        createdAt: DateTime.now(),
      );
      _saveState();
    }
  }

  TranslationQueueItem? get nextPending {
    final pending = _queue
        .where((i) => i.status == QueueItemStatus.pending)
        .toList();
    if (pending.isEmpty) return null;
    pending.sort((a, b) => b.priority.compareTo(a.priority));
    return pending.first;
  }

  Map<String, int> getStats() {
    return {
      'total': _queue.length,
      'pending': _queue
          .where((i) => i.status == QueueItemStatus.pending)
          .length,
      'running': _queue
          .where((i) => i.status == QueueItemStatus.running)
          .length,
      'completed': _queue
          .where((i) => i.status == QueueItemStatus.completed)
          .length,
      'failed': _queue.where((i) => i.status == QueueItemStatus.failed).length,
    };
  }
}
