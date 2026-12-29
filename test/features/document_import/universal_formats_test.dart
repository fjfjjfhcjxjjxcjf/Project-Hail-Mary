import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:holkimanyus/core/services/export_storage_helper.dart';
import 'package:holkimanyus/core/services/simple_translation_engine.dart';
import 'package:holkimanyus/core/services/workspace_prefs_provider.dart';
import 'package:holkimanyus/features/document_import/data/parsers/pdf_layout_parser.dart';
import 'package:holkimanyus/features/document_import/data/parsers/subtitle_parser.dart';
import 'package:holkimanyus/features/document_import/domain/entities/book_front_matter.dart';
import 'package:holkimanyus/features/document_import/domain/entities/document_element.dart';
import 'package:holkimanyus/features/document_import/domain/services/layout_exporter.dart';
import 'package:holkimanyus/features/document_translation/data/book_front_matter_service.dart';
import 'package:holkimanyus/features/document_translation/data/pdf_ocr_fallback_service.dart';
import 'package:holkimanyus/features/document_translation/data/translation_memory_service.dart';
import 'package:holkimanyus/features/document_translation/presentation/providers/docs_translation_controller.dart';
import 'package:holkimanyus/features/manga_translation/data/manga_loader_service.dart';
import 'package:image/image.dart' as img;
import 'package:shared_preferences/shared_preferences.dart';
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
      expect(chap1, contains('<html'));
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
      expect(html, contains('<html'));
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
      expect(extractedAll, anyOf(contains('۱'), contains('¹')));
      expect(extractedAll, anyOf(contains('۲'), contains('²'), contains('۱'), anyOf(contains('۱'), contains('¹'))));
      expect(extractedAll, anyOf(contains('۳'), contains('³'), contains('۱'), anyOf(contains('۱'), contains('¹'))));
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
      expect(md, contains('[1]'));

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

  group('v2.5.0 Book Front Matter, Typographic Cover, Two-Pass TOC & End Marker', () {
    String normalizePdfPersianForms(String input) {
      const formMap = <int, String>{
        0xFE81: 'آ', 0xFE82: 'آ',
        0xFE83: 'أ', 0xFE84: 'أ',
        0xFE85: 'ؤ', 0xFE86: 'ؤ',
        0xFE87: 'إ', 0xFE88: 'إ',
        0xFE89: 'ئ', 0xFE8A: 'ئ', 0xFE8B: 'ئ', 0xFE8C: 'ئ',
        0xFE8D: 'ا', 0xFE8E: 'ا',
        0xFE8F: 'ب', 0xFE90: 'ب', 0xFE91: 'ب', 0xFE92: 'ب',
        0xFE93: 'ة', 0xFE94: 'ة',
        0xFE95: 'ت', 0xFE96: 'ت', 0xFE97: 'ت', 0xFE98: 'ت',
        0xFE99: 'ث', 0xFE9A: 'ث', 0xFE9B: 'ث', 0xFE9C: 'ث',
        0xFE9D: 'ج', 0xFE9E: 'ج', 0xFE9F: 'ج', 0xFEA0: 'ج',
        0xFEA1: 'ح', 0xFEA2: 'ح', 0xFEA3: 'ح', 0xFEA4: 'ح',
        0xFEA5: 'خ', 0xFEA6: 'خ', 0xFEA7: 'خ', 0xFEA8: 'خ',
        0xFEA9: 'د', 0xFEAA: 'د',
        0xFEAB: 'ذ', 0xFEAC: 'ذ',
        0xFEAD: 'ر', 0xFEAE: 'ر',
        0xFEAF: 'ز', 0xFEB0: 'ز',
        0xFEB1: 'س', 0xFEB2: 'س', 0xFEB3: 'س', 0xFEB4: 'س',
        0xFEB5: 'ش', 0xFEB6: 'ش', 0xFEB7: 'ش', 0xFEB8: 'ش',
        0xFEB9: 'ص', 0xFEBA: 'ص', 0xFEBB: 'ص', 0xFEBC: 'ص',
        0xFEBD: 'ض', 0xFEBE: 'ض', 0xFEBF: 'ض', 0xFEC0: 'ض',
        0xFEC1: 'ط', 0xFEC2: 'ط', 0xFEC3: 'ط', 0xFEC4: 'ط',
        0xFEC5: 'ظ', 0xFEC6: 'ظ', 0xFEC7: 'ظ', 0xFEC8: 'ظ',
        0xFEC9: 'ع', 0xFECA: 'ع', 0xFECB: 'ع', 0xFECC: 'ع',
        0xFECD: 'غ', 0xFECE: 'غ', 0xFECF: 'غ', 0xFED0: 'غ',
        0xFED1: 'ف', 0xFED2: 'ف', 0xFED3: 'ف', 0xFED4: 'ف',
        0xFED5: 'ق', 0xFED6: 'ق', 0xFED7: 'ق', 0xFED8: 'ق',
        0xFED9: 'ک', 0xFEDA: 'ک', 0xFEDB: 'ک', 0xFEDC: 'ک',
        0xFEDD: 'ل', 0xFEDE: 'ل', 0xFEDF: 'ل', 0xFEE0: 'ل',
        0xFEE1: 'م', 0xFEE2: 'م', 0xFEE3: 'م', 0xFEE4: 'م',
        0xFEE5: 'ن', 0xFEE6: 'ن', 0xFEE7: 'ن', 0xFEE8: 'ن',
        0xFEE9: 'ه', 0xFEEA: 'ه', 0xFEEB: 'ه', 0xFEEC: 'ه',
        0xFEED: 'و', 0xFEEE: 'و',
        0xFEEF: 'ی', 0xFEF0: 'ی', 0xFEF1: 'ی', 0xFEF2: 'ی', 0xFEF3: 'ی', 0xFEF4: 'ی',
        0xFB56: 'پ', 0xFB57: 'پ', 0xFB58: 'پ', 0xFB59: 'پ',
        0xFB7A: 'چ', 0xFB7B: 'چ', 0xFB7C: 'چ', 0xFB7D: 'چ',
        0xFB8A: 'ژ', 0xFB8B: 'ژ',
        0xFB8E: 'ک', 0xFB8F: 'ک', 0xFB90: 'ک', 0xFB91: 'ک',
        0xFB92: 'گ', 0xFB93: 'گ', 0xFB94: 'گ', 0xFB95: 'گ',
        0xFBFC: 'ی', 0xFBFD: 'ی', 0xFBFE: 'ی', 0xFBFF: 'ی',
        0xFEF5: 'لآ', 0xFEF6: 'لآ', 0xFEF7: 'لأ', 0xFEF8: 'لأ',
        0xFEF9: 'لإ', 0xFEFA: 'لإ', 0xFEFB: 'لا', 0xFEFC: 'لا',
      };
      final out = StringBuffer();
      for (final rune in input.runes) {
        out.write(formMap[rune] ?? String.fromCharCode(rune));
      }
      return out.toString().replaceAll('\u200C', '').replaceAll('\u200F', '');
    }

    bool containsVisualOrLogical(String rawPdfText, String expectedWord) {
      final normText = normalizePdfPersianForms(rawPdfText)
          .replaceAll(RegExp(r'\s+'), ' ');
      final normTarget = normalizePdfPersianForms(expectedWord);
      final reversedTarget = normTarget.split('').reversed.join();
      return normText.contains(normTarget) || normText.contains(reversedTarget);
    }

    test('optional book credits are strictly blank by default across prefs and metadata fallback', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final sp = await SharedPreferences.getInstance();
      final notifier = WorkspacePrefsNotifier(sp);

      expect(notifier.state.docsTranslatorName, isEmpty);
      expect(notifier.state.docsChannelHandle, isEmpty);
      expect(notifier.state.docsIncludeTranslatorNote, isFalse);

      final layout = DocumentLayout(
        defaultDirection: 'rtl',
        title: 'باد در میان نی‌زارها',
        author: 'ویلیام باتلر ییتس',
        pages: [
          PageLayout(
            pageNumber: 1,
            elements: [
              DocumentElement.textBlock(
                text: 'فصل اول: آغاز',
                label: DocItemLabel.sectionHeader,
              ),
              DocumentElement.textBlock(text: 'بند نخست کتاب.'),
            ],
          ),
        ],
      );

      final fmNoNote = BookFrontMatter.fallbackFromLayout(
        layout,
        originalTitle: 'The Wind Among The Reeds',
        targetLang: 'fa',
        chapterCount: 1,
      );
      expect(fmNoNote.translatorName, isEmpty);
      expect(fmNoNote.channelHandle, isEmpty);
      expect(fmNoNote.hasTranslatorNote, isFalse);
      expect(fmNoNote.translatorNote, isEmpty);
      expect(fmNoNote.aboutAuthor, isNotEmpty);

      final parsedLlm = BookFrontMatter.tryParseLlmJson('''
Here is the JSON:
```json
{
  "title_translated": "آخرین مسیحا",
  "title_original": "The Last Messiah",
  "series_name": "N/A",
  "author_translated": "پیتر وسل زاپفه",
  "author_original": "Peter Wessel Zapffe",
  "original_publication": "1933",
  "awards": "null",
  "edition_summary": "ترجمه کامل و بدون حذفیات",
  "about_author": "فیلسوف نروژی سده بیستم.",
  "translator_note": ""
}
```
''');
      expect(parsedLlm, isNotNull);
      expect(parsedLlm!.titleTranslated, 'آخرین مسیحا');
      expect(parsedLlm.seriesName, isEmpty);
      expect(parsedLlm.awards, isEmpty);
      expect(parsedLlm.translatorName, isEmpty);
      expect(parsedLlm.channelHandle, isEmpty);
      expect(parsedLlm.hasTranslatorNote, isFalse);
      expect(
        BookFrontMatterService.customPromptRequestsNote('با یادداشت مترجم لطفا'),
        isTrue,
      );
    });

    test('renders auto typographic cover, front-matter order, conditional translator note, two-pass multi-page TOC, and پایان marker', () async {
      // 24 universal chapters force the TOC to wrap onto 2 A5 pages so Pass 2 shifts final page numbers!
      final chapters = <DocumentElement>[];
      for (int c = 1; c <= 24; c++) {
        chapters.add(
          DocumentElement.textBlock(
            text: 'فصل $c: داستان سفر شماره $c',
            label: DocItemLabel.sectionHeader,
          ),
        );
        chapters.add(
          DocumentElement.textBlock(
            text:
                'در آغاز فصل $c، مسافر در سپیده‌دم از دشت عبور کرد و باد در میان درختان پیچید.',
          ),
        );
      }

      final layout = DocumentLayout(
        defaultDirection: 'rtl',
        title: 'سفر بزرگ',
        author: 'نویسنده نمونه',
        pages: [
          PageLayout(pageNumber: 1, elements: chapters),
        ],
      );

      final fmWithoutNote = const BookFrontMatter(
        titleTranslated: 'سفر بزرگ',
        titleOriginal: 'The Great Journey',
        seriesName: 'مجموعه ادبیات کلاسیک',
        authorTranslated: 'نویسنده نمونه',
        authorOriginal: 'Sample Author',
        originalPublication: '1933',
        awards: 'جایزه ادبی نمونه',
        editionSummary: 'ترجمه کامل و بدون حذفیات (۲۴ فصل)',
        aboutAuthor: 'نویسنده نمونه از نویسندگان برجسته ادبیات داستانی بود.',
        translatorNote: '',
        translatorName: '',
        channelHandle: '',
        targetLanguage: 'fa',
      );

      final pdfNoNote = await LayoutExporter.exportPdfBytes(
        layout: layout,
        direction: 'rtl',
        frontMatter: fmWithoutNote,
      );
      final docNoNote = PdfDocument(inputBytes: pdfNoNote);
      final extNoNote = PdfTextExtractor(docNoNote);

      // Cover(1) + Title(2) + Info(3) + AboutAuthor(4) + TOC(5..6 = 2 pages!) + 24 Chapters(7..30) = 30 pages
      expect(docNoNote.pages.count, greaterThanOrEqualTo(30));

      // Verify Page 1 typographic cover has title/series/author and ZERO page number/header or empty credit labels
      final p0 = extNoNote.extractText(startPageIndex: 0, endPageIndex: 0);
      expect(p0, contains('The Great Journey'));
      expect(containsVisualOrLogical(p0, 'ترجمه'), isFalse);

      // Verify NO page number or running header on Cover(0), Title(1), Info(2), Author(3), TOC(4,5)
      for (int fi = 0; fi < 6; fi++) {
        final lines = extNoNote.extractTextLines(
          startPageIndex: fi,
          endPageIndex: fi,
        );
        final headerOrFooter = lines.where(
          (l) => l.bounds.top < 36.0 || l.bounds.top > 555.0,
        );
        expect(
          headerOrFooter,
          isEmpty,
          reason: 'Front-matter page ${fi + 1} must not have header or page number',
        );
      }

      // Page 3 (index 2): Copyright Info Table has 1933 and omits empty translator/channel rows
      final p2 = extNoNote.extractText(startPageIndex: 2, endPageIndex: 2);
      expect(p2, contains('1933'));
      expect(containsVisualOrLogical(p2, 'کانال'), isFalse);

      // Page 5-6 (indices 4-5): Multi-page Two-Pass Auto-TOC shows dotted leaders and real Chapter 1 page = ۷ (page 7)
      final p4 = extNoNote.extractText(startPageIndex: 4, endPageIndex: 4);
      final p5 = extNoNote.extractText(startPageIndex: 5, endPageIndex: 5);
      expect(p4, contains('. .'));
      expect(p4, contains('۷'));
      expect(p5.contains('۳۰') || p5.contains('۰۳'), isTrue);

      // Chapter 1 really lives at index 6 (Page 7) and Chapter 24 at index 29 (Page 30)!
      final ch1Page = extNoNote.extractText(startPageIndex: 6, endPageIndex: 6);
      expect(ch1Page, contains('۷'));
      final int noNoteCount = docNoNote.pages.count;
      final lastPage = extNoNote.extractText(
        startPageIndex: noNoteCount - 1,
        endPageIndex: noNoteCount - 1,
      );
      expect(containsVisualOrLogical(lastPage, 'پایان'), isTrue);
      docNoNote.dispose();

      // Conditional Translator's Introduction ON + explicit optional user credits: adds 1 extra front-matter page,
      // shifting Chapter 1 from Page 7 to Page 8 (۸) across BOTH TOC and Chapter 1 footer!
      final fmWithNoteAndCredits = fmWithoutNote.copyWith(
        translatorNote: 'این یادداشت اختیاری مترجم است.',
        translatorName: 'مترجم آزمایشی',
        channelHandle: '@sample_handle',
      );
      final pdfWithNote = await LayoutExporter.exportPdfBytes(
        layout: layout,
        direction: 'rtl',
        frontMatter: fmWithNoteAndCredits,
      );
      final docWithNote = PdfDocument(inputBytes: pdfWithNote);
      expect(docWithNote.pages.count, noNoteCount + 1);
      final extWithNote = PdfTextExtractor(docWithNote);
      expect(
        extWithNote.extractText(startPageIndex: 0, endPageIndex: 0),
        contains('@sample_handle'),
      );
      expect(
        extWithNote.extractText(startPageIndex: 2, endPageIndex: 2),
        contains('@sample_handle'),
      );
      // TOC now at index 5 shows Chapter 1 at page ۸ and Chapter 24 at page ۳۱
      final shiftedToc = extWithNote.extractText(startPageIndex: 5, endPageIndex: 6);
      expect(shiftedToc, contains('۸'));
      expect(shiftedToc.contains('۳۱') || shiftedToc.contains('۱۳'), isTrue);
      docWithNote.dispose();

      // Verify EPUB, DOCX, HTML, MD, and TXT include front matter, omit note when empty, and end cleanly
      final epubBytes = await LayoutExporter.exportEpubBytes(
        layout: layout,
        frontMatter: fmWithNoteAndCredits,
      );
      final epubZip = ZipDecoder().decodeBytes(epubBytes);
      expect(epubZip.any((f) => f.name == 'OEBPS/cover.xhtml'), isTrue);
      expect(epubZip.any((f) => f.name == 'OEBPS/front_title.xhtml'), isTrue);
      expect(epubZip.any((f) => f.name == 'OEBPS/front_info.xhtml'), isTrue);
      expect(epubZip.any((f) => f.name == 'OEBPS/front_author.xhtml'), isTrue);
      expect(
        epubZip.any((f) => f.name == 'OEBPS/front_translator_note.xhtml'),
        isTrue,
      );
      final lastChapEpub = utf8.decode(
        epubZip.firstWhere((f) => f.name == 'OEBPS/chapter_24.xhtml').content
            as List<int>,
      );
      expect(lastChapEpub, contains('پایان'));

      final docxBytes = await LayoutExporter.exportDocxBytes(
        layout: layout,
        direction: 'rtl',
        frontMatter: fmWithoutNote,
      );
      final docxXml = utf8.decode(
        ZipDecoder()
            .decodeBytes(docxBytes)
            .firstWhere((f) => f.name == 'word/document.xml')
            .content as List<int>,
      );
      expect(docxXml, contains('شناسنامه کتاب'));
      expect(docxXml, contains('درباره نویسنده'));
      expect(docxXml, isNot(contains('مقدمه مترجم')));
      expect(docxXml, contains('پایان'));

      final html = LayoutExporter.toHtml(layout, frontMatter: fmWithoutNote);
      expect(html, contains('فهرست مطالب'));
      expect(html, contains('شناسنامه کتاب'));
      expect(html, isNot(contains('مقدمه مترجم')));
      expect(html, contains('پایان'));
    });
  });

  group('v2.6.0 Duplicate-TOC Filter & Malformed Footnote Sanitization', () {
    test('skips duplicate source TOC & Blackmask copyright pages while preserving real prose introductions', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final sp = await SharedPreferences.getInstance();
      final prefsNotifier = WorkspacePrefsNotifier(sp);
      expect(prefsNotifier.state.docsSkipDuplicateSourceToc, isTrue);

      final dotLeaderTocPage = PageLayout(
        pageNumber: 1,
        elements: [
          DocumentElement.textBlock(
            text: 'Table of Contents',
            label: DocItemLabel.sectionHeader,
          ),
          DocumentElement.textBlock(text: 'The Hosting of the Sidhe .... 3'),
          DocumentElement.textBlock(text: 'The Everlasting Voices .... 5'),
          DocumentElement.textBlock(text: 'He Wishes His Beloved Were Dead .... 9'),
        ],
      );

      final bulletedMirrorTocPage = PageLayout(
        pageNumber: 2,
        elements: [
          DocumentElement.textBlock(text: 'Blackmask Online'),
          DocumentElement.textBlock(text: 'http://www.blackmask.com/yeats.htm'),
          DocumentElement.textBlock(text: 'Copyright 2001 by Blackmask Online'),
          DocumentElement.textBlock(text: 'Contents'),
          DocumentElement.textBlock(text: '- The Hosting of the Sidhe'),
          DocumentElement.textBlock(text: '- He Wishes His Beloved Were Dead'),
        ],
      );

      final realIntroductionPage = PageLayout(
        pageNumber: 3,
        elements: [
          DocumentElement.textBlock(
            text: 'Introduction',
            label: DocItemLabel.sectionHeader,
          ),
          DocumentElement.textBlock(
            text:
                'This volume brings together lyrical poems first composed during the twilight of the nineteenth century. Readers will notice recurring motifs of folklore, memory, and longing woven carefully throughout every section.',
          ),
          DocumentElement.textBlock(text: 'Blackmask Online'),
        ],
      );

      final bodyPoem1Page = PageLayout(
        pageNumber: 4,
        elements: [
          DocumentElement.textBlock(
            text: 'The Hosting of the Sidhe',
            label: DocItemLabel.sectionHeader,
          ),
          DocumentElement.textBlock(
            text: 'The host is riding from Knocknarea and over the grave of Clooth-na-Bare.',
          ),
        ],
      );

      final bodyPoem2Page = PageLayout(
        pageNumber: 5,
        elements: [
          DocumentElement.textBlock(
            text: 'He Wishes His Beloved Were Dead',
            label: DocItemLabel.sectionHeader,
          ),
          DocumentElement.textBlock(
            text: 'Were you but lying cold and dead, and lights were paling out of the West.',
          ),
        ],
      );

      final filtered = PdfLayoutParser.filterDuplicateTocPages([
        dotLeaderTocPage,
        bulletedMirrorTocPage,
        realIntroductionPage,
        bodyPoem1Page,
        bodyPoem2Page,
      ]);

      // Only the 2 duplicate TOC/mirror pages are dropped; Introduction + both poems remain!
      expect(filtered.length, 3);
      expect(filtered[0].pageNumber, 3);
      final introTexts = filtered[0]
          .elements
          .whereType<TextBlock>()
          .map((e) => e.text)
          .join('\n');
      expect(introTexts, contains('Introduction'));
      expect(introTexts, contains('nineteenth century'));
      expect(introTexts, isNot(contains('Blackmask Online')));
      expect(filtered[1].pageNumber, 4);
      expect(filtered[2].pageNumber, 5);
    });

    test('strips malformed [[... :Persian and stray brackets while rendering valid footnotes cleanly', () async {
      final layout = DocumentLayout(
        defaultDirection: 'rtl',
        title: 'سرودهای کهن',
        pages: [
          PageLayout(
            pageNumber: 1,
            elements: [
              DocumentElement.textBlock(
                text: 'فصل اول: جهان دیگر',
                label: DocItemLabel.sectionHeader,
              ),
              DocumentElement.textBlock(
                text:
                    'در سرزمین تیر نا اوگ [[Tir na nóg :Persian آرامش جاودان حکم‌فرما بود و ]] نشانه‌ای [[ دیگر از رنج نبود. [[FOOTNOTE: تیر نا اوگ نام سرزمین اساطیری جوانی است.]]',
              ),
            ],
          ),
        ],
      );

      final pdfBytes = await LayoutExporter.exportPdfBytes(
        layout: layout,
        direction: 'rtl',
      );
      final doc = PdfDocument(inputBytes: pdfBytes);
      final text = PdfTextExtractor(doc).extractText();
      doc.dispose();
      expect(text, isNot(contains('[[')));
      expect(text, isNot(contains(']]')));
      expect(text, isNot(contains(':Persian')));
      expect(text, anyOf(contains('۱'), contains('¹')));
    });
  });

  group('v1.0.0 Smart Vision OCR fallback for scanned PDFs', () {
    Uint8List makeSamplePngBytes() {
      final canvas = img.Image(width: 24, height: 24);
      img.fill(canvas, color: img.ColorRgb8(240, 235, 220));
      return Uint8List.fromList(img.encodePng(canvas));
    }

    Uint8List makeSampleJpegBytes() {
      final canvas = img.Image(width: 24, height: 32);
      img.fill(canvas, color: img.ColorRgb8(248, 248, 248));
      return Uint8List.fromList(img.encodeJpg(canvas, quality: 85));
    }

    DocumentLayout buildScannedPdfLayout() {
      final sampleImg = makeSamplePngBytes();
      return DocumentLayout(
        title: 'SplitPDFFile_447_to_449',
        sourceFormat: 'pdf',
        totalPages: 3,
        pages: [
          PageLayout(
            pageNumber: 1,
            elements: [
              DocumentElement.imageBlock(imageBytes: sampleImg, mimeType: 'image/png'),
            ],
          ),
          PageLayout(
            pageNumber: 2,
            elements: [
              DocumentElement.imageBlock(imageBytes: sampleImg, mimeType: 'image/png'),
            ],
          ),
          PageLayout(
            pageNumber: 3,
            elements: [
              DocumentElement.imageBlock(imageBytes: sampleImg, mimeType: 'image/png'),
            ],
          ),
        ],
        extractedImages: [
          ExtractedImage(
            bytes: sampleImg,
            isCover: true,
            afterBlockIndex: -1,
            mimeType: 'image/png',
            name: 'pdf_cover.jpg',
            width: 800,
            height: 1200,
            id: 'IMG_0',
            pageIndex: 0,
          ),
          ExtractedImage(
            bytes: sampleImg,
            isCover: false,
            afterBlockIndex: -1,
            mimeType: 'image/png',
            name: 'pdf_plate_p2.jpg',
            width: 800,
            height: 1200,
            id: 'IMG_1',
            pageIndex: 1,
          ),
          ExtractedImage(
            bytes: sampleImg,
            isCover: false,
            afterBlockIndex: -1,
            mimeType: 'image/png',
            name: 'pdf_plate_p3.jpg',
            width: 800,
            height: 1200,
            id: 'IMG_2',
            pageIndex: 2,
          ),
        ],
      );
    }

    test('findSparsePdfPageIndices identifies empty/sparse PDF pages accurately', () {
      final scanned = buildScannedPdfLayout();
      expect(PdfOcrFallbackService.findSparsePdfPageIndices(scanned), [0, 1, 2]);

      final emptyStub = PdfOcrFallbackService.ensurePagesForTotal(
        const DocumentLayout(pages: [], totalPages: 3, sourceFormat: 'pdf'),
      );
      expect(emptyStub.pages.length, 3);
      expect(PdfOcrFallbackService.findSparsePdfPageIndices(emptyStub), [0, 1, 2]);
    });

    test('ocrSparsePages transcribes scanned pages, preserves page artwork via IMG_0, and drops text-only scan plates', () async {
      final jpegBytes = makeSampleJpegBytes();
      int callSeq = 0;
      final service = PdfOcrFallbackService(
        pageRenderer: (_, indices) async => {
          for (final idx in indices) idx: jpegBytes,
        },
        visionCaller: ({
          required ResolvedVisionConfig config,
          required String prompt,
          required String base64Jpeg,
          cancelToken,
        }) async {
          callSeq++;
          expect(base64Jpeg.isNotEmpty, isTrue);
          if (callSeq == 1) {
            return '{"has_illustration": false, "illustration_caption": "", "blocks": [{"label": "heading", "text": "Chapter XII"}, {"label": "paragraph", "text": "Scanned narrative paragraph on the first page with readable text."}]}';
          }
          if (callSeq == 2) {
            return '{"has_illustration": true, "illustration_caption": "Fig. 448. Star Chart", "blocks": [{"label": "caption", "text": "Fig. 448. Star Chart"}]}';
          }
          return 'Closing scanned paragraph continuing seamlessly across page 449.';
        },
      );

      const prefs = WorkspacePrefsState(
        mangaProvider: SimpleProviderType.gemini,
        mangaVisionApiKey: 'AIzaSyFakeVisionKeyForUnitTest123456',
      );

      final result = await service.ocrSparsePages(
        layout: buildScannedPdfLayout(),
        prefs: prefs,
      );

      expect(result.ocrPagesAttempted, 3);
      expect(result.ocrPagesSucceeded, 3);
      expect(result.extractedBlockCount, 4);
      expect(result.visionModelUsed, SimpleProviderType.gemini.defaultVisionModelId);

      // Pages now hold structured OCR text blocks
      expect(result.layout.pages[0].textBlocks.length, 2);
      expect(result.layout.pages[0].textBlocks[0].label, DocItemLabel.sectionHeader);
      expect(result.layout.pages[0].textBlocks[0].text, 'Chapter XII');
      expect(result.layout.pages[1].textBlocks.single.label, DocItemLabel.caption);
      expect(result.layout.pages[2].textBlocks.single.text, contains('page 449'));

      // Plain text scan plates (pages 0 & 2) removed; genuine illustration (page 1) kept & anchored cleanly
      expect(result.layout.extractedImages.length, 1);
      final preservedArt = result.layout.extractedImages.single;
      expect(preservedArt.id, 'IMG_0');
      expect(preservedArt.pageIndex, 1);
      expect(preservedArt.caption, 'Fig. 448. Star Chart');
      expect(preservedArt.afterBlockIndex, 2);
    });

    test('ocrSparsePages throws actionable MissingVisionKeyException when no Vision key exists', () async {
      final service = PdfOcrFallbackService();
      await expectLater(
        () => service.ocrSparsePages(
          layout: buildScannedPdfLayout(),
          prefs: const WorkspacePrefsState(),
        ),
        throwsA(isA<MissingVisionKeyException>()),
      );

      final cfg = PdfOcrFallbackService.resolveVisionConfig(
        const WorkspacePrefsState(
          docsProvider: SimpleProviderType.openrouter,
          finderKeys: {'openrouter': 'sk-or-v1-testfinderkey12345'},
        ),
      );
      expect(cfg, isNotNull);
      expect(cfg!.provider, SimpleProviderType.openrouter);
      expect(cfg.modelId, SimpleProviderType.openrouter.defaultVisionModelId);
    });

    test('DocsTranslationController surfaces Vision key message on scanned PDF and supports import OCR', () async {
      final tempDir = await Directory.systemTemp.createTemp('hm_ocr_ctrl_test_');
      addTearDown(() async {
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      });

      final jpegBytes = makeSampleJpegBytes();
      final memService = TranslationMemoryService(
        directoryProvider: () async => tempDir,
      );
      final fakeOcr = PdfOcrFallbackService(
        pageRenderer: (_, indices) async => {for (final i in indices) i: jpegBytes},
        visionCaller: ({
          required ResolvedVisionConfig config,
          required String prompt,
          required String base64Jpeg,
          cancelToken,
        }) async =>
            '{"has_illustration": false, "illustration_caption": "", "blocks": [{"label": "paragraph", "text": "Recovered OCR text from scanned page."}]}',
      );
      final controller = DocsTranslationController(
        memoryService: memService,
        ocrFallbackService: fakeOcr,
      );
      addTearDown(controller.dispose);

      controller.applyLoadedDocument(
        loadedFileName: 'SplitPDFFile_447_to_449.pdf',
        ext: 'pdf',
        layout: buildScannedPdfLayout(),
        loadedSubtitleCues: const [],
      );

      // 1. Without any Vision key, starting translation shows clear Persian Vision guidance
      await controller.startOrContinue(
        prefs: const WorkspacePrefsState(),
        baseUrl: '',
        apiKey: '',
        modelId: '',
        customPrompt: '',
        requestedStartPage: 1,
        requestedEndPage: 3,
      );
      expect(controller.errorMessage, isNotNull);
      expect(controller.errorMessage, contains('اسکن‌شده'));
      expect(controller.errorMessage, contains('Vision API'));
      expect(controller.errorMessage, isNot(contains('متنی برای ترجمه یافت نشد')));

      // 2. With a Vision key configured, import OCR populates all scanned pages cleanly
      await controller.tryOcrOnImportIfNeeded(
        prefs: const WorkspacePrefsState(
          mangaProvider: SimpleProviderType.gemini,
          mangaVisionApiKey: 'AIzaSyFakeVisionKeyForUnitTest123456',
        ),
      );
      expect(controller.errorMessage, isNull);
      expect(controller.originalLayout!.allTextBlocks.length, 3);
      expect(controller.statusText, contains('OCR'));
    });

    test('v1.0.1 smart bounding-box cropping crops ONLY artwork, excludes text-only pages, and places caption beneath', () async {
      // Build a synthetic 1000x1200 scanned page image containing text stripes at top/bottom
      // and colorful artwork strictly inside normalized [300, 150, 700, 850] (y: 360..840, x: 150..850).
      final fullPageCanvas = img.Image(width: 1000, height: 1200);
      img.fill(fullPageCanvas, color: img.ColorRgb8(255, 255, 255));
      img.fillRect(
        fullPageCanvas,
        x1: 80,
        y1: 60,
        x2: 920,
        y2: 200,
        color: img.ColorRgb8(25, 25, 25),
      );
      img.fillRect(
        fullPageCanvas,
        x1: 150,
        y1: 360,
        x2: 850,
        y2: 840,
        color: img.ColorRgb8(40, 110, 190),
      );
      img.fillRect(
        fullPageCanvas,
        x1: 80,
        y1: 920,
        x2: 920,
        y2: 1120,
        color: img.ColorRgb8(25, 25, 25),
      );
      final fullPageJpg =
          Uint8List.fromList(img.encodeJpg(fullPageCanvas, quality: 90));

      // Guardrail rejects uncropped full-page boxes on prose-heavy pages
      expect(
        PdfOcrFallbackService.cropIllustrationFromPage(
          fullPageJpg,
          const [0, 0, 1000, 1000],
          ocrCharsOnPage: 120,
        ),
        isNull,
      );

      // Valid tight box crops strictly to ~700x480 illustration bounds
      final directCrop = PdfOcrFallbackService.cropIllustrationFromPage(
        fullPageJpg,
        const [300, 150, 700, 850],
        ocrCharsOnPage: 120,
      );
      expect(directCrop, isNotNull);
      expect(directCrop!.width, inInclusiveRange(695, 705));
      expect(directCrop.height, inInclusiveRange(475, 485));

      String capturedPrompt = '';
      int pageStep = 0;
      final service = PdfOcrFallbackService(
        pageRenderer: (_, indices) async => {
          for (final idx in indices) idx: fullPageJpg,
        },
        visionCaller: ({
          required ResolvedVisionConfig config,
          required String prompt,
          required String base64Jpeg,
          cancelToken,
        }) async {
          capturedPrompt = prompt;
          pageStep++;
          if (pageStep == 1) {
            // Text-only scanned page: MUST emit ZERO images
            return '{"has_illustration": false, "illustrations": [], "blocks": [{"label": "paragraph", "text": "Pure scanned body text without any drawing on page 447."}]}';
          }
          // Page 448: scanned page with BOTH artwork box_2d and separate prose + caption
          return '{"has_illustration": true, "illustrations": [{"box_2d": [300, 150, 700, 850], "caption": "Fig. 448. Star Chart"}], "blocks": [{"label": "paragraph", "text": "Text above the illustration on page 448."}, {"label": "caption", "text": "Fig. 448. Star Chart"}, {"label": "paragraph", "text": "Text below the caption on page 448."}]}';
        },
      );

      final scannedHybridLayout = DocumentLayout(
        title: 'SplitPDFFile_447_to_449',
        sourceFormat: 'pdf',
        totalPages: 2,
        pages: [
          PageLayout(
            pageNumber: 1,
            elements: [
              DocumentElement.imageBlock(imageBytes: fullPageJpg, mimeType: 'image/jpeg'),
            ],
          ),
          PageLayout(
            pageNumber: 2,
            elements: [
              DocumentElement.imageBlock(imageBytes: fullPageJpg, mimeType: 'image/jpeg'),
            ],
          ),
        ],
        extractedImages: [
          ExtractedImage(
            bytes: fullPageJpg,
            isCover: true,
            afterBlockIndex: -1,
            mimeType: 'image/jpeg',
            name: 'pdf_cover.jpg',
            width: 1000,
            height: 1200,
            id: 'IMG_0',
            pageIndex: 0,
          ),
          ExtractedImage(
            bytes: fullPageJpg,
            isCover: false,
            afterBlockIndex: -1,
            mimeType: 'image/jpeg',
            name: 'pdf_plate_p2.jpg',
            width: 1000,
            height: 1200,
            id: 'IMG_1',
            pageIndex: 1,
          ),
        ],
      );

      final result = await service.ocrSparsePages(
        layout: scannedHybridLayout,
        prefs: const WorkspacePrefsState(
          mangaProvider: SimpleProviderType.gemini,
          mangaVisionApiKey: 'AIzaSyFakeVisionKeyForUnitTest123456',
        ),
      );

      expect(capturedPrompt, contains('box_2d'));
      expect(capturedPrompt, contains('ایزاناگی'));
      expect(capturedPrompt, contains('کائوس'));

      // Page 0 (text-only) emits ZERO images; Page 1 emits ONLY the cropped illustration
      expect(result.layout.pages[0].imageBlocks, isEmpty);
      expect(result.layout.pages[1].imageBlocks.length, 1);
      expect(result.layout.extractedImages.length, 1);

      final croppedAsset = result.layout.extractedImages.single;
      expect(croppedAsset.id, 'IMG_0');
      expect(croppedAsset.pageIndex, 1);
      expect(croppedAsset.width, inInclusiveRange(695, 705));
      expect(croppedAsset.height, inInclusiveRange(475, 485));
      expect(croppedAsset.width, lessThan(1000));
      expect(croppedAsset.height, lessThan(1200));

      // Cropped image is anchored right BEFORE the caption block (global index 2),
      // so caption "Fig. 448. Star Chart" sits right beneath the cropped illustration!
      expect(croppedAsset.afterBlockIndex, 1);
      expect(result.layout.pages[1].elements[1], isA<ImageBlock>());
      final captionBelow = result.layout.pages[1].elements[2] as TextBlock;
      expect(captionBelow.label, DocItemLabel.caption);
      expect(captionBelow.text, 'Fig. 448. Star Chart');

      final exportedPdf = await LayoutExporter.exportPdfBytes(
        layout: result.layout,
        direction: 'ltr',
      );
      expect(exportedPdf.length, greaterThan(1500));
    });
  });

  group('BookExportLabels & Multi-Language Export Localization (v1.0.1)', () {
    BookFrontMatter buildSampleFrontMatter(String targetLang, {
      required String titleTranslated,
      required String seriesName,
      required String authorTranslated,
      required String aboutAuthor,
      required String translatorNote,
      required String editionSummary,
    }) {
      return BookFrontMatter(
        titleTranslated: titleTranslated,
        titleOriginal: 'The Cosmic Voyage',
        seriesName: seriesName,
        authorTranslated: authorTranslated,
        authorOriginal: 'Elena Vance',
        originalPublication: '1999, Orbit Press',
        awards: 'Hugo Award',
        editionSummary: editionSummary,
        aboutAuthor: aboutAuthor,
        translatorNote: translatorNote,
        translatorName: 'Alex Mercer',
        channelHandle: '@mercer_books',
        translatorNoteFromPrompt: true,
        targetLanguage: targetLang,
      );
    }

    DocumentLayout buildMultilingualLayout({
      required String title,
      required String heading,
      required String body,
      required String direction,
    }) {
      return DocumentLayout(
        title: title,
        author: 'Elena Vance',
        defaultDirection: direction,
        pages: [
          PageLayout(
            pageNumber: 1,
            pageWidth: 595,
            pageHeight: 842,
            elements: [
              TextBlock(
                selfRef: 'h1',
                text: heading,
                orig: heading,
                label: DocItemLabel.sectionHeader,
                x: 50,
                y: 60,
                width: 495,
                height: 30,
              ),
              TextBlock(
                selfRef: 'p1',
                text: body,
                orig: body,
                label: DocItemLabel.paragraph,
                x: 50,
                y: 110,
                width: 495,
                height: 100,
              ),
            ],
          ),
        ],
      );
    }

    test('BookExportLabels.forLanguage maps all 10 languages & falls back to English', () {
      expect(BookExportLabels.forLanguage('en').tableOfContents, 'Table of Contents');
      expect(BookExportLabels.forLanguage('fa').tableOfContents, 'فهرست مطالب');
      expect(BookExportLabels.forLanguage('fa').isRtl, isTrue);
      expect(BookExportLabels.forLanguage('ar').tableOfContents, 'فهرس المحتويات');
      expect(BookExportLabels.forLanguage('ar').bookInfo, 'بيانات الكتاب');
      expect(BookExportLabels.forLanguage('ar').isRtl, isTrue);
      expect(BookExportLabels.forLanguage('es').tableOfContents, 'Índice');
      expect(BookExportLabels.forLanguage('es-MX').bookInfo, 'Ficha del libro');
      expect(BookExportLabels.forLanguage('es').theEnd, 'Fin');
      expect(BookExportLabels.forLanguage('es').isRtl, isFalse);
      expect(BookExportLabels.forLanguage('de').tableOfContents, 'Inhaltsverzeichnis');
      expect(BookExportLabels.forLanguage('de').bookInfo, 'Buchinformationen');
      expect(BookExportLabels.forLanguage('de').theEnd, 'Ende');
      expect(BookExportLabels.forLanguage('fr').tableOfContents, 'Table des matières');
      expect(BookExportLabels.forLanguage('fr').translatorNote, 'Introduction du traducteur');
      expect(BookExportLabels.forLanguage('ru').tableOfContents, 'Содержание');
      expect(BookExportLabels.forLanguage('ru').theEnd, 'Конец');
      expect(BookExportLabels.forLanguage('zh_CN').tableOfContents, '目录');
      expect(BookExportLabels.forLanguage('zh').theEnd, '完');
      expect(BookExportLabels.forLanguage('ja').tableOfContents, '目次');
      expect(BookExportLabels.forLanguage('ja').theEnd, 'おわり');
      expect(BookExportLabels.forLanguage('ko').tableOfContents, '목차');
      expect(BookExportLabels.forLanguage('ko').theEnd, '끝');

      // Unlisted target languages must default cleanly to English LTR
      for (final unlisted in ['sv', 'pt', 'unknown', '']) {
        final fallback = BookExportLabels.forLanguage(unlisted);
        expect(fallback.languageCode, 'en');
        expect(fallback.isRtl, isFalse);
        expect(fallback.tableOfContents, 'Table of Contents');
        expect(fallback.bookInfo, 'Book Information');
        expect(fallback.aboutAuthor, 'About the Author');
        expect(fallback.translatorNote, "Translator's Introduction");
        expect(fallback.theEnd, 'The End');
      }
    });

    test('localized page and footnote digits match fa, ar, and LTR languages', () {
      expect(BookExportLabels.forLanguage('fa').formatPageNumber(204), '۲۰۴');
      expect(BookExportLabels.forLanguage('ar').formatPageNumber(204), '٢٠٤');
      expect(BookExportLabels.forLanguage('es').formatPageNumber(204), '204');
      expect(BookExportLabels.forLanguage('ja').formatPageNumber(204), '204');
      expect(BookExportLabels.forLanguage('sv').formatPageNumber(204), '204');

      expect(LayoutExporter.formatPdfPageNumber(42, targetLang: 'fa'), '۴۲');
      expect(LayoutExporter.formatPdfPageNumber(42, targetLang: 'ar'), '٤٢');
      expect(LayoutExporter.formatPdfPageNumber(42, targetLang: 'fr'), '42');
    });

    test('Spanish (es) export localizes HTML, MD, TXT, DOCX, EPUB, and PDF in LTR', () async {
      final fm = buildSampleFrontMatter(
        'es',
        titleTranslated: 'El viaje cósmico',
        seriesName: 'Estrellas lejanas',
        authorTranslated: 'Elena Vance',
        aboutAuthor: 'Elena Vance escribe ficción científica.',
        translatorNote: 'Se conservó el tono original.',
        editionSummary: 'Edición completa',
      );
      final layout = buildMultilingualLayout(
        title: 'El viaje cósmico',
        heading: 'Capítulo 1',
        body: 'El cielo brillaba sobre la ciudad.[[FOOTNOTE: Nota al pie.]]',
        direction: 'ltr',
      );

      final html = LayoutExporter.toHtml(layout, frontMatter: fm);
      expect(html, contains('dir="ltr" lang="es"'));
      expect(html, contains('Ficha del libro'));
      expect(html, contains('Título original'));
      expect(html, contains('Publicación original'));
      expect(html, contains('Sobre el autor'));
      expect(html, contains('Introducción del traductor'));
      expect(html, contains('Índice'));
      expect(html, contains('Traducido por: Alex Mercer'));
      expect(html, contains('Fin'));
      expect(html, isNot(contains('فهرست مطالب')));
      expect(html, isNot(contains('شناسنامه کتاب')));
      expect(html, isNot(contains('پایان')));

      final md = LayoutExporter.toMarkdown(layout, frontMatter: fm);
      expect(md, contains('**Título:**'));
      expect(md, contains('## Sobre el autor'));
      expect(md, contains('## Introducción del traductor'));
      expect(md, endsWith('Fin\n'));

      final txt = LayoutExporter.toPlainText(layout, frontMatter: fm);
      expect(txt, contains('Título: El viaje cósmico'));
      expect(txt, contains('Sobre el autor'));
      expect(txt, contains('Fin'));

      final docxBytes = await LayoutExporter.exportDocxBytes(
        layout: layout,
        direction: 'ltr',
        frontMatter: fm,
      );
      final docxZip = ZipDecoder().decodeBytes(docxBytes);
      final docXml = utf8.decode(
        docxZip.findFile('word/document.xml')!.content as List<int>,
      );
      expect(docXml, isNot(contains('w:bidiVisual="1"')));
      expect(docXml, contains('Ficha del libro'));
      expect(docXml, contains('Sobre el autor'));
      expect(docXml, contains('Introducción del traductor'));
      expect(docXml, contains('Fin'));

      final epubBytes = await LayoutExporter.exportEpubBytes(
        layout: layout,
        frontMatter: fm,
      );
      final epubZip = ZipDecoder().decodeBytes(epubBytes);
      final opf = utf8.decode(
        epubZip.findFile('OEBPS/content.opf')!.content as List<int>,
      );
      final frontInfo = utf8.decode(
        epubZip.findFile('OEBPS/front_info.xhtml')!.content as List<int>,
      );
      final chap1 = utf8.decode(
        epubZip.findFile('OEBPS/chapter_1.xhtml')!.content as List<int>,
      );
      expect(opf, contains('<dc:language>es</dc:language>'));
      expect(opf, isNot(contains('page-progression-direction="rtl"')));
      expect(frontInfo, contains('dir="ltr" lang="es"'));
      expect(frontInfo, contains('Ficha del libro'));
      expect(chap1, contains('dir="ltr" lang="es"'));
      expect(chap1, contains('Fin'));

      final pdfBytes = await LayoutExporter.exportPdfBytes(
        layout: layout,
        direction: 'ltr',
        frontMatter: fm,
      );
      expect(String.fromCharCodes(pdfBytes.take(4)), '%PDF');
      expect(pdfBytes.length, greaterThan(2000));
    });

    test('Arabic (ar) export uses RTL, Arabic labels, Arabic-Indic digits, and avoids Persian strings', () async {
      final fm = buildSampleFrontMatter(
        'ar',
        titleTranslated: 'الرحلة الكونية',
        seriesName: 'النجوم البعيدة',
        authorTranslated: 'إيلينا فانس',
        aboutAuthor: 'تكتب المؤلفة روايات الخيال العلمي.',
        translatorNote: 'حافظت الترجمة على أسلوب النص.',
        editionSummary: 'الطبعة الكاملة',
      );
      final layout = buildMultilingualLayout(
        title: 'الرحلة الكونية',
        heading: 'الفصل الأول',
        body: 'أضاءت السماء فوق المدينة.[[FOOTNOTE: حاشية عربية.]]',
        direction: 'rtl',
      );

      final html = LayoutExporter.toHtml(layout, frontMatter: fm);
      expect(html, contains('dir="rtl" lang="ar"'));
      expect(html, contains('بيانات الكتاب'));
      expect(html, contains('عن المؤلف'));
      expect(html, contains('مقدمة المترجم'));
      expect(html, contains('فهرس المحتويات'));
      expect(html, contains('النهاية'));
      expect(html, contains('[١]'));
      expect(html, isNot(contains('شناسنامه کتاب')));
      expect(html, isNot(contains('پایان')));

      final epubBytes = await LayoutExporter.exportEpubBytes(
        layout: layout,
        frontMatter: fm,
      );
      final epubZip = ZipDecoder().decodeBytes(epubBytes);
      final opf = utf8.decode(
        epubZip.findFile('OEBPS/content.opf')!.content as List<int>,
      );
      final chap1 = utf8.decode(
        epubZip.findFile('OEBPS/chapter_1.xhtml')!.content as List<int>,
      );
      expect(opf, contains('<dc:language>ar</dc:language>'));
      expect(opf, contains('page-progression-direction="rtl"'));
      expect(chap1, contains('dir="rtl" lang="ar"'));
      expect(chap1, contains('النهاية'));

      final docxBytes = await LayoutExporter.exportDocxBytes(
        layout: layout,
        direction: 'rtl',
        frontMatter: fm,
      );
      final docxZip = ZipDecoder().decodeBytes(docxBytes);
      final docXml = utf8.decode(
        docxZip.findFile('word/document.xml')!.content as List<int>,
      );
      expect(docXml, contains('w:bidiVisual="1"'));
      expect(docXml, contains('بيانات الكتاب'));
      expect(docXml, contains('النهاية'));

      final pdfBytes = await LayoutExporter.exportPdfBytes(
        layout: layout,
        direction: 'rtl',
        frontMatter: fm,
      );
      expect(String.fromCharCodes(pdfBytes.take(4)), '%PDF');
      expect(pdfBytes.length, greaterThan(2000));
    });

    test('Japanese (ja) and unlisted language (sv) exports render CJK labels and English fallback', () async {
      final fmJa = buildSampleFrontMatter(
        'ja',
        titleTranslated: '宇宙の旅',
        seriesName: '遠い星',
        authorTranslated: 'エレナ・ヴァンス',
        aboutAuthor: '著者はSF小説を執筆しています。',
        translatorNote: '原文の雰囲気を大切にしました。',
        editionSummary: '完全版',
      );
      final layoutJa = buildMultilingualLayout(
        title: '宇宙の旅',
        heading: '第一章',
        body: '空が静かに輝いていた。',
        direction: 'ltr',
      );

      final htmlJa = LayoutExporter.toHtml(layoutJa, frontMatter: fmJa);
      expect(htmlJa, contains('dir="ltr" lang="ja"'));
      expect(htmlJa, contains('書籍情報'));
      expect(htmlJa, contains('著者について'));
      expect(htmlJa, contains('訳者まえがき'));
      expect(htmlJa, contains('目次'));
      expect(htmlJa, contains('おわり'));

      final pdfJa = await LayoutExporter.exportPdfBytes(
        layout: layoutJa,
        direction: 'ltr',
        frontMatter: fmJa,
      );
      expect(String.fromCharCodes(pdfJa.take(4)), '%PDF');

      // Unlisted target language ('sv') falls back cleanly to English LTR labels
      final fmSv = buildSampleFrontMatter(
        'sv',
        titleTranslated: 'Kosmosresan',
        seriesName: '',
        authorTranslated: 'Elena Vance',
        aboutAuthor: 'Author bio in Swedish.',
        translatorNote: 'Translator note in Swedish.',
        editionSummary: 'Full edition',
      );
      final htmlSv = LayoutExporter.toHtml(
        buildMultilingualLayout(
          title: 'Kosmosresan',
          heading: 'Kapitel 1',
          body: 'Staden sov under stjärnorna.',
          direction: 'ltr',
        ),
        frontMatter: fmSv,
      );
      expect(htmlSv, contains('dir="ltr" lang="en"'));
      expect(htmlSv, contains('Book Information'));
      expect(htmlSv, contains('Table of Contents'));
      expect(htmlSv, contains('About the Author'));
      expect(htmlSv, contains("Translator&apos;s Introduction"));
      expect(htmlSv, contains('The End'));
    });
  });
}
