import 'dart:io';
import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:holkimanyus/features/document_import/data/parsers/comic_parser.dart';
import 'package:holkimanyus/features/document_import/domain/entities/document_parser.dart';
import 'package:holkimanyus/features/document_import/domain/entities/document_content.dart';
import 'package:holkimanyus/features/document_import/domain/services/document_import_pipeline.dart';

void main() {
  late Directory tempDir;
  late ComicParser parser;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('comic_test_');
    parser = ComicParser();
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  /// Create a test CBZ file with images.
  Future<String> _createTestCbz({
    int pageCount = 3,
    List<String>? pageNames,
  }) async {
    final archive = Archive();
    final names = pageNames ??
        List.generate(pageCount, (i) => 'page${(i + 1).toString().padLeft(3, '0')}.jpg');

    for (var i = 0; i < names.length; i++) {
      // Create a minimal JPEG header (not a real image, but valid for testing)
      final fakeImage = [
        0xFF, 0xD8, 0xFF, 0xE0, // JPEG SOI + APP0 marker
        ...List.generate(100, (j) => j % 256), // fake data
      ];
      archive.addFile(ArchiveFile('images/${names[i]}', fakeImage.length, fakeImage));
    }

    final encoder = ZipEncoder();
    final path = '${tempDir.path}/test.cbz';
    await File(path).writeAsBytes(encoder.encode(archive)!);
    return path;
  }

  // === CBZ Detection Tests ===

  group('CBZ Detection', () {
    test('valid CBZ passes ZIP check', () async {
      final path = await _createTestCbz();
      final result = await parser.parse(path);

      expect(result.isSuccess, isTrue);
    });

    test('non-ZIP file fails gracefully', () async {
      final path = '${tempDir.path}/fake.cbz';
      await File(path).writeAsBytes([0x00, 0x01, 0x02, 0x03]);

      final result = await parser.parse(path);

      expect(result.isError, isTrue);
      expect(result.error!.type, equals(ImportErrorType.corruptedFile));
    });
  });

  // === Comic Parser Tests ===

  group('Comic Parser', () {
    test('extracts pages in order', () async {
      final path = await _createTestCbz(
        pageNames: ['page001.jpg', 'page002.jpg', 'page003.jpg'],
      );

      final result = await parser.parse(path);

      expect(result.isSuccess, isTrue);
      expect(result.content!.pages.length, equals(3));
      expect(result.content!.images.length, equals(3));
    });

    test('sorts pages naturally (page01 < page02 < page10)', () async {
      final path = await _createTestCbz(
        pageNames: ['page10.jpg', 'page02.jpg', 'page01.jpg'],
      );

      final result = await parser.parse(path);

      expect(result.isSuccess, isTrue);
      expect(result.content!.pages[0].text, contains('page01'));
      expect(result.content!.pages[1].text, contains('page02'));
      expect(result.content!.pages[2].text, contains('page10'));
    });

    test('handles nested folders', () async {
      final path = await _createTestCbz(
        pageNames: ['chapter1/page001.jpg'],
      );

      final result = await parser.parse(path);

      expect(result.isSuccess, isTrue);
      expect(result.content!.pages.length, equals(1));
    });

    test('returns error for empty archive', () async {
      final archive = Archive();
      final encoder = ZipEncoder();
      final path = '${tempDir.path}/empty.cbz';
      await File(path).writeAsBytes(encoder.encode(archive)!);

      final result = await parser.parse(path);

      expect(result.isError, isTrue);
      expect(result.error!.type, equals(ImportErrorType.parseFailed));
      expect(result.error!.message, contains('No images'));
    });

    test('returns error for nonexistent file', () async {
      final result = await parser.parse('/nonexistent/comic.cbz');

      expect(result.isError, isTrue);
      expect(result.error!.type, equals(ImportErrorType.fileNotFound));
    });

    test('returns error for empty file', () async {
      final path = '${tempDir.path}/empty.cbz';
      await File(path).writeAsBytes([]);

      final result = await parser.parse(path);

      expect(result.isError, isTrue);
      expect(result.error!.type, equals(ImportErrorType.fileEmpty));
    });

    test('skips non-image files gracefully', () async {
      final archive = Archive();
      // Add some non-image files
      archive.addFile(ArchiveFile('README.txt', 10, [0, 0, 0]));
      archive.addFile(ArchiveFile('meta.xml', 10, [0, 0, 0]));
      // Add one real image
      archive.addFile(ArchiveFile('page001.jpg', 100,
          List.generate(100, (i) => i % 256)));

      final encoder = ZipEncoder();
      final path = '${tempDir.path}/mixed.cbz';
      await File(path).writeAsBytes(encoder.encode(archive)!);

      final result = await parser.parse(path);

      expect(result.isSuccess, isTrue);
      expect(result.content!.pages.length, equals(1));
    });
  });

  // === Metadata Tests ===

  group('Comic Metadata', () {
    test('records parser name', () async {
      final path = await _createTestCbz();

      final result = await parser.parse(path);

      expect(result.isSuccess, isTrue);
      expect(result.content!.metadata.parserUsed, equals('Comic Parser'));
    });

    test('records file size', () async {
      final path = await _createTestCbz();

      final result = await parser.parse(path);

      expect(result.isSuccess, isTrue);
      expect(result.content!.metadata.fileSizeBytes, greaterThan(0));
    });

    test('records page count', () async {
      final path = await _createTestCbz(pageCount: 5);

      final result = await parser.parse(path);

      expect(result.isSuccess, isTrue);
      expect(result.content!.metadata.pageCount, equals(5));
    });

    test('detects RTL from CJK filenames', () async {
      final path = await _createTestCbz(
        pageNames: ['第1頁.jpg', '第2頁.jpg'],
      );

      final result = await parser.parse(path);

      expect(result.isSuccess, isTrue);
      expect(result.content!.metadata.readingDirection,
          equals(DocumentReadingDirection.rtl));
    });
  });

  // === Pipeline Integration Tests ===

  group('Pipeline with CBZ', () {
    late DocumentImportPipeline pipeline;

    setUp(() => pipeline = DocumentImportPipeline());

    test('imports CBZ through pipeline', () async {
      final path = await _createTestCbz();

      final result = await pipeline.importDocument(path);

      expect(result.isSuccess, isTrue);
      expect(result.content!.images.isNotEmpty, isTrue);
      expect(result.parserName, equals('Comic Parser'));
    });

    test('reports elapsed time', () async {
      final path = await _createTestCbz();

      final result = await pipeline.importDocument(path);

      expect(result.isSuccess, isTrue);
      expect(result.elapsedTime.inMilliseconds, greaterThanOrEqualTo(0));
    });

    test('pipeline supports cbz extension', () {
      expect(pipeline.isSupported('cbz'), isTrue);
    });

    test('pipeline supports cbr extension', () {
      expect(pipeline.isSupported('cbr'), isTrue);
    });
  });

  // === Cancellation Tests ===

  group('Cancellation', () {
    test('cancelled token stops import', () async {
      final token = CancellationToken();
      token.cancel();

      final pipeline = DocumentImportPipeline();
      final path = await _createTestCbz();

      final result = await pipeline.importDocument(path, token: token);

      expect(result.isError, isTrue);
      expect(result.error!.type, equals(ImportErrorType.cancelled));
    });
  });

  // === Natural Sort Tests ===

  group('Natural Sort', () {
    test('sorts filenames naturally', () async {
      final path = await _createTestCbz(
        pageNames: ['page20.jpg', 'page03.jpg', 'page01.jpg', 'page10.jpg'],
      );

      final result = await parser.parse(path);

      expect(result.isSuccess, isTrue);
      final texts = result.content!.pages.map((p) => p.text).toList();
      expect(texts[0], contains('page01'));
      expect(texts[1], contains('page03'));
      expect(texts[2], contains('page10'));
      expect(texts[3], contains('page20'));
    });
  });
}
