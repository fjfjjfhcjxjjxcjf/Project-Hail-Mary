import 'package:flutter_test/flutter_test';
import 'package:project_hail_mary/features/translation/domain/entities/translation_progress.dart';

void main() {
  group('TranslationProgress', () {
    test('creates starting progress', () {
      final progress = TranslationProgress.starting(
        jobId: 'job-1',
        documentName: 'test.pdf',
        totalChunks: 10,
      );

      expect(progress.jobId, 'job-1');
      expect(progress.documentName, 'test.pdf');
      expect(progress.totalChunks, 10);
      expect(progress.eventType, ProgressEventType.starting);
      expect(progress.isInProgress, true);
    });

    test('creates chunk complete progress', () {
      final progress = TranslationProgress.chunkComplete(
        jobId: 'job-1',
        completedChunks: 5,
        totalChunks: 10,
      );

      expect(progress.completedChunks, 5);
      expect(progress.percentage, 50.0);
    });

    test('creates complete progress', () {
      final progress = TranslationProgress.complete(jobId: 'job-1');

      expect(progress.isCompleted, true);
      expect(progress.percentage, 100.0);
      expect(progress.isInProgress, false);
    });

    test('creates error progress', () {
      final progress = TranslationProgress.error(
        jobId: 'job-1',
        errorMessage: 'Network error',
      );

      expect(progress.isError, true);
      expect(progress.errorMessage, 'Network error');
      expect(progress.canRetry, true);
    });

    test('creates cancelled progress', () {
      final progress = TranslationProgress.cancelled(jobId: 'job-1');

      expect(progress.isCancelled, true);
      expect(progress.canRetry, true);
    });

    test('fromJson and toJson roundtrip', () {
      final original = TranslationProgress.starting(
        jobId: 'job-2',
        documentName: 'doc.pdf',
        totalChunks: 20,
      );

      final json = original.toJson();
      final restored = TranslationProgress.fromJson(json);

      expect(restored.jobId, original.jobId);
      expect(restored.documentName, original.documentName);
      expect(restored.totalChunks, original.totalChunks);
    });
  });
}
