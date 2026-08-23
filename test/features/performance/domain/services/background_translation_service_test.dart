import 'package:flutter_test/flutter_test';
import 'package:project_hail_mary/features/performance/domain/services/background_translation_service.dart';

void main() {
  group('BackgroundTranslationService', () {
    final service = BackgroundTranslationService();

    test('starts with 0 active jobs', () {
      expect(service.activeJobs, 0);
      expect(service.maxConcurrentJobs, 2);
    });

    test('sets max concurrent jobs', () {
      service.setMaxConcurrentJobs(3);
      expect(service.maxConcurrentJobs, 3);
    });

    test('clamps max jobs between 1 and 5', () {
      service.setMaxConcurrentJobs(0);
      expect(service.maxConcurrentJobs, 1);
      
      service.setMaxConcurrentJobs(10);
      expect(service.maxConcurrentJobs, 5);
    });

    test('gets all jobs (empty initially)', () {
      final jobs = service.getAllJobs();
      expect(jobs, isEmpty);
    });

    test('gets null for non-existent job', () {
      expect(service.getJob('non-existent'), isNull);
    });

    test('cancel non-existent job does not throw', () {
      expect(() => service.cancelJob('non-existent'), returnsNormally);
    });
  });
}
