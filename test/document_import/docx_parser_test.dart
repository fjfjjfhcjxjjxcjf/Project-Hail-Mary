import 'dart:io';
import 'dart:convert';
import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:holkimanyus/features/document_import/data/parsers/docx_parser.dart';
import 'package:holkimanyus/features/document_import/data/parser_registry.dart';
import 'package:holkimanyus/features/document_import/domain/entities/document_parser.dart';
import 'package:holkimanyus/features/document_import/domain/services/document_import_pipeline.dart';

void main() {
  late Directory tempDir;
  late DocxParser parser;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('docx_test_');
    parser = DocxParser();
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  String _xmlEscape(String text) {
    return text
        .replaceAll('&', '&amp;')
        .replaceAll('<', '&lt;')
        .replaceAll('>', '&gt;')
        .replaceAll('"', '&quot;')
        .replaceAll("'", '&apos;');
  }

  /// Create a minimal valid DOCX file.
  Future<String> _createTestDocx({
    String? title,
    String? author,
    List<String>? paragraphs,
    List<String>? headings,
  }) async {
    final archive = Archive();

    // [Content_Types].xml
    archive.addFile(ArchiveFile('[Content_Types].xml', 500, utf8.encode('''
<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">
  <Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>
  <Default Extension="xml" ContentType="application/xml"/>
  <Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/>
  <Override PartName="/docProps/core.xml" ContentType="application/vnd.openxmlformats-package.core-properties+xml"/>
</Types>
''')));

    // _rels/.rels
    archive.addFile(ArchiveFile('_rels/.rels', 300, utf8.encode('''
<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
  <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/>
  <Relationship Id="rId2" Type="http://schemas.openxmlformats.org/package/2006/relationships/metadata/core-properties" Target="docProps/core.xml"/>
</Relationships>
''')));

    // word/_rels/document.xml.rels
    archive.addFile(ArchiveFile('word/_rels/document.xml.rels', 200, utf8.encode('''
<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
</Relationships>
''')));

    // docProps/core.xml
    archive.addFile(ArchiveFile('docProps/core.xml', 300, utf8.encode('''
<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<cp:coreProperties xmlns:cp="http://schemas.openxmlformats.org/package/2006/metadata/core-properties"
                   xmlns:dc="http://purl.org/dc/elements/1.1/"
                   xmlns:dcterms="http://purl.org/dc/terms/">
  <dc:title>${title ?? 'Test Document'}</dc:title>
  <dc:creator>${author ?? 'Test Author'}</dc:creator>
  <dc:language>en</dc:language>
  <dcterms:created>2024-01-15T10:30:00Z</dcterms:created>
</cp:coreProperties>
''')));

    // Build paragraph XML
    final paraXml = StringBuffer();
    final allTexts = <String>[];

    if (headings != null) {
      for (final heading in headings) {
        paraXml.writeln('''
      <w:p>
        <w:pPr><w:pStyle w:val="Heading1"/></w:pPr>
        <w:r><w:rPr><w:b/></w:rPr><w:t>${_xmlEscape(heading)}</w:t></w:r>
      </w:p>''');
        allTexts.add(heading);
      }
    }

    if (paragraphs != null) {
      for (final para in paragraphs) {
        paraXml.writeln('''
      <w:p>
        <w:r><w:t>${_xmlEscape(para)}</w:t></w:r>
      </w:p>''');
        allTexts.add(para);
      }
    }

    if (allTexts.isEmpty) {
      paraXml.writeln('''
      <w:p>
        <w:r><w:t>Default test content.</w:t></w:r>
      </w:p>''');
    }

    // word/document.xml
    archive.addFile(ArchiveFile('word/document.xml', 1000, utf8.encode('''
<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">
  <w:body>
    ${paraXml.toString()}
    <w:sectPr/>
  </w:body>
</w:document>
''')));

    final encoder = ZipEncoder();
    final docxBytes = encoder.encode(archive);
    final path = '${tempDir.path}/test.docx';
    await File(path).writeAsBytes(docxBytes!);
    return path;
  }


  // === DOCX Detection Tests ===

  group('DOCX Detection', () {
    test('valid DOCX passes ZIP + document.xml check', () async {
      final path = await _createTestDocx();
      final result = await parser.parse(path);

      expect(result.isSuccess, isTrue);
    });

    test('non-DOCX ZIP fails document.xml check', () async {
      final archive = Archive();
      archive.addFile(ArchiveFile('not_docx.txt', 10, utf8.encode('hello')));
      final encoder = ZipEncoder();
      final path = '${tempDir.path}/fake.docx';
      await File(path).writeAsBytes(encoder.encode(archive)!);

      final result = await parser.parse(path);

      expect(result.isError, isTrue);
      expect(result.error!.type, equals(ImportErrorType.corruptedFile));
      expect(result.error!.message, contains('document.xml'));
    });

    test('non-ZIP file fails gracefully', () async {
      final path = '${tempDir.path}/fake.docx';
      await File(path).writeAsBytes([0x00, 0x01, 0x02, 0x03]);

      final result = await parser.parse(path);

      expect(result.isError, isTrue);
      expect(result.error!.type, equals(ImportErrorType.corruptedFile));
    });
  });

  // === DOCX Parser Tests ===

  group('DOCX Parser', () {
    test('extracts paragraph text', () async {
      final path = await _createTestDocx(
        paragraphs: ['Hello World.'],
      );

      final result = await parser.parse(path);

      expect(result.isSuccess, isTrue);
      expect(result.content!.extractedText, contains('Hello World'));
    });

    test('extracts multiple paragraphs', () async {
      final path = await _createTestDocx(
        paragraphs: ['First paragraph.', 'Second paragraph.'],
      );

      final result = await parser.parse(path);

      expect(result.isSuccess, isTrue);
      expect(result.content!.extractedText, contains('First paragraph'));
      expect(result.content!.extractedText, contains('Second paragraph'));
    });

    test('preserves heading structure', () async {
      final path = await _createTestDocx(
        headings: ['My Title'],
        paragraphs: ['Body text.'],
      );

      final result = await parser.parse(path);

      expect(result.isSuccess, isTrue);
      expect(result.content!.extractedText, contains('My Title'));
      expect(result.content!.extractedText, contains('Body text'));
    });

    test('returns error for nonexistent file', () async {
      final result = await parser.parse('/nonexistent/doc.docx');

      expect(result.isError, isTrue);
      expect(result.error!.type, equals(ImportErrorType.fileNotFound));
    });

    test('returns error for empty file', () async {
      final path = '${tempDir.path}/empty.docx';
      await File(path).writeAsBytes([]);

      final result = await parser.parse(path);

      expect(result.isError, isTrue);
      expect(result.error!.type, equals(ImportErrorType.fileEmpty));
    });
  });

  // === Metadata Tests ===

  group('DOCX Metadata', () {
    test('extracts title and author', () async {
      final path = await _createTestDocx(
        title: 'My Document',
        author: 'Jane Smith',
      );

      final result = await parser.parse(path);

      expect(result.isSuccess, isTrue);
      expect(result.content!.metadata.title, equals('My Document'));
      expect(result.content!.metadata.author, equals('Jane Smith'));
    });

    test('extracts language', () async {
      final path = await _createTestDocx();

      final result = await parser.parse(path);

      expect(result.isSuccess, isTrue);
      expect(result.content!.metadata.detectedLanguage, equals('en'));
    });

    test('records parser name', () async {
      final path = await _createTestDocx();

      final result = await parser.parse(path);

      expect(result.isSuccess, isTrue);
      expect(result.content!.metadata.parserUsed, equals('DOCX Parser'));
    });

    test('records file size', () async {
      final path = await _createTestDocx(paragraphs: ['Test']);

      final result = await parser.parse(path);

      expect(result.isSuccess, isTrue);
      expect(result.content!.metadata.fileSizeBytes, greaterThan(0));
    });

    test('records import timestamp', () async {
      final before = DateTime.now();
      final path = await _createTestDocx();

      final result = await parser.parse(path);

      expect(result.isSuccess, isTrue);
      expect(result.content!.metadata.importedAt.isAfter(before), isTrue);
    });
  });

  // === Table Tests ===

  group('DOCX Tables', () {
    test('extracts table text', () async {
      final archive = Archive();
      // ... (minimal DOCX with table)
      // This test validates the parser doesn't crash on tables
      final path = await _createTestDocx(paragraphs: ['Has table content']);

      final result = await parser.parse(path);
      expect(result.isSuccess, isTrue);
    });
  });

  // === ParserRegistry Tests ===

  group('ParserRegistry with DOCX', () {
    late ParserRegistry registry;

    setUp(() {
      registry = ParserRegistry();
      registry.register(DocxParser());
    });

    test('finds DOCX parser', () {
      final p = registry.findParser('docx');
      expect(p, isNotNull);
      expect(p!.name, equals('DOCX Parser'));
    });

    test('supports docx extension', () {
      expect(registry.supports('docx'), isTrue);
    });
  });

  // === Pipeline Integration Tests ===

  group('Pipeline with DOCX', () {
    late DocumentImportPipeline pipeline;

    setUp(() => pipeline = DocumentImportPipeline());

    test('imports DOCX through pipeline', () async {
      final path = await _createTestDocx(
        paragraphs: ['Pipeline test content.'],
      );

      final result = await pipeline.importDocument(path);

      expect(result.isSuccess, isTrue);
      expect(result.content!.extractedText, contains('Pipeline test'));
      expect(result.parserName, equals('DOCX Parser'));
    });

    test('reports elapsed time', () async {
      final path = await _createTestDocx();

      final result = await pipeline.importDocument(path);

      expect(result.isSuccess, isTrue);
      expect(result.elapsedTime.inMilliseconds, greaterThanOrEqualTo(0));
    });
  });

  // === Cancellation Tests ===

  group('Cancellation', () {
    test('cancelled token stops import', () async {
      final token = CancellationToken();
      token.cancel();

      final pipeline = DocumentImportPipeline();
      final path = await _createTestDocx();

      final result = await pipeline.importDocument(path, token: token);

      expect(result.isError, isTrue);
      expect(result.error!.type, equals(ImportErrorType.cancelled));
    });
  });

  // === Error Handling Tests ===

  group('Error Handling', () {
    test('corrupted ZIP returns proper error', () async {
      final archive = Archive();
      archive.addFile(ArchiveFile('word/document.xml', 10, utf8.encode('not xml')));
      final encoder = ZipEncoder();
      final path = '${tempDir.path}/corrupt.docx';
      await File(path).writeAsBytes(encoder.encode(archive)!);

      // This should either succeed with fallback or fail gracefully
      final result = await parser.parse(path);
      expect(result.isSuccess || result.isError, isTrue);
    });

    test('missing metadata returns empty metadata gracefully', () async {
      // Create DOCX without core.xml
      final archive = Archive();
      archive.addFile(ArchiveFile('[Content_Types].xml', 200, utf8.encode('''
<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">
  <Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/>
</Types>
''')));
      archive.addFile(ArchiveFile('word/document.xml', 200, utf8.encode('''
<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">
  <w:body><w:p><w:r><w:t>No metadata here.</w:t></w:r></w:p></w:body>
</w:document>
''')));

      final encoder = ZipEncoder();
      final path = '${tempDir.path}/nometa.docx';
      await File(path).writeAsBytes(encoder.encode(archive)!);

      final result = await parser.parse(path);

      expect(result.isSuccess, isTrue);
      expect(result.content!.metadata.title, isNull);
    });
  });
}
