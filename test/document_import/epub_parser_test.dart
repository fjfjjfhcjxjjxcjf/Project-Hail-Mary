import 'dart:io';
import 'dart:convert';
import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:holkimanyus/features/document_import/data/parsers/epub_parser.dart';
import 'package:holkimanyus/features/document_import/data/parser_registry.dart';
import 'package:holkimanyus/features/document_import/domain/entities/document_parser.dart';
import 'package:holkimanyus/features/document_import/domain/entities/document_content.dart';
import 'package:holkimanyus/features/document_import/domain/services/document_import_pipeline.dart';

void main() {
  late Directory tempDir;
  late EpubParser parser;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('epub_test_');
    parser = EpubParser();
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  /// Create a minimal valid EPUB file for testing.
  Future<String> _createTestEpub({
    String? title,
    String? author,
    String? language,
    List<String>? chapters,
    List<String>? chapterTitles,
  }) async {
    final archive = Archive();

    // mimetype (must be first, uncompressed)
    archive.addFile(ArchiveFile('mimetype', 20,
        utf8.encode('application/epub+zip')));

    // META-INF/container.xml
    archive.addFile(ArchiveFile('META-INF/container.xml', 200, utf8.encode('''
<?xml version="1.0" encoding="UTF-8"?>
<container version="1.0" xmlns="urn:oasis:names:tc:opendocument:xmlns:container">
  <rootfiles>
    <rootfile full-path="OEBPS/content.opf" media-type="application/oebps-package+xml"/>
  </rootfiles>
</container>
''')));

    // OPF content
    final manifestItems = StringBuffer();
    final spineRefs = StringBuffer();

    // Always add toc.ncx
    manifestItems.writeln('''
    <item id="ncx" href="toc.ncx" media-type="application/x-dtbncx+xml"/>''');

    // Add chapters
    final chapterFiles = chapters ?? ['Chapter 1 content'];
    final titles = chapterTitles ?? ['Chapter 1'];

    for (var i = 0; i < chapterFiles.length; i++) {
      manifestItems.writeln('''
    <item id="chapter$i" href="chapter$i.xhtml" media-type="application/xhtml+xml"/>''');
      spineRefs.writeln('    <itemref idref="chapter$i"/>');
    }

    archive.addFile(ArchiveFile('OEBPS/content.opf', 500, utf8.encode('''
<?xml version="1.0" encoding="UTF-8"?>
<package xmlns="http://www.idpf.org/2007/opf" version="2.0">
  <metadata xmlns:dc="http://purl.org/dc/elements/1.1/">
    <dc:title>${title ?? 'Test Book'}</dc:title>
    <dc:creator>${author ?? 'Test Author'}</dc:creator>
    <dc:language>${language ?? 'en'}</dc:language>
    <dc:identifier>test-id-123</dc:identifier>
  </metadata>
  <manifest>
    ${manifestItems.toString()}
  </manifest>
  <spine toc="ncx">
    ${spineRefs.toString()}
  </spine>
</package>
''')));

    // TOC
    archive.addFile(ArchiveFile('OEBPS/toc.ncx', 300, utf8.encode('''
<?xml version="1.0" encoding="UTF-8"?>
<ncx xmlns="http://www.daisy.org/z3986/2005/ncx/" version="2005-1">
  <navMap>
${titles.asMap().entries.map((e) => '    <navPoint id="np${e.key}"><navLabel><text>${e.value}</text></navLabel><content src="chapter${e.key}.xhtml"/></navPoint>').join('\n')}
  </navMap>
</ncx>
''')));

    // Chapter XHTML files
    for (var i = 0; i < chapterFiles.length; i++) {
      archive.addFile(ArchiveFile('OEBPS/chapter$i.xhtml', 200, utf8.encode('''
<?xml version="1.0" encoding="UTF-8"?>
<html xmlns="http://www.w3.org/1999/xhtml">
<head><title>${titles[i]}</title></head>
<body>
  <h1>${titles[i]}</h1>
  <p>${chapterFiles[i]}</p>
</body>
</html>
''')));
    }

    // Write EPUB
    final encoder = ZipEncoder();
    final epubBytes = encoder.encode(archive);
    final path = '${tempDir.path}/test.epub';
    await File(path).writeAsBytes(epubBytes!);
    return path;
  }

  // === EPUB Detection Tests ===

  group('EPUB Detection', () {
    test('valid EPUB passes ZIP + container.xml check', () async {
      final path = await _createTestEpub();
      final result = await parser.parse(path);

      expect(result.isSuccess, isTrue);
    });

    test('non-EPUB ZIP fails container.xml check', () async {
      final archive = Archive();
      archive.addFile(ArchiveFile('not_epub.txt', 10, utf8.encode('hello')));
      final encoder = ZipEncoder();
      final path = '${tempDir.path}/fake.epub';
      await File(path).writeAsBytes(encoder.encode(archive)!);

      final result = await parser.parse(path);

      expect(result.isError, isTrue);
      expect(result.error!.type, equals(ImportErrorType.corruptedFile));
      expect(result.error!.message, contains('container.xml'));
    });

    test('non-ZIP file fails gracefully', () async {
      final path = '${tempDir.path}/fake.epub';
      await File(path).writeAsBytes([0x00, 0x01, 0x02, 0x03]);

      final result = await parser.parse(path);

      expect(result.isError, isTrue);
      expect(result.error!.type, equals(ImportErrorType.corruptedFile));
    });
  });

  // === EPUB Parser Tests ===

  group('EPUB Parser', () {
    test('extracts single chapter text', () async {
      final path = await _createTestEpub(
        chapters: ['Hello World.'],
        chapterTitles: ['Chapter 1'],
      );

      final result = await parser.parse(path);

      expect(result.isSuccess, isTrue);
      expect(result.content!.extractedText, contains('Hello World'));
      expect(result.content!.pages.length, equals(1));
      expect(result.content!.pages[0].text, contains('Hello World'));
    });

    test('extracts multiple chapters in order', () async {
      final path = await _createTestEpub(
        chapters: ['First chapter.', 'Second chapter.', 'Third chapter.'],
        chapterTitles: ['Ch1', 'Ch2', 'Ch3'],
      );

      final result = await parser.parse(path);

      expect(result.isSuccess, isTrue);
      expect(result.content!.pages.length, equals(3));

      final fullText = result.content!.extractedText;
      expect(fullText.indexOf('First chapter'), lessThan(fullText.indexOf('Second chapter')));
      expect(fullText.indexOf('Second chapter'), lessThan(fullText.indexOf('Third chapter')));
    });

    test('preserves heading structure', () async {
      final path = await _createTestEpub(
        chapters: ['Content here.'],
        chapterTitles: ['My Title'],
      );

      final result = await parser.parse(path);

      expect(result.isSuccess, isTrue);
      expect(result.content!.pages[0].text, contains('#'));
    });

    test('returns error for nonexistent file', () async {
      final result = await parser.parse('/nonexistent/book.epub');

      expect(result.isError, isTrue);
      expect(result.error!.type, equals(ImportErrorType.fileNotFound));
    });

    test('returns error for empty file', () async {
      final path = '${tempDir.path}/empty.epub';
      await File(path).writeAsBytes([]);

      final result = await parser.parse(path);

      expect(result.isError, isTrue);
      expect(result.error!.type, equals(ImportErrorType.fileEmpty));
    });
  });

  // === Metadata Tests ===

  group('EPUB Metadata', () {
    test('extracts title and author', () async {
      final path = await _createTestEpub(
        title: 'My Book',
        author: 'John Doe',
      );

      final result = await parser.parse(path);

      expect(result.isSuccess, isTrue);
      expect(result.content!.metadata.title, equals('My Book'));
      expect(result.content!.metadata.author, equals('John Doe'));
    });

    test('extracts language', () async {
      final path = await _createTestEpub(language: 'ja');

      final result = await parser.parse(path);

      expect(result.isSuccess, isTrue);
      expect(result.content!.metadata.detectedLanguage, equals('ja'));
    });

    test('detects RTL language', () async {
      final path = await _createTestEpub(language: 'ar');

      final result = await parser.parse(path);

      expect(result.isSuccess, isTrue);
      expect(result.content!.metadata.readingDirection,
          equals(DocumentReadingDirection.rtl));
    });

    test('records parser name', () async {
      final path = await _createTestEpub();

      final result = await parser.parse(path);

      expect(result.isSuccess, isTrue);
      expect(result.content!.metadata.parserUsed, equals('EPUB Parser'));
    });

    test('records file size', () async {
      final path = await _createTestEpub(chapters: ['Hello']);

      final result = await parser.parse(path);

      expect(result.isSuccess, isTrue);
      expect(result.content!.metadata.fileSizeBytes, greaterThan(0));
    });
  });

  // === ParserRegistry Tests ===

  group('ParserRegistry with EPUB', () {
    late ParserRegistry registry;

    setUp(() {
      registry = ParserRegistry();
      registry.register(EpubParser());
    });

    test('finds EPUB parser', () {
      final p = registry.findParser('epub');
      expect(p, isNotNull);
      expect(p!.name, equals('EPUB Parser'));
    });

    test('supports epub extension', () {
      expect(registry.supports('epub'), isTrue);
    });
  });

  // === Pipeline Integration Tests ===

  group('Pipeline with EPUB', () {
    late DocumentImportPipeline pipeline;

    setUp(() => pipeline = DocumentImportPipeline());

    test('imports EPUB through pipeline', () async {
      final path = await _createTestEpub(
        chapters: ['Pipeline test content.'],
      );

      final result = await pipeline.importDocument(path);

      expect(result.isSuccess, isTrue);
      expect(result.content!.extractedText, contains('Pipeline test'));
      expect(result.parserName, equals('EPUB Parser'));
    });

    test('reports warnings for missing content files', () async {
      // Create EPUB with a chapter reference that doesn't exist
      final archive = Archive();
      archive.addFile(ArchiveFile('mimetype', 20,
          utf8.encode('application/epub+zip')));
      archive.addFile(ArchiveFile('META-INF/container.xml', 200, utf8.encode('''
<?xml version="1.0" encoding="UTF-8"?>
<container version="1.0" xmlns="urn:oasis:names:tc:opendocument:xmlns:container">
  <rootfiles>
    <rootfile full-path="OEBPS/content.opf" media-type="application/oebps-package+xml"/>
  </rootfiles>
</container>
''')));
      archive.addFile(ArchiveFile('OEBPS/content.opf', 300, utf8.encode('''
<?xml version="1.0" encoding="UTF-8"?>
<package xmlns="http://www.idpf.org/2007/opf" version="2.0">
  <metadata xmlns:dc="http://purl.org/dc/elements/1.1/">
    <dc:title>Warning Test</dc:title>
    <dc:language>en</dc:language>
  </metadata>
  <manifest>
    <item id="ch1" href="ch1.xhtml" media-type="application/xhtml+xml"/>
  </manifest>
  <spine>
    <itemref idref="ch1"/>
  </spine>
</package>
''')));
      // Note: ch1.xhtml is NOT included in archive

      final encoder = ZipEncoder();
      final path = '${tempDir.path}/warning.epub';
      await File(path).writeAsBytes(encoder.encode(archive)!);

      final result = await pipeline.importDocument(path);

      // Should either succeed with warnings or fail with clear error
      if (result.isSuccess) {
        expect(result.hasWarnings, isTrue);
      } else {
        expect(result.isError, isTrue);
      }
    });
  });

  // === Cancellation Tests ===

  group('Cancellation', () {
    test('cancelled token stops import', () async {
      final token = CancellationToken();
      token.cancel();

      final pipeline = DocumentImportPipeline();
      final path = await _createTestEpub();

      final result = await pipeline.importDocument(path, token: token);

      expect(result.isError, isTrue);
      expect(result.error!.type, equals(ImportErrorType.cancelled));
    });
  });

  // === Performance Tests ===

  group('Performance', () {
    test('reports elapsed time', () async {
      final path = await _createTestEpub(
        chapters: ['Test'],
      );

      final result = await parser.parse(path);

      expect(result.isSuccess, isTrue);
      expect(result.elapsedTime.inMilliseconds, greaterThanOrEqualTo(0));
    });
  });
}
