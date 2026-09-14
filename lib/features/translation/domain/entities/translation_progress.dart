import 'dart:async';

import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:logger/logger.dart';

part 'translation_progress.freezed.dart';
part 'translation_progress.g.dart';

/// Progress event types
enum ProgressEventType {
  starting, // Translation starting
  chunkStarted, // Chunk translation started
  chunkComplete, // Chunk translation complete
  progress, // Overall progress update
  complete, // Translation complete
  error, // Error occurred
  cancelled, // Translation cancelled
}

/// Translation progress entity
@freezed
class TranslationProgress with _$TranslationProgress {
  const TranslationProgress._();

  const factory TranslationProgress({
    required String jobId,
    required String documentName,
    @Default(0) int totalChunks,
    @Default(0) int completedChunks,
    @Default(0) double percentage,
    @Default(ProgressEventType.starting) ProgressEventType eventType,
    @Default('') String currentChunk,
    @Default('') String errorMessage,
    @Default(true) bool isRunning,
    @Default(false) bool isCompleted,
    @Default(false) bool isError,
    @Default(false) bool isCancelled,
    DateTime? startTime,
    DateTime? endTime,
    Map<String, dynamic>? metadata,
  }) = _TranslationProgress;

  factory TranslationProgress.fromJson(Map<String, dynamic> json) =>
      _$TranslationProgressFromJson(json);

  factory TranslationProgress.starting({
    required String jobId,
    required String documentName,
    int totalChunks = 0,
  }) {
    return TranslationProgress(
      jobId: jobId,
      documentName: documentName,
      totalChunks: totalChunks,
      eventType: ProgressEventType.starting,
      startTime: DateTime.now(),
    );
  }

  factory TranslationProgress.chunkStarted({
    required String jobId,
    required String chunkText,
    String documentName = '',
  }) {
    return TranslationProgress(
      jobId: jobId,
      documentName: documentName,
      eventType: ProgressEventType.chunkStarted,
      currentChunk: chunkText,
    );
  }

  factory TranslationProgress.chunkComplete({
    required String jobId,
    required int completedChunks,
    required int totalChunks,
    String documentName = '',
  }) {
    return TranslationProgress(
      jobId: jobId,
      documentName: documentName,
      completedChunks: completedChunks,
      totalChunks: totalChunks,
      percentage: totalChunks > 0 ? (completedChunks / totalChunks * 100) : 0,
      eventType: ProgressEventType.chunkComplete,
    );
  }

  factory TranslationProgress.progress({
    required String jobId,
    required double percentage,
    String currentChunk = '',
    String documentName = '',
  }) {
    return TranslationProgress(
      jobId: jobId,
      documentName: documentName,
      percentage: percentage,
      currentChunk: currentChunk,
      eventType: ProgressEventType.progress,
    );
  }

  factory TranslationProgress.complete({
    required String jobId,
    String documentName = '',
    DateTime? endTime,
  }) {
    return TranslationProgress(
      jobId: jobId,
      documentName: documentName,
      isCompleted: true,
      isRunning: false,
      eventType: ProgressEventType.complete,
      endTime: endTime ?? DateTime.now(),
      percentage: 100.0,
    );
  }

  factory TranslationProgress.error({
    required String jobId,
    required String errorMessage,
    String documentName = '',
  }) {
    return TranslationProgress(
      jobId: jobId,
      documentName: documentName,
      isError: true,
      isRunning: false,
      eventType: ProgressEventType.error,
      errorMessage: errorMessage,
    );
  }

  factory TranslationProgress.cancelled({
    required String jobId,
    String documentName = '',
  }) {
    return TranslationProgress(
      jobId: jobId,
      documentName: documentName,
      isCancelled: true,
      isRunning: false,
      eventType: ProgressEventType.cancelled,
    );
  }

  bool get isInProgress =>
      isRunning && !isCompleted && !isError && !isCancelled;
  bool get canRetry => isError || isCancelled;
}

/// Service for tracking translation progress
class TranslationProgressTracker {
  final Logger _logger = Logger(printer: PrettyPrinter(methodCount: 0));
  final Map<String, TranslationProgress> _progressMap = {};
  late final StreamController<TranslationProgress> _progressStreamController;

  TranslationProgressTracker() {
    _progressStreamController =
        StreamController<TranslationProgress>.broadcast();
  }

  /// Get progress for a job
  TranslationProgress? getProgress(String jobId) {
    return _progressMap[jobId];
  }

  /// Get all progress entries
  Map<String, TranslationProgress> getAllProgress() {
    return Map.from(_progressMap);
  }

  /// Start tracking a new translation
  void startTranslation(String jobId, String documentName, int totalChunks) {
    final progress = TranslationProgress.starting(
      jobId: jobId,
      documentName: documentName,
      totalChunks: totalChunks,
    );
    _progressMap[jobId] = progress;
    _emitProgress(progress);
    _logger.i(
      'Started translation: $jobId ($documentName) - $totalChunks chunks',
    );
  }

  /// Update progress for a chunk
  void updateChunkProgress(String jobId, int completedChunks, int totalChunks) {
    final current = _progressMap[jobId];
    if (current == null) return;

    final progress = TranslationProgress.chunkComplete(
      jobId: jobId,
      completedChunks: completedChunks,
      totalChunks: totalChunks,
    );
    _progressMap[jobId] = progress;
    _emitProgress(progress);
  }

  /// Mark translation as complete
  void completeTranslation(String jobId) {
    final progress = TranslationProgress.complete(jobId: jobId);
    _progressMap[jobId] = progress;
    _emitProgress(progress);
    _logger.i('Completed translation: $jobId');
  }

  /// Mark translation as error
  void errorTranslation(String jobId, String errorMessage) {
    final progress = TranslationProgress.error(
      jobId: jobId,
      errorMessage: errorMessage,
    );
    _progressMap[jobId] = progress;
    _emitProgress(progress);
    _logger.e('Translation error: $jobId - $errorMessage');
  }

  /// Cancel translation
  void cancelTranslation(String jobId) {
    final progress = TranslationProgress.cancelled(jobId: jobId);
    _progressMap[jobId] = progress;
    _emitProgress(progress);
    _logger.i('Cancelled translation: $jobId');
  }

  /// Listen to progress stream
  Stream<TranslationProgress> getProgressStream() {
    return _progressStreamController?.stream ?? const Stream.empty();
  }

  /// Listen to progress for specific job
  Stream<TranslationProgress> getJobProgressStream(String jobId) {
    return _progressStreamController?.stream
            .where((p) => p.jobId == jobId)
            .asBroadcastStream() ??
        const Stream.empty();
  }

  void _emitProgress(TranslationProgress progress) {
    _progressStreamController?.add(progress);
  }

  /// Dispose tracker
  void dispose() {
    _progressStreamController?.close();
    _progressMap.clear();
  }
}
