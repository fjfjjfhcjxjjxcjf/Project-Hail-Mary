import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../domain/services/translation_progress_tracker.dart';
import '../../domain/entities/translation_progress.dart';

/// Provider for the translation progress tracker
final translationProgressTrackerProvider = Provider<TranslationProgressTracker>((ref) {
  return TranslationProgressTracker();
});

/// Provider for getting progress of a specific job
final translationProgressProvider = Provider.family<TranslationProgress?, String>((ref, jobId) {
  final tracker = ref.watch(translationProgressTrackerProvider);
  return tracker.getProgress(jobId);
});

/// Provider for streaming progress updates
final translationProgressStreamProvider = StreamProvider.family<TranslationProgress, String>((ref, jobId) {
  final tracker = ref.watch(translationProgressTrackerProvider);
  return tracker.getJobProgressStream(jobId);
});

/// Provider for all progress entries
final allTranslationProgressProvider = Provider<Map<String, TranslationProgress>>((ref) {
  final tracker = ref.watch(translationProgressTrackerProvider);
  return tracker.getAllProgress();
});
