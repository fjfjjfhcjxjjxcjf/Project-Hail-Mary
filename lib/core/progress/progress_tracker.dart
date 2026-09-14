import 'package:flutter/foundation.dart';

/// Types of progress operations.
enum ProgressType {
  import,
  ocr,
  translation,
  export,
  download,
  providerTest,
  queue,
}

/// Progress state.
enum ProgressState { idle, running, paused, completed, failed, cancelled }

/// Tracks progress for any operation.
class ProgressTracker extends ChangeNotifier {
  ProgressType _type = ProgressType.translation;
  ProgressState _state = ProgressState.idle;
  double _progress = 0.0;
  String _statusMessage = '';
  String _detailMessage = '';
  int _totalItems = 0;
  int _completedItems = 0;
  DateTime? _startTime;
  DateTime? _endTime;
  String? _error;

  ProgressType get type => _type;
  ProgressState get state => _state;
  double get progress => _progress;
  String get statusMessage => _statusMessage;
  String get detailMessage => _detailMessage;
  int get totalItems => _totalItems;
  int get completedItems => _completedItems;
  bool get isRunning => _state == ProgressState.running;
  DateTime? get endTime => _endTime;
  String? get error => _error;

  Duration get elapsed => _startTime != null
      ? DateTime.now().difference(_startTime!)
      : Duration.zero;

  Duration? get estimatedRemaining {
    if (_progress <= 0 || _progress >= 1) return null;
    final elapsed = this.elapsed.inMilliseconds;
    final remaining = (elapsed / _progress) - elapsed;
    return Duration(milliseconds: remaining.toInt());
  }

  void start(ProgressType type, {String message = 'Starting...'}) {
    _type = type;
    _state = ProgressState.running;
    _progress = 0.0;
    _statusMessage = message;
    _startTime = DateTime.now();
    _endTime = null;
    _error = null;
    notifyListeners();
  }

  void update(double progress, {String? message, String? detail}) {
    _progress = progress.clamp(0.0, 1.0);
    if (message != null) _statusMessage = message;
    if (detail != null) _detailMessage = detail;
    notifyListeners();
  }

  void updateItems(int completed, int total) {
    _completedItems = completed;
    _totalItems = total;
    _progress = total > 0 ? completed / total : 0.0;
    _detailMessage = '$completed of $total';
    notifyListeners();
  }

  void complete({String message = 'Complete'}) {
    _state = ProgressState.completed;
    _progress = 1.0;
    _statusMessage = message;
    _endTime = DateTime.now();
    notifyListeners();
  }

  void fail(String error) {
    _state = ProgressState.failed;
    _error = error;
    _endTime = DateTime.now();
    notifyListeners();
  }

  void pause() {
    _state = ProgressState.paused;
    notifyListeners();
  }

  void resume() {
    _state = ProgressState.running;
    notifyListeners();
  }

  void cancel() {
    _state = ProgressState.cancelled;
    _endTime = DateTime.now();
    notifyListeners();
  }

  void reset() {
    _state = ProgressState.idle;
    _progress = 0.0;
    _statusMessage = '';
    _detailMessage = '';
    _startTime = null;
    _endTime = null;
    _error = null;
    notifyListeners();
  }
}
