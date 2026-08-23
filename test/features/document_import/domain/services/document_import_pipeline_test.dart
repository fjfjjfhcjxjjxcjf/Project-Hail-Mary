import 'package:flutter_test/flutter_test';
import 'package:project_hail_mary/features/document_import/domain/services/document_import_pipeline.dart';

void main() {
  group('DocumentImportPipeline', () {
    test('creates pipeline instance', () {
      final pipeline = DocumentImportPipeline();
      expect(pipeline, isNotNull);
    });

    test('pipeline has required methods', () {
      final pipeline = DocumentImportPipeline();
      expect(pipeline.importDocument, isA<Function>());
    });
  });
}
