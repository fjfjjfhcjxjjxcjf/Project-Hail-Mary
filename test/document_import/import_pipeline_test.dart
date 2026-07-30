import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:holkimanyus/features/document_import/data/parsers/txt_parser.dart';
import 'package:holkimanyus/features/document_import/data/parsers/pdf_parser.dart';
import 'package:holkimanyus/features/document_import/data/file_type_detector.dart';
import 'package:holkimanyus/features/document_import/data/parser_registry.dart';
import 'package:holkimanyus/features/document_import/domain/entities/document_parser.dart';
import 'package:holkimanyus/features/document_import/domain/services/document_import_pipeline.dart';

void main() {
  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('import_test_');
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  // === TXT Parser Tests ===

  group('TxtParser', () {
    late TxtParser parser;

    setUp(() => parser = TxtParser());

    test('parses a valid text file', () async {
      final file = File('${tempDir.path}/test.txt');
      await file.writeAsString('Hello World\n\nSecond paragraph');

      final result = await parser.parse(file.path);

      expect(result.isSuccess, isTrue);
      expect(result.content!.extractedText, contains('Hello World'));
      expect(result.content!.pages.length, equals(2));
      expect(result.content!.metadata.parserUsed, equals('TXT/MD Parser'));
    });

    test('returns error for empty file', () async {
      final file = File('${tempDir.path}/empty.txt');
      await file.writeAsString('');

      final result = await parser.parse(file.path);

      expect(result.isError, isTrue);
      expect(result.error!.type, equals(ImportErrorType.fileEmpty));
    });

    test('returns error for nonexistent file', () async {
      final result = await parser.parse('/nonexistent/file.txt');

      expect(result.isError, isTrue);
      expect(result.error!.type, equals(ImportErrorType.fileNotFound));
    });

    test('handles markdown files', () async {
      final file = File('${tempDir.path}/readme.md');
      await file.writeAsString('# Title\n\nBody text');

      final result = await parser.parse(file.path);

      expect(result.isSuccess, isTrue);
      expect(result.content!.pages.length, equals(2));
    });
  });

  // === PDF Parser Tests ===

  group('PdfParser', () {
    late PdfParser parser;

    setUp(() => parser = PdfParser());

    test('returns error for nonexistent file', () async {
      final result = await parser.parse('/nonexistent/file.pdf');

      expect(result.isError, isTrue);
      expect(result.error!.type, equals(ImportErrorType.fileNotFound));
    });

    test('returns error for empty file', () async {
      final file = File('${tempDir.path}/empty.pdf');
      await file.writeAsBytes([]);

      final result = await parser.parse(file.path);

      expect(result.isError, isTrue);
      expect(result.error!.type, equals(ImportErrorType.fileEmpty));
    });

    test('returns error for non-PDF binary file', () async {
      final file = File('${tempDir.path}/fake.pdf');
      await file.writeAsBytes([0x00, 0x01, 0x02, 0x03]);

      final result = await parser.parse(file.path);

      expect(result.isError, isTrue);
      expect(result.error!.type, equals(ImportErrorType.corruptedFile));
    });

    test('validates PDF header before full parse', () async {
      // Not a real PDF but has valid header
      final file = File('${tempDir.path}/header.pdf');
      await file.writeAsBytes([0x25, 0x50, 0x44, 0x46, 0x00]);

      final result = await parser.parse(file.path);

      // Will fail at open but should not be "corrupted header" error
      expect(result.isError, isTrue);
      expect(result.error!.type, isNot(ImportErrorType.corruptedFile));
    });
  });

  // === FileTypeDetector Tests ===

  group('FileTypeDetector', () {
    late FileTypeDetector detector;

    setUp(() => detector = FileTypeDetector());

    test('detects PDF by magic bytes', () async {
      final file = File('${tempDir.path}/test.pdf');
      // %PDF header
      await file.writeAsBytes([0x25, 0x50, 0x44, 0x46, 0x2D, 0x31, 0x2E, 0x34]);

      final detection = await detector.detect(file.path);

      expect(detection.detectedFormat, equals('pdf'));
      expect(detection.confidence, equals(DetectionConfidence.high));
    });

    test('detects TXT by extension', () async {
      final file = File('${tempDir.path}/test.txt');
      await file.writeAsString('hello');

      final detection = await detector.detect(file.path);

      expect(detection.detectedFormat, equals('txt'));
      expect(detection.confidence, isNot(DetectionConfidence.none));
    });

    test('detects PNG by magic bytes', () async {
      final file = File('${tempDir.path}/test.png');
      // PNG header
      await file.writeAsBytes([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]);

      final detection = await detector.detect(file.path);

      expect(detection.detectedFormat, equals('png'));
    });

    test('returns none for unknown extension', () async {
      final detection = await detector.detect('/path/to/file.xyz');

      expect(detection.confidence, equals(DetectionConfidence.none));
    });
  });

  // === ParserRegistry Tests ===

  group('ParserRegistry', () {
    late ParserRegistry registry;

    setUp(() {
      registry = ParserRegistry();
      registry.register(TxtParser());
      registry.register(PdfParser());
    });

    test('finds TXT parser', () {
      final parser = registry.findParser('txt');
      expect(parser, isNotNull);
      expect(parser!.name, equals('TXT/MD Parser'));
    });

    test('finds PDF parser', () {
      final parser = registry.findParser('pdf');
      expect(parser, isNotNull);
      expect(parser!.name, equals('PDF Parser'));
    });

    test('returns null for unknown format', () {
      final parser = registry.findParser('xyz');
      expect(parser, isNull);
    });

    test('reports correct supported extensions', () {
      final exts = registry.supportedExtensions;
      expect(exts, contains('txt'));
      expect(exts, contains('pdf'));
      expect(exts, contains('md'));
    });

    test('supports method works', () {
      expect(registry.supports('txt'), isTrue);
      expect(registry.supports('pdf'), isTrue);
      expect(registry.supports('xyz'), isFalse);
    });

    test('does not register duplicate extensions', () {
      final countBefore = registry.parsers.length;
      registry.register(TxtParser()); // Duplicate
      expect(registry.parsers.length, equals(countBefore));
    });

    test('clear removes all parsers', () {
      registry.clear();
      expect(registry.parsers, isEmpty);
    });
  });

  // === DocumentImportPipeline Tests ===

  group('DocumentImportPipeline', () {
    late DocumentImportPipeline pipeline;

    setUp(() => pipeline = DocumentImportPipeline());

    test('imports a text file', () async {
      final file = File('${tempDir.path}/test.txt');
      await file.writeAsString('Hello World');

      final result = await pipeline.importDocument(file.path);

      expect(result.isSuccess, isTrue);
      expect(result.content!.extractedText, equals('Hello World'));
      expect(result.parserName, equals('TXT/MD Parser'));
      expect(result.elapsedTime.inMilliseconds, greaterThanOrEqualTo(0));
    });

    test('returns error for empty path', () async {
      final result = await pipeline.importDocument('');

      expect(result.isError, isTrue);
      expect(result.error!.type, equals(ImportErrorType.fileNotFound));
    });

    test('returns error for unsupported format', () async {
      final result = await pipeline.importDocument('/path/to/file.xyz');

      expect(result.isError, isTrue);
      expect(result.error!.type, equals(ImportErrorType.unsupportedFormat));
    });

    test('supports extension check', () {
      expect(pipeline.isSupported('txt'), isTrue);
      expect(pipeline.isSupported('pdf'), isTrue);
      expect(pipeline.isSupported('xyz'), isFalse);
    });

    test('reports metadata correctly', () async {
      final file = File('${tempDir.path}/meta.txt');
      await file.writeAsString('Some content');

      final result = await pipeline.importDocument(file.path);

      expect(result.isSuccess, isTrue);
      expect(result.content!.metadata.pageCount, greaterThanOrEqualTo(1));
      expect(result.content!.metadata.fileSizeBytes, greaterThan(0));
      expect(result.content!.metadata.parserUsed, isNotEmpty);
    });

    test('cancellation token works', () async {
      final token = CancellationToken();
      token.cancel();

      final file = File('${tempDir.path}/test.txt');
      await file.writeAsString('Hello');

      final result = await pipeline.importDocument(
        file.path,
        token: token,
      );

      expect(result.isError, isTrue);
      expect(result.error!.type, equals(ImportErrorType.cancelled));
    });
  });
}
