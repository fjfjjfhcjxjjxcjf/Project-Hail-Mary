import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:holkimanyus/core/services/export_storage_helper.dart';
import 'package:holkimanyus/core/services/simple_translation_engine.dart';
import 'package:holkimanyus/features/document_import/data/parsers/pdf_layout_parser.dart';
import 'package:holkimanyus/features/document_import/data/parsers/subtitle_parser.dart';
import 'package:holkimanyus/features/document_import/domain/entities/document_element.dart';
import 'package:holkimanyus/features/document_import/domain/services/layout_exporter.dart';
import 'package:holkimanyus/features/document_translation/data/translation_memory_service.dart';
import 'package:holkimanyus/features/manga_translation/data/manga_loader_service.dart';
import 'package:image/image.dart' as img;
import 'package:syncfusion_flutter_pdf/pdf.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('SubtitleParser (.srt and .vtt)', () {
    test('parses SRT and preserves timestamps verbatim on export', () {
      const srt = '''1
00:00:01,500 --> 00:00:04,200
Hello world.

2
00:00:05,000 --> 00:00:08,125
Line one
Line two
''';
      final cues = SubtitleParser.parse(srt, ext: 'srt');
      expect(cues.length, 2);
      expect(cues[0].timecode, '00:00:01,500 --> 00:00:04,200');
      expect(cues[1].text, 'Line one\nLine two');

      cues[0].translatedText = 'سلام دنیا.';
      cues[1].translatedText = 'خط اول\nخط دوم';
      final exported = SubtitleParser.formatSrt(cues);
      expect(exported, contains('00:00:01,500 --> 00:00:04,200'));
      expect(exported, contains('سلام دنیا.'));
      expect(exported, contains('00:00:05,000 --> 00:00:08,125'));
      expect(exported, contains('خط اول\nخط دوم'));
    });

    test('parses VTT skipping NOTE/STYLE blocks and preserves cue settings', () {
      const vtt = '''WEBVTT - Sample

NOTE This comment must be skipped

STYLE
::cue { color: white; }

intro
00:01:02.300 --> 00:01:05.800 align:start position:10%
Welcome aboard.

01:10.000 --> 01:12.500
Ready for launch?
''';
      final cues = SubtitleParser.parse(vtt, ext: 'vtt');
      expect(cues.length, 2);
      expect(cues[0].identifier, 'intro');
      expect(cues[0].timecode, '00:01:02.300 --> 00:01:05.800 align:start position:10%');
      expect(cues[1].text, 'Ready for launch?');

      cues[0].translatedText = 'خوش آمدید.';
      cues[1].translatedText = 'آماده پرتاب هستید؟';
      final exportedVtt = SubtitleParser.formatVtt(cues);
      expect(exportedVtt, startsWith('WEBVTT\n\n'));
      expect(
        exportedVtt,
        contains('00:01:02.300 --> 00:01:05.800 align:start position:10%'),
      );
      expect(exportedVtt, contains('خوش آمدید.'));

      final convertedSrt = SubtitleParser.formatSrt(cues);
      expect(convertedSrt, contains('00:01:02,300 --> 00:01:05,800'));
      expect(convertedSrt, contains('00:01:10,000 --> 00:01:12,500'));
    });
  });

  group('PdfLayoutParser.cleanPdfKerning', () {
    test('fixes split capital letters without altering A, I, or newlines', () {
      expect(cleanPdfKerning('Y ou said T o go.'), 'You said To go.');
      expect(cleanPdfKerning('I am reading A book.'), 'I am reading A book.');
      expect(cleanPdfKerning('End B\nstart next line'), 'End B\nstart next line');
    });
  });

  group('MangaLoaderService universal formats', () {
    test('accepts all comic image extensions and ignores __MACOSX/hidden files', () {
      for (final ext in ['jpg', 'jpeg', 'png', 'webp', 'bmp', 'gif']) {
        expect(
          MangaLoaderService.isSupportedImageName('chapter/page_01.$ext'),
          isTrue,
          reason: '.$ext should be supported',
        );
      }
      expect(
        MangaLoaderService.isSupportedImageName('__MACOSX/chapter/._page_01.png'),
        isFalse,
      );
      expect(MangaLoaderService.isSupportedImageName('.DS_Store'), isFalse);
      expect(
        MangaLoaderService.naturalCompare('page_2.jpg', 'page_10.jpg'),
        lessThan(0),
      );
    });

    test('detects ZIP vs RAR archive magic bytes accurately', () {
      final zipHeader = Uint8List.fromList([0x50, 0x4B, 0x03, 0x04, 0x14]);
      final rarHeader = Uint8List.fromList([0x52, 0x61, 0x72, 0x21, 0x1A]);
      expect(MangaLoaderService.isZipArchiveBytes(zipHeader), isTrue);
      expect(MangaLoaderService.isRarArchiveBytes(zipHeader), isFalse);
      expect(MangaLoaderService.isRarArchiveBytes(rarHeader), isTrue);
      expect(MangaLoaderService.isZipArchiveBytes(rarHeader), isFalse);
    });

    test('extractEmbeddedImagesFromPdfBytes extracts embedded JPEG pages', () {
      final canvas = img.Image(width: 240, height: 320);
      img.fill(canvas, color: img.ColorRgb8(240, 240, 240));
      for (int y = 10; y < 310; y += 3) {
        for (int x = 10; x < 230; x += 3) {
          canvas.setPixelRgb(x, y, (x * 7) % 255, (y * 5) % 255, (x + y) % 255);
        }
      }
      final jpg = Uint8List.fromList(img.encodeJpg(canvas, quality: 95));

      final pdfBytes = BytesBuilder()
        ..add(utf8.encode('%PDF-1.4\n1 0 obj\n<< /Subtype /Image >>\nstream\n'))
        ..add(jpg)
        ..add(utf8.encode('\nendstream\nendobj\n%%EOF'));

      final extracted =
          MangaLoaderService.extractEmbeddedImagesFromPdfBytes(pdfBytes.toBytes());
      expect(extracted.length, 1);
      final decoded = img.decodeJpg(extracted.first);
      expect(decoded, isNotNull);
      expect(decoded!.width, 240);
      expect(decoded.height, 320);
    });

    test('extractEmbeddedImagesFromPdfBytes decodes FlateDecode RGB XObject streams', () {
      const w = 120;
      const h = 160;
      final rgbBytes = Uint8List(w * h * 3);
      for (int i = 0; i < w * h; i++) {
        rgbBytes[i * 3] = 220;
        rgbBytes[i * 3 + 1] = 180;
        rgbBytes[i * 3 + 2] = 90;
      }
      final deflated = ZLibEncoder().encode(rgbBytes);
      final pdfBytes = BytesBuilder()
        ..add(utf8.encode(
          '%PDF-1.5\n5 0 obj\n<< /Type /XObject /Subtype /Image /Width $w /Height $h '
          '/ColorSpace /DeviceRGB /BitsPerComponent 8 /Filter /FlateDecode /Length 9 0 R >>\nstream\n',
        ))
        ..add(deflated)
        ..add(utf8.encode('\nendstream\nendobj\n%%EOF'));

      final extracted =
          MangaLoaderService.extractEmbeddedImagesFromPdfBytes(pdfBytes.toBytes());
      expect(extracted.length, 1);
      final decoded = img.decodeJpg(extracted.first);
      expect(decoded, isNotNull);
      expect(decoded!.width, w);
      expect(decoded.height, h);
    });

    test('extractEmbeddedImagesFromPdfBytes decodes Indexed palette and skips SMask/Mask XObjects', () {
      const w = 80;
      const h = 80;
      final palBytes = Uint8List(4 * 3)
        ..[0] = 255
        ..[1] = 255
        ..[2] = 255
        ..[3] = 25
        ..[4] = 45
        ..[5] = 90
        ..[6] = 180
        ..[7] = 60
        ..[8] = 40
        ..[9] = 10
        ..[10] = 120
        ..[11] = 80;
      final palCompressed = ZLibEncoder().encode(palBytes);

      final idxPixels = Uint8List(w * h);
      for (int y = 0; y < h; y++) {
        for (int x = 0; x < w; x++) {
          idxPixels[y * w + x] = ((x + y) % 4);
        }
      }
      final idxCompressed = ZLibEncoder().encode(idxPixels);

      // SMask JPEG (solid white) that MUST be ignored as standalone image
      final maskImg = img.Image(width: w, height: h);
      img.fill(maskImg, color: img.ColorRgb8(255, 255, 255));
      final maskJpg = Uint8List.fromList(img.encodeJpg(maskImg, quality: 90));

      final pdfBytes = BytesBuilder()
        ..add(utf8.encode('%PDF-1.5\n'))
        ..add(utf8.encode('10 0 obj\n<</Filter/FlateDecode/Length ${palCompressed.length}>>\nstream\n'))
        ..add(palCompressed)
        ..add(utf8.encode('\nendstream\nendobj\n'))
        ..add(utf8.encode('11 0 obj\n[/Indexed/DeviceRGB 3 10 0 R]\nendobj\n'))
        ..add(utf8.encode('12 0 obj\n<</Subtype/Image/Width $w/Height $h/BitsPerComponent 8/ColorSpace /DeviceGray/Filter/DCTDecode/Length ${maskJpg.length}>>\nstream\n'))
        ..add(maskJpg)
        ..add(utf8.encode('\nendstream\nendobj\n'))
        ..add(utf8.encode('13 0 obj\n<</Type/XObject/Subtype/Image/Width $w/Height $h/BitsPerComponent 8/ColorSpace 11 0 R/SMask 12 0 R/Filter/FlateDecode/Length ${idxCompressed.length}>>\nstream\n'))
        ..add(idxCompressed)
        ..add(utf8.encode('\nendstream\nendobj\n%%EOF'));

      final extracted = MangaLoaderService.extractEmbeddedImagesFromPdfBytes(
        pdfBytes.toBytes(),
      );
      expect(extracted.length, 1);
      final decoded = img.decodeJpg(extracted.first);
      expect(decoded, isNotNull);
      expect(decoded!.width, w);
      expect(decoded.height, h);
    });
  });

  group('Docs v2.3.0 figure matching, Roman numerals, and Endymion PDF export', () {
    test('detects Roman numeral section headings without false-matching words', () {
      expect(PdfLayoutParser.isStandaloneRomanNumeral('I'), isTrue);
      expect(PdfLayoutParser.isStandaloneRomanNumeral('IV'), isTrue);
      expect(PdfLayoutParser.isStandaloneRomanNumeral('XII'), isTrue);
      expect(PdfLayoutParser.isStandaloneRomanNumeral('Chapter'), isFalse);
      expect(LayoutExporter.isRomanNumeralHeading('III'), isTrue);
      expect(LayoutExporter.isRomanNumeralHeading('Hello'), isFalse);
      expect(ExtractedImage.extractFigureNumber('See Figure 5 below'), 5);
      expect(ExtractedImage.extractFigureNumber('مطابق شکل ۱۲'), 12);
    });

    test('exportPdfBytes resolves [[IMAGE_0]] markers, captions, Roman headings, and footnotes', () async {
      final canvas = img.Image(width: 240, height: 180);
      img.fill(canvas, color: img.ColorRgb8(210, 190, 150));
      final figJpg = Uint8List.fromList(img.encodeJpg(canvas, quality: 90));

      final layout = DocumentLayout(
        defaultDirection: 'rtl',
        title: 'مسیحای آخر',
        author: 'پیتر وسل زاپفه',
        pages: <PageLayout>[
          PageLayout(
            pageNumber: 1,
            elements: <DocumentElement>[
              DocumentElement.textBlock(
                text: 'I',
                orig: 'I',
                label: DocItemLabel.sectionHeader,
              ),
              DocumentElement.textBlock(
                text:
                    'در شب نخست انسان خود را بازیافت و به تصویر زیر نگریست. [FOOTNOTE: ۱ - توضیح پاورقی نخست در پایان صفحه.]\n[[IMAGE_0]]',
                orig: 'In that night man found himself.',
              ),
              DocumentElement.textBlock(
                text: 'II',
                orig: 'II',
                label: DocItemLabel.sectionHeader,
              ),
            ],
          ),
        ],
        extractedImages: <ExtractedImage>[
          ExtractedImage(
            bytes: figJpg,
            isCover: false,
            afterBlockIndex: 1,
            mimeType: 'image/jpeg',
            name: 'plate_0.jpg',
            width: 240,
            height: 180,
            id: 'IMG_0',
            pageIndex: 0,
            caption: 'شکل ۱: طرح نخستین',
          ),
        ],
      );

      final outBytes = await LayoutExporter.exportPdfBytes(
        layout: layout,
        direction: 'rtl',
      );
      expect(outBytes.length, greaterThan(1500));
      expect(String.fromCharCodes(outBytes.sublist(0, 4)), '%PDF');
      final md = LayoutExporter.toMarkdown(layout);
      expect(md, isNot(contains('[[IMAGE_0]]')));
      final html = LayoutExporter.toHtml(layout);
      expect(html, isNot(contains('[[IMAGE_0]]')));
    });
  });

  group('LayoutExporter page numbers & A5 book formatting', () {
    test('uses crisp ASCII digits so 7 and 8 never become V and A', () {
      expect(LayoutExporter.formatPdfPageNumber(1), '1');
      expect(LayoutExporter.formatPdfPageNumber(7), '7');
      expect(LayoutExporter.formatPdfPageNumber(8), '8');
    });

    test('splits collapsed multi-dialogue blocks cleanly and enforces strict explicit chapter headings', () {
      final split = LayoutExporter.splitDialogueParagraphs(
        'به اطراف نگاه کردی. — «اینجا کجاست؟» گفتم: «خانه من است.» — «واقعاً؟»',
      );
      expect(split, [
        'به اطراف نگاه کردی.',
        '«اینجا کجاست؟» گفتم: «خانه من است.»',
        '«واقعاً؟»',
      ]);

      expect(LayoutExporter.isExplicitChapterHeading('فصل ۱: آغاز'), isTrue);
      expect(LayoutExporter.isExplicitChapterHeading('Chapter 2'), isTrue);
      expect(LayoutExporter.isExplicitChapterHeading('Part III'), isTrue);
      // Random short lines or story sentences without trailing periods must NEVER be bold headings
      expect(
        LayoutExporter.isExplicitChapterHeading('در راه خانه بودی'),
        isFalse,
      );
      expect(
        LayoutExporter.isExplicitChapterHeading('ناگهان همه‌چیز آرام شد'),
        isFalse,
      );
    });

    test('ExtractedImage filters tiny icons/logos and preserves plates & large dimensions', () {
      expect(ExtractedImage.isJunkImage('book_cover.jpg', 4000), isTrue);
      expect(
        ExtractedImage.isJunkImage(
          'mandala_plate.png',
          3200,
          width: 600,
          height: 800,
        ),
        isFalse,
      );
      expect(
        ExtractedImage.isJunkImage(
          'publisher_logo.png',
          25000,
          width: 500,
          height: 500,
        ),
        isTrue,
      );
      expect(ExtractedImage.isJunkImage('ex_libris.jpg', 18000), isTrue);
      expect(ExtractedImage.isJunkImage('fuente.png', 18000), isTrue);
      expect(ExtractedImage.isJunkImage('chapter_1_art.jpg', 12000), isFalse);

      expect(
        PdfLayoutParser.isTocOrIndexLine('Chapter 1 The Mandala . . . . xii'),
        isTrue,
      );
      expect(
        PdfLayoutParser.isTocOrIndexLine('Introduction   vii'),
        isTrue,
      );

      final imgBytes = Uint8List.fromList(List.filled(8192, 0xAB));
      final cover = ExtractedImage(
        bytes: imgBytes,
        isCover: true,
        afterBlockIndex: -1,
        mimeType: 'image/jpeg',
        name: 'cover.jpg',
      );
      final inline = ExtractedImage(
        bytes: imgBytes,
        isCover: false,
        afterBlockIndex: 3,
        mimeType: 'image/png',
        name: 'illustration.png',
      );
      final layout = DocumentLayout(
        pages: <PageLayout>[
          PageLayout(
            pageNumber: 1,
            elements: <DocumentElement>[
              DocumentElement.textBlock(text: 'پاراگراف اول'),
            ],
          ),
        ],
        extractedImages: <ExtractedImage>[cover, inline],
      );
      expect(layout.coverImage?.name, 'cover.jpg');
      expect(layout.extractedImages.last.afterBlockIndex, 3);
    });
  });

  group('ExportStorageHelper universal extensions', () {
    test('strips subtitle/comic extensions and produces clean subfolder names', () {
      expect(
        ExportStorageHelper.sanitizeExportFilename('Episode.01.vtt', 'srt'),
        'Episode.01_fa.srt',
      );
      expect(
        ExportStorageHelper.sanitizeBaseTitle('Solo Leveling Ch.05 (z-lib.org).cbz'),
        'Solo_Leveling_Ch.05_fa',
      );
    });
  });

  group('Unmodifiable list regression guards', () {
    test('PageLayout elements and DocumentLayout pages remain modifiable', () {
      final page = PageLayout(
        pageNumber: 1,
        elements: List<DocumentElement>.from(
          [DocumentElement.textBlock(text: 'Hello')],
          growable: true,
        ),
      );
      page.elements[0] = DocumentElement.textBlock(text: 'سلام', orig: 'Hello');
      expect((page.elements[0] as TextBlock).text, 'سلام');

      final layout = DocumentLayout(
        pages: List<PageLayout>.from([page], growable: true),
      );
      layout.pages.add(
        PageLayout(
          pageNumber: 2,
          elements: <DocumentElement>[DocumentElement.textBlock(text: 'Page 2')],
        ),
      );
      expect(layout.pages.length, 2);
    });

    test('GoogleTranslateDirectClient empty input returns growable list', () async {
      final client = GoogleTranslateDirectClient();
      final out = await client.translateParagraphs(const <String>[]);
      out.add('test');
      expect(out, ['test']);
    });
  });

  group('TranslationMemoryService checkpoints', () {
    test('saves, reloads, resumes index-aligned without duplicates, and deletes', () async {
      final tempDir = await Directory.systemTemp.createTemp('hm_mem_test_');
      addTearDown(() async {
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      });

      final service = TranslationMemoryService(
        directoryProvider: () async => tempDir,
      );
      final cp = TranslationCheckpoint(
        jobId: 'book_test_1',
        sourceFilename: 'book.pdf',
        totalBlocks: 3,
        completedBlocks: 1,
        sourceBlocks: const ['Block 1', 'Block 2', 'Block 3'],
        translatedBlocks: const ['بلاک ۱', '', ''],
        status: TranslationCheckpointStatus.pausedQuota,
      );
      await service.saveCheckpoint(cp);

      final listed = await service.listCheckpoints(resumableOnly: true);
      expect(listed.length, 1);
      expect(listed.first.jobId, 'book_test_1');
      expect(listed.first.completedBlocks, 1);
      expect(listed.first.status, TranslationCheckpointStatus.pausedQuota);

      // Simulate resuming block 2 strictly by index without duplicating block 1
      listed.first.translatedBlocks[1] = 'بلاک ۲';
      await service.saveCheckpoint(listed.first);

      final reloaded = await service.loadCheckpoint('book_test_1');
      expect(reloaded, isNotNull);
      expect(reloaded!.totalBlocks, 3);
      expect(reloaded.completedBlocks, 2);
      expect(reloaded.translatedBlocks, ['بلاک ۱', 'بلاک ۲', '']);

      await service.deleteCheckpoint('book_test_1');
      expect(await service.loadCheckpoint('book_test_1'), isNull);
    });
  });

  group('v2.4.0 Universal Export Formatting, ZWNJ Glyph Safety & Strict RTL', () {
    test('bundled TTF fonts have zero-width empty U+200C ZWNJ glyph and render ZWNJ words cleanly in PDF', () async {
      for (final asset in const [
        'assets/fonts/NotoNaskhArabic-Regular.ttf',
        'assets/fonts/NotoSansArabic-Bold.ttf',
      ]) {
        final raw = (await rootBundle.load(asset)).buffer.asUint8List();
        final metrics = LayoutExporter.inspectTtfZeroWidthGlyphMetrics(raw);
        expect(
          metrics.zwnjAdvanceWidth,
          0,
          reason: '$asset U+200C advanceWidth must be 0',
        );
        expect(
          metrics.zwnjGlyphLength,
          0,
          reason: '$asset U+200C glyph outline must be empty (no vertical wall)',
        );
      }

      final layout = DocumentLayout(
        defaultDirection: 'rtl',
        title: 'آزمون نویسه‌های فارسی',
        pages: [
          PageLayout(
            pageNumber: 1,
            elements: [
              DocumentElement.textBlock(
                text: 'می‌خواهد چهره‌ی درمانده‌ی او را می‌بینیم و بازمی‌گردد.',
              ),
            ],
          ),
        ],
      );
      final pdfBytes = await LayoutExporter.exportPdfBytes(
        layout: layout,
        direction: 'rtl',
      );
      expect(pdfBytes.length, greaterThan(1000));
    });

    test('universal chapter breaks insert blank separator pages in PDF and page breaks in EPUB, DOCX, HTML, MD & TXT', () async {
      final layout = DocumentLayout(
        defaultDirection: 'rtl',
        title: 'کتاب نمونه',
        author: 'نویسنده',
        pages: [
          PageLayout(
            pageNumber: 1,
            elements: [
              DocumentElement.textBlock(
                text: 'I',
                label: DocItemLabel.sectionHeader,
              ),
              DocumentElement.textBlock(
                text:
                    'متن نخست با همه ای اندیشه ای زیبا — و بدون خط فاصله‌های اضافی --- در اینجا آمده است. [FOOTNOTE: ۱ - توضیح پاورقی نخست.]',
              ),
              DocumentElement.textBlock(
                text: 'فصل دوم: آغاز راه',
                label: DocItemLabel.sectionHeader,
              ),
              DocumentElement.textBlock(
                text: 'ادامه‌ی داستان در فصل دوم با چهره‌ی آرام و خط دوم همراه است.',
              ),
            ],
          ),
        ],
      );

      // 1. PDF: Title + Chapter 1 page + Page Break directly to Chapter 2 page (NO blank separator page!)
      final pdfBytes = await LayoutExporter.exportPdfBytes(
        layout: layout,
        direction: 'rtl',
      );
      final parsedPdf = PdfDocument(inputBytes: pdfBytes);
      expect(parsedPdf.pages.count, 2);
      final extractor = PdfTextExtractor(parsedPdf);
      for (int p = 0; p < parsedPdf.pages.count; p++) {
        expect(
          extractor.extractText(startPageIndex: p, endPageIndex: p).trim(),
          isNotEmpty,
          reason: 'Page ${p + 1} must not be blank',
        );
      }
      parsedPdf.dispose();

      // 2. EPUB: separate XHTML files per chapter + strict RTL + page-break-before
      final epubBytes = await LayoutExporter.exportEpubBytes(layout: layout);
      final epubZip = ZipDecoder().decodeBytes(epubBytes);
      final chap1 = utf8.decode(
        epubZip.firstWhere((f) => f.name == 'OEBPS/chapter_1.xhtml').content as List<int>,
      );
      final chap2 = utf8.decode(
        epubZip.firstWhere((f) => f.name == 'OEBPS/chapter_2.xhtml').content as List<int>,
      );
      expect(chap1, contains('dir="rtl"'));
      expect(chap1, contains('page-break-before: always'));
      expect(chap1, isNot(contains('---')));
      expect(chap1, contains('همه\u200Cی'));
      expect(chap2, contains('فصل دوم: آغاز راه'));

      // 3. DOCX: <w:br w:type="page"/> + <w:pageBreakBefore/> + <w:bidi/> + <w:jc w:val="both"/> + no --- Page
      final docxBytes = await LayoutExporter.exportDocxBytes(
        layout: layout,
        direction: 'rtl',
      );
      final docxZip = ZipDecoder().decodeBytes(docxBytes);
      final docXml = utf8.decode(
        docxZip.firstWhere((f) => f.name == 'word/document.xml').content as List<int>,
      );
      expect(docXml, isNot(contains('--- Page')));
      expect(docXml, contains('<w:br w:type="page"/>'));
      expect(docXml, contains('<w:pageBreakBefore/>'));
      expect(docXml, contains('<w:bidi/>'));
      expect(docXml, contains('<w:jc w:val="both"/>'));

      // 4. HTML: dir="rtl" + text-align: justify + break-before: page
      final html = LayoutExporter.toHtml(layout);
      expect(html, contains('<html dir="rtl" lang="fa">'));
      expect(html, contains('break-before: page'));
      expect(html, contains('text-align: justify'));
      expect(html, isNot(contains('---')));

      // 5. Markdown & Plain Text
      final md = LayoutExporter.toMarkdown(layout);
      expect(md, contains('## فصل دوم: آغاز راه'));
      expect(md, isNot(contains('---')));
      final txt = LayoutExporter.toPlainText(layout, direction: 'rtl');
      expect(txt, contains('فصل دوم: آغاز راه'));
      expect(txt, isNot(contains('---')));
    });

    test('SubtitleParser cleans dashes, underscores & Persian Ezafe strictly in cue text while keeping timestamps intact', () {
      const srtRaw = '''1
00:00:01,500 --> 00:00:04,200
--- _سلام_ — همه ای ما می‌بینیم.

2
00:00:05,000 --> 00:00:07,500
خط نخست
خط دوم
''';
      final cues = SubtitleParser.parse(srtRaw, ext: 'srt');
      final srtOut = SubtitleParser.formatSrt(cues);
      expect(srtOut, contains('00:00:01,500 --> 00:00:04,200'));
      expect(srtOut, contains('\u200Fسلام'));
      expect(srtOut, contains('همه\u200Cی'));
      expect(srtOut, isNot(contains('---')));
      expect(srtOut, isNot(contains(' _')));
      expect(srtOut, isNot(contains(' — ')));

      final vttOut = SubtitleParser.formatVtt(cues);
      expect(vttOut, startsWith('WEBVTT\n\n'));
      expect(vttOut, contains('00:00:01.500 --> 00:00:04.200'));
      expect(vttOut, isNot(contains('---')));
    });

    test('v2.4.1 strict RTL PDF alignment, mixed Latin isolation, header suppression, and zero blank pages', () async {
      final layout = DocumentLayout(
        defaultDirection: 'rtl',
        title: '',
        author: '',
        pages: [
          PageLayout(
            pageNumber: 1,
            elements: [
              DocumentElement.textBlock(
                text: 'مسیحای آخر',
                label: DocItemLabel.title,
              ),
              DocumentElement.textBlock(
                text: 'Peter Wessel Zapffe (1904-1990)',
                label: DocItemLabel.subtitle,
              ),
              DocumentElement.textBlock(
                text: 'جستاری فلسفی درباره معنای هستی انسان و آگاهی',
                label: DocItemLabel.subtitle,
              ),
              DocumentElement.textBlock(
                text: 'I',
                label: DocItemLabel.sectionHeader,
              ),
              DocumentElement.textBlock(
                text: '«آگاهی بار سنگینی است.»',
              ),
              DocumentElement.textBlock(
                text: 'انسان در میان موجودات جهان تنها جانداری است که می‌پرسد.',
              ),
              DocumentElement.textBlock(
                text:
                    'می‌خواهد چهره‌ی درمانده‌ی انسان در رساله‌ی The Last Messiah اثر اندیشمندانه‌ی او بازتاب یابد و کسی در این جهان بی‌کران از پرسش بنیادین حیات نگریزد.',
              ),
              DocumentElement.textBlock(
                text: '۱. نخستین مکانیزم دفاعی در برابر آگاهی، انزواست.',
                label: DocItemLabel.listItem,
              ),
              DocumentElement.textBlock(
                text: 'Peter Wessel Zapffe',
              ),
              DocumentElement.textBlock(
                text: 'فصل دوم: سازوکارهای رهایی',
                label: DocItemLabel.sectionHeader,
              ),
              DocumentElement.textBlock(
                text: 'در پایان فصل دوم، انسان با چهره‌ی آرام می‌اندیشد.',
              ),
            ],
          ),
        ],
      );

      final pdfBytes = await LayoutExporter.exportPdfBytes(
        layout: layout,
        direction: 'rtl',
      );
      final parsedPdf = PdfDocument(inputBytes: pdfBytes);
      expect(parsedPdf.pages.count, greaterThanOrEqualTo(2));

      final extractor = PdfTextExtractor(parsedPdf);
      final allText = extractor.extractText();
      final normalizedAllText = allText.replaceAll(RegExp(r'\s+'), ' ');
      expect(normalizedAllText, isNot(contains('ترجمه کتاب')));
      expect(normalizedAllText, contains('The Last Messiah'));
      expect(normalizedAllText, contains('Peter Wessel Zapffe'));

      bool passedChapterOneHeading = false;
      for (int p = 0; p < parsedPdf.pages.count; p++) {
        final pageText = extractor.extractText(startPageIndex: p, endPageIndex: p).trim();
        expect(pageText, isNotEmpty, reason: 'Page ${p + 1} must not be blank');

        final rawLines = extractor.extractTextLines(startPageIndex: p, endPageIndex: p);
        final rows = <List<TextLine>>[];
        for (final tl in rawLines) {
          if (tl.text.trim().isEmpty || tl.bounds.top > 545.0) continue;
          final existing = rows.cast<List<TextLine>?>().firstWhere(
            (r) => (r!.first.bounds.top - tl.bounds.top).abs() <= 6.0,
            orElse: () => null,
          );
          if (existing != null) {
            existing.add(tl);
          } else {
            rows.add([tl]);
          }
        }
        rows.sort((a, b) => a.first.bounds.top.compareTo(b.first.bounds.top));
        expect(rows, isNotEmpty);

        // Identify dropped chapter-opening heading row on interior pages (23% drop => top >= 115pt)
        final bool isDroppedChapterOpening =
            p > 0 && rows.first.first.bounds.top >= 115.0;

        for (int ri = 0; ri < rows.length; ri++) {
          final row = rows[ri];
          final minLeft = row
              .map((e) => math.min(e.bounds.left, e.bounds.right))
              .reduce((a, b) => a < b ? a : b);
          final maxRight = row
              .map((e) => math.max(e.bounds.left, e.bounds.right))
              .reduce((a, b) => a > b ? a : b);
          final joined = row.map((e) => e.text).join(' ').trim();

          final bool isCenteredFrontMatterOrHeading =
              (p == 0 && !passedChapterOneHeading) ||
              (isDroppedChapterOpening && ri == 0);
          if (p == 0 && joined == 'I') {
            passedChapterOneHeading = true;
          }

          if (isCenteredFrontMatterOrHeading) {
            final midX = (minLeft + maxRight) / 2.0;
            expect(
              midX,
              inInclusiveRange(145.0, 275.0),
              reason: 'Centered row #$ri "$joined" on page ${p + 1} shifted off-center (midX=$midX)',
            );
          } else {
            expect(
              maxRight,
              greaterThanOrEqualTo(335.0),
              reason: 'RTL body row #$ri "$joined" on page ${p + 1} drifted left (left=$minLeft, right=$maxRight)',
            );
          }
        }
      }
      expect(passedChapterOneHeading, isTrue);
      parsedPdf.dispose();
    });

    test('v2.4.2 eliminates raw [[FOOTNOTE]] leaks across all formats and preserves Persian heading glyphs in Vazirmatn-Bold', () async {
      // Verify static Vazirmatn-Bold TTF has zero missing glyphs and clean zero-width sanitization
      final boldBytes = (await rootBundle.load('assets/fonts/Vazirmatn-Bold.ttf'))
          .buffer
          .asUint8List();
      final sanitizedBold = LayoutExporter.sanitizeTtfZeroWidthGlyphs(boldBytes);
      expect(sanitizedBold.length, greaterThan(50000));
      expect(
        LayoutExporter.sanitizePdfHeadingText('مِیزْبانانِ شـید'),
        'میزبانان شید',
      );

      final layout = DocumentLayout(
        defaultDirection: 'rtl',
        title: 'باد در میان نی‌زارها',
        author: 'ویلیام باتلر ییتس',
        pages: [
          PageLayout(
            pageNumber: 1,
            elements: [
              DocumentElement.textBlock(
                text: 'حق نشر محفوظ است [[FOOTNOTE: copyright]]',
                label: DocItemLabel.subtitle,
              ),
              DocumentElement.textBlock(
                text: 'مِیزْبانانِ شـید',
                label: DocItemLabel.sectionHeader,
              ),
              DocumentElement.textBlock(
                text:
                    'میزبانان شید [[FOOTNOTE: The Sidhe — ارواح اساطیری ایرلند]] بر فراز تپه‌ها می‌تازند و صدای آواهای کهن به گوش می‌رسد. [FOOTNOTE: ۲ - نام یکی از قصیده‌های نخستین مجموعه.]',
              ),
              DocumentElement.textBlock(
                text: 'عاشق برای از دست دادن عشق سوگوار می‌کند',
                label: DocItemLabel.sectionHeader,
              ),
              DocumentElement.textBlock(
                text: 'در اندوه دوری، دل بی‌قرار می‌ماند.',
              ),
              DocumentElement.textBlock(
                text: 'آواهای جاودان',
                label: DocItemLabel.sectionHeader,
              ),
              DocumentElement.textBlock(
                text: 'آوای جاودان در شب طنین می‌اندازد.',
              ),
            ],
          ),
        ],
      );

      // 1. PDF check: no raw FOOTNOTE strings, inline superscripts & bottom notes rendered,
      // and Vazirmatn-Bold embeds isolated ن (U+FEE5) & ی (U+FBFC) without dropping letters.
      final pdfBytes = await LayoutExporter.exportPdfBytes(
        layout: layout,
        direction: 'rtl',
      );
      final parsedPdf = PdfDocument(inputBytes: pdfBytes);
      final extractor = PdfTextExtractor(parsedPdf);
      final extractedAll = extractor.extractText();
      expect(extractedAll.toUpperCase(), isNot(contains('FOOTNOTE')));
      expect(extractedAll, isNot(contains('[[')));
      expect(extractedAll, isNot(contains(']]')));
      expect(extractedAll, contains('¹'));
      expect(extractedAll, contains('²'));
      expect(extractedAll, contains('³'));
      expect(
        extractedAll.replaceAll('،', '').replaceAll(RegExp(r'\s+'), ' '),
        contains('The Sidhe'),
      );
      // Verify 'آواهای' was NOT falsely split by ZWNJ into 'آواه‌اﯼ'
      expect(extractedAll, isNot(contains('\uFEE9\u200C\uFE8D')));
      expect(extractedAll, isNot(contains('\u0647\u200C\u0627')));
      expect(extractedAll, contains('\uFEEB\uFE8E'));
      // Verify Page 1 has isolated ن (U+FEE5 in میزبانان) & chapter 2 keeps isolated ی (U+FBFC in برای) + ن (U+FEE5 in دادن)
      final p0Text = extractor.extractText(startPageIndex: 0, endPageIndex: 0);
      expect(p0Text, contains('\uFEE5')); // isolated ن in میزبانان (must NEVER become میزبانا)
      final p1Text = extractor.extractText(startPageIndex: 1, endPageIndex: 1);
      expect(p1Text, contains('\uFBFC')); // isolated ی in برای (must NEVER become برا)
      expect(p1Text, contains('\uFEE5')); // isolated ن in دادن (must NEVER become داد)
      parsedPdf.dispose();

      // 2. Non-PDF exports (EPUB, DOCX, HTML, MD, TXT) must never leak raw [[FOOTNOTE / ]]
      final epubBytes = await LayoutExporter.exportEpubBytes(layout: layout);
      final epubZip = ZipDecoder().decodeBytes(epubBytes);
      for (final f in epubZip) {
        if (f.name.endsWith('.xhtml')) {
          final xhtml = utf8.decode(f.content as List<int>);
          expect(xhtml.toUpperCase(), isNot(contains('[FOOTNOTE')));
          expect(xhtml.toUpperCase(), isNot(contains('FOOTNOTE:')));
          expect(xhtml, isNot(contains('[[')));
          expect(xhtml, isNot(contains(']]')));
        }
      }
      final epubChap1 = utf8.decode(
        epubZip.firstWhere((f) => f.name == 'OEBPS/chapter_1.xhtml').content as List<int>,
      );
      expect(epubChap1, contains('<sup><a id="fnref-1" href="#fn-1">'));

      final docxBytes = await LayoutExporter.exportDocxBytes(layout: layout, direction: 'rtl');
      final docxZip = ZipDecoder().decodeBytes(docxBytes);
      final docXml = utf8.decode(
        docxZip.firstWhere((f) => f.name == 'word/document.xml').content as List<int>,
      );
      expect(docXml.toUpperCase(), isNot(contains('FOOTNOTE')));
      expect(docXml, isNot(contains('[[')));
      expect(docXml, contains('<w:vertAlign w:val="superscript"/>'));

      final html = LayoutExporter.toHtml(layout);
      expect(html.toUpperCase(), isNot(contains('[FOOTNOTE')));
      expect(html.toUpperCase(), isNot(contains('FOOTNOTE:')));
      expect(html, isNot(contains('[[')));
      expect(html, isNot(contains(']]')));
      expect(html, contains('<sup><a id="fnref-1" href="#fn-1">'));
      expect(html, contains('The Sidhe'));

      final md = LayoutExporter.toMarkdown(layout);
      expect(md.toUpperCase(), isNot(contains('FOOTNOTE')));
      expect(md, contains('[۲]'));

      final txt = LayoutExporter.toPlainText(layout, direction: 'rtl');
      expect(txt.toUpperCase(), isNot(contains('FOOTNOTE')));
      expect(txt, contains('The Sidhe'));
    });

    test('v2.4.3 preserves آنگوس (ن/گ) glyphs in 8pt footnotes and suppresses raw English running headers', () async {
      final layout = DocumentLayout(
        defaultDirection: 'rtl',
        title: 'The Wind Among The Reeds',
        author: '',
        pages: [
          PageLayout(
            pageNumber: 1,
            elements: [
              DocumentElement.textBlock(
                text: 'I',
                label: DocItemLabel.sectionHeader,
              ),
              DocumentElement.textBlock(
                text:
                    'آنگوس [[FOOTNOTE: آنگوس — خدای جوانی در کنار The Sidhe]] سرود تازه‌ای خواند و بندهای بلند زیر را پدید آورد.',
              ),
              for (int k = 0; k < 18; k++)
                DocumentElement.textBlock(
                  text:
                      'در بند شماره‌ی ${k + 1}، باد در میان نی‌ها می‌وزد و یادآور نغمه‌های کهن و پرشکوه شاعر در سرزمین مه و باران است.',
                ),
            ],
          ),
        ],
      );

      final pdfBytes = await LayoutExporter.exportPdfBytes(
        layout: layout,
        direction: 'rtl',
      );
      final parsedPdf = PdfDocument(inputBytes: pdfBytes);
      expect(parsedPdf.pages.count, greaterThanOrEqualTo(2));

      final extractor = PdfTextExtractor(parsedPdf);
      // Untranslated English book title must never stamp onto running headers of pages 2+
      final page2Text = extractor.extractText(startPageIndex: 1, endPageIndex: 1);
      expect(page2Text, isNot(contains('The Wind Among The Reeds')));

      // Page 1 8pt footnote must keep BOTH ن (U+FEE7) and گ (U+FB95) in آنگوس intact
      final page1Text = extractor.extractText(startPageIndex: 0, endPageIndex: 0);
      expect(page1Text, contains('\uFEE7')); // initial ن in آنگوس
      expect(page1Text, contains('\uFB95')); // medial گ in آنگوس
      expect(page1Text, contains('The Sidhe'));
      parsedPdf.dispose();

      // Verify translated Persian title renders cleanly in multi-page running header
      final translatedTitleLayout = DocumentLayout(
        defaultDirection: 'rtl',
        title: 'باد در میان نی‌ها',
        pages: layout.pages,
      );
      final translatedPdfBytes = await LayoutExporter.exportPdfBytes(
        layout: translatedTitleLayout,
        direction: 'rtl',
      );
      final parsedTranslated = PdfDocument(inputBytes: translatedPdfBytes);
      expect(parsedTranslated.pages.count, greaterThanOrEqualTo(2));
      final p2Translated =
          PdfTextExtractor(parsedTranslated).extractText(startPageIndex: 1, endPageIndex: 1);
      expect(p2Translated, isNot(contains('The Wind Among The Reeds')));
      expect(p2Translated, isNotEmpty);
      parsedTranslated.dispose();
    });
  });
}
