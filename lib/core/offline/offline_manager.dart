import 'package:logger/logger.dart';

/// Network connectivity status.
enum ConnectivityStatus { online, offline, unknown }

/// Manages offline state and queued operations.
class OfflineManager {
  final Logger _logger = Logger(printer: PrettyPrinter(methodCount: 0));
  ConnectivityStatus _status = ConnectivityStatus.unknown;
  final List<QueuedOperation> _queue = [];

  ConnectivityStatus get status => _status;
  List<QueuedOperation> get pendingQueue => _queue.where((op) => !op.completed).toList();
  int get pendingCount => pendingQueue.length;

  /// Update connectivity status.
  void updateStatus(ConnectivityStatus status) {
    final previous = _status;
    _status = status;
    if (previous != status) {
      _logger.i('Connectivity: ${status.name}');
    }
  }

  /// Queue an operation for when we're back online.
  void queueOperation(QueuedOperation operation) {
    _queue.add(operation);
    _logger.d('Queued operation: ${operation.description}');
  }

  /// Process pending queue when online.
  Future<List<QueuedOperation>> processQueue() async {
    if (_status == ConnectivityStatus.offline) return [];
    final pending = pendingQueue;
    final results = <QueuedOperation>[];
    for (final op in pending) {
      try {
        await op.execute();
        op.completed = true;
        results.add(op);
      } catch (e) {
        _logger.e('Queue operation failed: ${op.description}');
      }
    }
    return results;
  }

  void clearCompleted() => _queue.removeWhere((op) => op.completed);
}

/// A queued operation.
class QueuedOperation {
  final String description;
  final Future<void> Function() execute;
  bool completed = false;
  final DateTime createdAt;

  QueuedOperation({
    required this.description,
    required this.execute,
  }) : createdAt = DateTime.now();
}
