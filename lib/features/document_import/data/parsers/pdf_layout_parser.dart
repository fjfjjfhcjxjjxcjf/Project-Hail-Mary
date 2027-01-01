import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart';

import '../../../../core/services/persian_typography_engine.dart'
    show dehyphenateText, sanitizePdfRenderText;
import '../../../manga_translation/data/manga_loader_service.dart';
import '../../domain/entities/document_element.dart';
import '../../domain/entities/layout_parser.dart';

/// Cleans common PDF kerning artifacts (e.g. "Y ou" -> "You", "T o" -> "To")
/// without touching standalone words "A " or "I ", plus joins hyphenated breaks
/// and strips exotic spaces / stray Greek Ά glyph artifacts.
String cleanPdfKerning(String text) {
  if (text.isEmpty) return text;
  var cleaned = sanitizePdfRenderText(dehyphenateText(text));
  cleaned = cleaned.replaceAllMapped(
    RegExp(r'\b([B-HJ-Z])[ \t]+([a-z]{1,})\b'),
    (m) => '${m[1]}${m[2]}',
  );
  cleaned = cleaned.replaceAllMapped(
    RegExp(r'\b([A-Z]{2,})[ \t]+s\b'),
    (m) => '${m[1]}s',
  );
  return cleaned;
}

class _ExtractedPdfLine {
  String text;
  double left;
  double top;
  double width;
  double height;
  double fontSize;
  String fontStyle;
  String fontName;
  DocItemLabel label;
  bool isTocOrIndex;

  _ExtractedPdfLine({
    required this.text,
    required this.left,
    required this.top,
    required this.width,
    required this.height,
    required this.fontSize,
    required this.fontStyle,
    required this.fontName,
    required this.label,
    this.isTocOrIndex = false,
  });
}

class _PdfParseResult {
  final DocumentLayout layout;
  final List<int> missingPlatePageIndices;

  const _PdfParseResult({
    required this.layout,
    required this.missingPlatePageIndices,
  });
}

/// PDF parser: extracts text with formatting, TOC/index structure preservation,
/// smart de-hyphenation, glyph cleanup, and cover/plate/inline image extraction.
/// Runs text & XObject extraction on a compute isolate; uses Android PdfRenderer
/// selectively ONLY for scanned plates/complex figures pure-Dart cannot decode.
class PdfLayoutParser implements LayoutParser {
  static const MethodChannel _pdfRendererChannel =
      MethodChannel('com.holkimanyus/pdf_renderer');

  static final RegExp _tocOrIndexEntryRegex = RegExp(
    r'(\.{3,}|…{2,}|'
    r'^(?:[ivxlcdmIVXLCDM]{1,7}|Chapter\s+\w+|Part\s+\w+|Plate\s+\w+|Fig(?:ure)?\.?\s*\d+|\d+(?:\.\d+)*)[.:\s]|'
    r'\s+(?:[ivxlcdm]{1,7}|[IVXLCDM]{1,7}|\d{1,4}(?:\s*[-–,]\s*\d{1,4})*)$)',
  );

  static final RegExp _shortPageNumberTokenRegex = RegExp(
    r'^(?:[ivxlcdm]{1,7}|[IVXLCDM]{1,7}|\d{1,4}(?:\s*[-–,]\s*\d{1,4})*)$',
  );

  static final RegExp _romanSectionRegex = RegExp(
    r'^(?=[IVXLCDM]{1,6}$)M{0,2}(CM|CD|D?C{0,3})(XC|XL|L?X{0,3})(IX|IV|V?I{0,3})$',
  );

  static final RegExp _chapterPrefixRegex = RegExp(
    r'^(?:فصل(?:\s|$)|بخش(?:\s|$)|باب(?:\s|$)|دفتر(?:\s|$)|پرده(?:\s|$)|گفتار(?:\s|$)|'
    r'مقدمه$|پیشگفتار$|پیش‌گفتار$|پی‌گفتار$|موخره$|خاتمه$|یادداشت‌ها$|'
    r'chapter(?:\s|$)|part(?:\s|$)|section(?:\s|$)|book(?:\s|$)|'
    r'prologue$|epilogue$|preface$|foreword$|introduction$|appendix(?:\s|$))',
    caseSensitive: false,
  );

  static final RegExp _numericHeadingRegex = RegExp(
    r'^(?:\d{1,3}|[۰-۹]{1,3})\.(?:\s+[^\n.!?؟؛]{1,70})?$',
  );

  static final RegExp _pdfPromoSpamRegex = RegExp(
    r'(faggotcrimewave|bootygang|noblogs\.org|@protonmail\.com|'
    r'made\s+with\s+pirated\s+copies|you\s+can\s+steal\s+too|'
    r'anti-?copyright|z-?library|1lib\.\w+|'
    r'(?:generated\s+by\s+|created\s+with\s+)?\bcalibre\s+\d+(?:\.\d+)*|'
    r'ePub\s*(?:base)?\s*r\d+(?:\.\d+)?|\bTitivillus\b|تیتیویلوس)',
    caseSensitive: false,
  );

  static final RegExp _copyrightMirrorBoilerplateRegex = RegExp(
    r'(blackmask\s+online|www\.blackmask\.com|http://[^\s]*blackmask[^\s]*|'
    r'project\s+gutenberg|archive\.org|sacred-texts\.com|manybooks\.net|'
    r'^\s*(?:https?://|www\.)\S+\s*$|'
    r'^\s*(?:copyright\s*(?:©|\(c\))?|©)\s*(?:19|20)\d{2}\b.{0,90}$|'
    r'^\s*(?:etext|e-text|prepared|produced|transcribed|digitized)\s+by\b.{0,90}$|'
    r'^\s*all\s+rights\s+reserved\.?\s*$)',
    caseSensitive: false,
  );

  static final RegExp _explicitTocHeadingRegex = RegExp(
    r'^(?:table\s+of\s+contents|contents|list\s+of\s+(?:poems|plates|illustrations|figures|chapters)|index|فهرست\s*مطالب|فهرست)\s*[:\-–—]?$',
    caseSensitive: false,
  );

  static final RegExp _tocLineEndingPageRegex = RegExp(
    r'(?:\.{3,}|…{2,}|(?:\s{2,}|\t)(?:[ivxlcdmIVXLCDM]{1,7}|\d{1,4})(?:\s*[-–,]\s*\d{1,4})?\s*$)',
  );

  static bool isCopyrightMirrorBoilerplate(String line) {
    final t = line.trim();
    if (t.isEmpty || t.length > 180) return false;
    return _pdfPromoSpamRegex.hasMatch(t) ||
        _copyrightMirrorBoilerplateRegex.hasMatch(t);
  }

  static String _normalizeTocMatchKey(String s) => s
      .toLowerCase()
      .replaceAll(RegExp(r'^[-•▪◦*\d۰-۹.)\s]+'), '')
      .replaceAll(RegExp(r'[\.\s…]+(?:\d+|[ivxlcdm]+)\s*$', caseSensitive: false), '')
      .replaceAll(RegExp(r'[^\w\u0600-\u06FF]+'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

  /// Conservative content-aware detector for duplicate TOC / mirror copyright pages.
  /// ALWAYS returns `false` (preserves page) when substantial literary prose
  /// (forewords, introductions, prefaces, essays) is present.
  static bool isDuplicateTocPage(
    List<DocumentElement> pageElements, {
    Set<String> documentChapterTitles = const {},
  }) {
    final lines = <String>[];
    bool hasRealProse = false;
    int narrativeSentenceCount = 0;
    int totalProseWords = 0;

    for (final el in pageElements) {
      if (el is! TextBlock) continue;
      final block = el.text.trim();
      if (block.isEmpty) continue;
      final blockLines = block
          .split(RegExp(r'\r?\n+'))
          .map((l) => l.trim())
          .where((l) => l.isNotEmpty)
          .toList();

      // Prose protection: long paragraphs with narrative punctuation are NEVER TOC pages.
      final bool looksLikeMultiSentenceProse = block.length >= 160 &&
          RegExp(r'[.!?؟؛]').allMatches(block).length >= 2 &&
          !_tocLineEndingPageRegex.hasMatch(block);
      if (looksLikeMultiSentenceProse) {
        hasRealProse = true;
      }

      for (final line in blockLines) {
        lines.add(line);
        if (isCopyrightMirrorBoilerplate(line)) continue;
        final words = line.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).length;
        if (!isTocOrIndexLine(line) &&
            words >= 10 &&
            RegExp(r'[.!?؟؛]\s*$').hasMatch(line)) {
          narrativeSentenceCount++;
        }
        if (!_tocLineEndingPageRegex.hasMatch(line)) {
          totalProseWords += words;
        }
      }
    }

    if (hasRealProse ||
        narrativeSentenceCount >= 2 ||
        (totalProseWords >= 160 &&
            !lines.any((l) => _explicitTocHeadingRegex.hasMatch(l)))) {
      return false;
    }

    final nonBoilerplate =
        lines.where((l) => !isCopyrightMirrorBoilerplate(l)).toList();
    final boilerplateCount = lines.length - nonBoilerplate.length;
    if (lines.isNotEmpty && nonBoilerplate.length <= 2 && boilerplateCount >= 1) {
      final hasNonBoilerplateNonTocHeader = nonBoilerplate.any(
        (l) => !_explicitTocHeadingRegex.hasMatch(l) && l.length > 50,
      );
      if (!hasNonBoilerplateNonTocHeader) {
        return true;
      }
    }

    final hasExplicitHeading =
        nonBoilerplate.any((l) => _explicitTocHeadingRegex.hasMatch(l));
    final listEntries = nonBoilerplate
        .where((l) => !_explicitTocHeadingRegex.hasMatch(l))
        .toList();
    if (listEntries.isEmpty) {
      return hasExplicitHeading;
    }

    int tocEntryHits = 0;
    int chapterMatchHits = 0;
    for (final entry in listEntries) {
      final bool isBulletedOrShort = entry.startsWith(RegExp(r'^[-•▪◦*]\s+')) ||
          isTocOrIndexLine(entry);
      if (_tocLineEndingPageRegex.hasMatch(entry) ||
          (hasExplicitHeading && isBulletedOrShort && entry.length <= 95)) {
        tocEntryHits++;
      }
      if (documentChapterTitles.isNotEmpty) {
        final key = _normalizeTocMatchKey(entry);
        if (key.length >= 3 && documentChapterTitles.contains(key)) {
          chapterMatchHits++;
        }
      }
    }

    final double pageNumRatio = tocEntryHits / listEntries.length;
    final double combinedRatio =
        (tocEntryHits > chapterMatchHits ? tocEntryHits : chapterMatchHits) /
            listEntries.length;
    final double unionHitsRatio = () {
      int hits = 0;
      for (final entry in listEntries) {
        final key = _normalizeTocMatchKey(entry);
        final matchesChapter =
            key.length >= 3 && documentChapterTitles.contains(key);
        final looksToc = _tocLineEndingPageRegex.hasMatch(entry) ||
            (hasExplicitHeading &&
                (entry.startsWith(RegExp(r'^[-•▪◦*]\s+')) ||
                    isTocOrIndexLine(entry)) &&
                entry.length <= 95);
        if (matchesChapter || looksToc) hits++;
      }
      return hits / listEntries.length;
    }();

    if (listEntries.length >= 3 && pageNumRatio > 0.60) return true;
    if (hasExplicitHeading && listEntries.length >= 2 && unionHitsRatio >= 0.50) {
      return true;
    }
    if (documentChapterTitles.isNotEmpty &&
        listEntries.length >= 3 &&
        combinedRatio > 0.60) {
      return true;
    }
    return false;
  }

  /// Removes duplicate source TOC pages and mirror copyright boilerplate blocks from [pages]
  /// while preserving introductions, forewords, essays, and images.
  static List<PageLayout> filterDuplicateTocPages(List<PageLayout> pages) {
    if (pages.isEmpty) return pages;

    final titleToPageIndices = <String, Set<int>>{};
    for (int p = 0; p < pages.length; p++) {
      for (final el in pages[p].elements) {
        if (el is! TextBlock) continue;
        final t = el.text.trim();
        if (t.isEmpty || t.length > 90 || t.contains('\n')) continue;
        if (el.label == DocItemLabel.sectionHeader ||
            el.label == DocItemLabel.title ||
            (el.fontWeight == 'bold' && !RegExp(r'[.!?؟؛]\s*$').hasMatch(t))) {
          final key = _normalizeTocMatchKey(t);
          if (key.length >= 3) {
            titleToPageIndices.putIfAbsent(key, () => <int>{}).add(p);
          }
        }
      }
    }

    final filtered = <PageLayout>[];
    for (int p = 0; p < pages.length; p++) {
      final page = pages[p];
      final otherPageTitles = <String>{
        for (final entry in titleToPageIndices.entries)
          if (entry.value.any((idx) => idx != p)) entry.key,
      };
      if (isDuplicateTocPage(
        page.elements,
        documentChapterTitles: otherPageTitles,
      )) {
        continue;
      }

      final cleanedElements = <DocumentElement>[];
      for (final el in page.elements) {
        if (el is TextBlock) {
          final keptLines = el.text
              .split(RegExp(r'\r?\n'))
              .where((line) => !isCopyrightMirrorBoilerplate(line))
              .join('\n')
              .trim();
          if (keptLines.isEmpty) continue;
          if (keptLines != el.text.trim()) {
            cleanedElements.add(
              DocumentElement.textBlock(
                text: keptLines,
                orig: el.orig,
                x: el.x,
                y: el.y,
                width: el.width,
                height: el.height,
                fontSize: el.fontSize,
                fontWeight: el.fontWeight,
                fontStyle: el.fontStyle,
                fontFamily: el.fontFamily,
                color: el.color,
                language: el.language,
                label: el.label,
                contentLayer: el.contentLayer,
                selfRef: el.selfRef,
                readingOrder: el.readingOrder,
              ),
            );
          } else {
            cleanedElements.add(el);
          }
        } else {
          cleanedElements.add(el);
        }
      }
      if (cleanedElements.isNotEmpty) {
        filtered.add(page.copyWith(elements: cleanedElements));
      }
    }
    return filtered.isEmpty ? pages : filtered;
  }

  static bool isStandaloneRomanNumeral(String line) {
    final t = line.trim();
    if (t.isEmpty || t.length > 6) return false;
    return _romanSectionRegex.hasMatch(t);
  }

  static bool _isLongNearDuplicate(
    String candidate,
    List<String> seenNormalized,
  ) {
    final norm = candidate.toLowerCase().replaceAll(RegExp(r'\s+'), ' ').trim();
    if (norm.length < 75) return false;
    final cWords = norm.split(' ').where((w) => w.isNotEmpty).toSet();
    if (cWords.length < 12) return false;
    for (final prev in seenNormalized) {
      if (prev == norm) return true;
      final pWords = prev.split(' ').where((w) => w.isNotEmpty).toSet();
      if (pWords.length < 12) continue;
      final inter = cWords.intersection(pWords).length;
      final union = cWords.union(pWords).length;
      if (union > 0 && inter / union >= 0.85) return true;
    }
    return false;
  }

  static bool isTocOrIndexLine(String line) {
    final t = line.trim();
    if (t.isEmpty || t.length > 140) return false;
    return _tocOrIndexEntryRegex.hasMatch(t);
  }

  @override
  List<String> get supportedExtensions => ['.pdf'];

  @override
  /// Fast metadata-only reader so large PDFs open immediately without full parsing.
  static Future<DocumentLayout> readPageCountOnly(String filePath) async {
    final pageCount = await compute(_readPdfPageCountInBackground, filePath);
    final safeCount = pageCount < 1 ? 1 : pageCount;
    final pages = List<PageLayout>.generate(
      safeCount,
      (i) => PageLayout(
        pageNumber: i + 1,
        width: 595,
        height: 842,
        elements: <DocumentElement>[],
      ),
    );
    final fileName = filePath.split(RegExp(r'[/\\]')).last;
    return DocumentLayout(
      pages: pages,
      title: fileName.replaceAll(RegExp(r'\.[^.]+$'), ''),
      sourceFormat: 'pdf',
    );
  }

  static int _readPdfPageCountInBackground(String filePath) {
    final file = File(filePath);
    if (!file.existsSync()) {
      throw Exception('File does not exist: $filePath');
    }
    final bytes = file.readAsBytesSync();
    PdfDocument? document;
    try {
      document = PdfDocument(inputBytes: bytes);
      return document.pages.count;
    } finally {
      document?.dispose();
    }
  }

  Future<DocumentLayout> parseLayout(String filePath) async {
    final result = await compute(_parsePdfInBackground, filePath);
    var layout = result.layout;

    // Android selective fallback ONLY for missing scanned plates (e.g. CCITT/JBIG2/JP2 figures
    // or full-page plates such as Mandala of Hevajra) so text-only pages remain untouched.
    if (Platform.isAndroid &&
        result.missingPlatePageIndices.isNotEmpty &&
        layout.pages.isNotEmpty) {
      layout = await _rescueMissingAndroidPlates(
        filePath,
        layout,
        result.missingPlatePageIndices,
      );
    }
    return layout;
  }

  static Future<DocumentLayout> _rescueMissingAndroidPlates(
    String filePath,
    DocumentLayout layout,
    List<int> candidates,
  ) async {
    final capped = candidates.take(25).toList();
    final renderedTempPaths = <String>[];
    try {
      final rawMap = await _pdfRendererChannel.invokeMapMethod<dynamic, dynamic>(
        'renderPdfPages',
        <String, dynamic>{
          'path': filePath,
          'pageIndices': capped,
          'maxEdgePx': 1450,
        },
      );
      if (rawMap == null || rawMap.isEmpty) return layout;

      final pages = List<PageLayout>.from(layout.pages, growable: true);
      final images = List<ExtractedImage>.from(
        layout.extractedImages,
        growable: true,
      );

      // Compute cumulative TextBlock end index per page
      final pageEndBlock = <int>[];
      int runningBlocks = 0;
      for (final p in pages) {
        runningBlocks += p.elements.whereType<TextBlock>().length;
        pageEndBlock.add(runningBlocks - 1);
      }

      final sortedPageKeys = rawMap.keys
          .map((k) => k is int ? k : int.tryParse(k.toString()))
          .whereType<int>()
          .where((idx) => idx >= 0 && idx < pages.length)
          .toList()
        ..sort();

      for (final pageIdx in sortedPageKeys) {
        final imgPath = rawMap[pageIdx]?.toString() ??
            rawMap['$pageIdx']?.toString() ??
            '';
        if (imgPath.isEmpty) continue;
        renderedTempPaths.add(imgPath);
        final imgFile = File(imgPath);
        if (!await imgFile.exists()) continue;
        final imgBytes = await imgFile.readAsBytes();
        if (imgBytes.isEmpty) continue;

        final dims = ExtractedImage.probeDimensions(imgBytes);
        if (ExtractedImage.isJunkImage(
          'pdf_plate_${pageIdx + 1}.jpg',
          imgBytes.length,
          width: dims.width,
          height: dims.height,
        )) {
          continue;
        }

        final pageTexts = pages[pageIdx].elements.whereType<TextBlock>().toList();
        final textChars = pageTexts.fold<int>(0, (s, b) => s + b.text.trim().length);
        final isCover =
            images.every((im) => !im.isCover) && pageIdx == 0 && textChars <= 45;
        final anchor = isCover ? -1 : pageEndBlock[pageIdx];

        final imgId = 'IMG_${images.length}';
        String caption = '';
        for (final tb in pageTexts) {
          if (ExtractedImage.extractFigureNumber(tb.text) != null &&
              tb.text.trim().length <= 180) {
            caption = tb.text.trim();
            break;
          }
        }

        images.add(
          ExtractedImage(
            bytes: imgBytes,
            isCover: isCover,
            afterBlockIndex: anchor,
            mimeType: 'image/jpeg',
            name: isCover ? 'pdf_cover.jpg' : 'pdf_plate_p${pageIdx + 1}.jpg',
            width: dims.width,
            height: dims.height,
            id: imgId,
            pageIndex: pageIdx,
            caption: caption,
            tempFilePath: ExtractedImage.writeTempImageAsset(
              imgBytes,
              id: imgId,
              mimeType: 'image/jpeg',
              namespace: 'pdf',
            ),
          ),
        );
        pages[pageIdx] = pages[pageIdx].copyWith(
          elements: <DocumentElement>[
            if (isCover)
              DocumentElement.imageBlock(
                imageBytes: imgBytes,
                width: dims.width.toDouble(),
                height: dims.height.toDouble(),
                mimeType: 'image/jpeg',
                altText: 'Cover',
                selfRef: '#/cover',
                readingOrder: -1,
              ),
            ...pages[pageIdx].elements,
            if (!isCover)
              DocumentElement.imageBlock(
                imageBytes: imgBytes,
                width: dims.width.toDouble(),
                height: dims.height.toDouble(),
                mimeType: 'image/jpeg',
                altText: 'Plate p${pageIdx + 1}',
                selfRef: '#/p${pageIdx + 1}/plate',
              ),
          ],
        );
      }

      // Keep extractedImages ordered cleanly: cover first, then ascending afterBlockIndex
      images.sort((a, b) {
        if (a.isCover != b.isCover) return a.isCover ? -1 : 1;
        return a.afterBlockIndex.compareTo(b.afterBlockIndex);
      });

      return layout.copyWith(
        pages: pages,
        extractedImages: images,
      );
    } on MissingPluginException {
      return layout;
    } catch (e) {
      debugPrint('[PdfLayoutParser] Android plate rescue skipped: $e');
      return layout;
    } finally {
      for (final p in renderedTempPaths) {
        try {
          final f = File(p);
          if (await f.exists()) await f.delete();
        } catch (_) {}
      }
    }
  }

  static _PdfParseResult _parsePdfInBackground(String filePath) {
    final file = File(filePath);
    if (!file.existsSync()) {
      throw Exception('File does not exist: $filePath');
    }

    final bytes = file.readAsBytesSync();
    PdfDocument? document;

    try {
      document = PdfDocument(inputBytes: bytes);
      final pages = <PageLayout>[];
      int globalReadingOrder = 0;
      final textExtractor = PdfTextExtractor(document);
      final terminalPunct = RegExp(r'[.?!’”"»؛؟:][\s]*$');

      final rawPagesLines = <List<TextLine>>[];
      final pageClientSizes = <Size>[];
      final edgePageCounts = <String, Set<int>>{};

      for (int i = 0; i < document.pages.count; i++) {
        final size = document.pages[i].getClientSize();
        pageClientSizes.add(size);
        final rawTextLines = textExtractor.extractTextLines(
          startPageIndex: i,
          endPageIndex: i,
        );
        rawPagesLines.add(rawTextLines);
        for (final line in rawTextLines) {
          final txt = cleanPdfKerning(line.text.trim());
          if (txt.isEmpty || txt.length > 75 || isStandaloneRomanNumeral(txt)) {
            continue;
          }
          final topBand = line.bounds.top < size.height * 0.11;
          final botBand =
              (line.bounds.top + line.bounds.height) > size.height * 0.89;
          if (topBand || botBand) {
            final key = txt.toLowerCase().replaceAll(RegExp(r'\s+'), ' ').trim();
            edgePageCounts.putIfAbsent(key, () => <int>{}).add(i);
          }
        }
      }

      final repeatingEdgeTexts = <String>{
        if (document.pages.count >= 4)
          for (final entry in edgePageCounts.entries)
            if (entry.value.length >= 2) entry.key,
      };
      final seenLongParagraphs = <String>[];

      for (int i = 0; i < document.pages.count; i++) {
        final pageNumber = i + 1;
        final pageElements = <DocumentElement>[];

        final size = pageClientSizes[i];
        final pageWidth = size.width;
        final pageHeight = size.height;

        final rawTextLines = rawPagesLines[i];

        // Sort into visual top-to-bottom / left-to-right reading lines first so
        // TOC titles & right-aligned page numbers share exact row ordering cleanly.
        final sortedRawLines = List<TextLine>.from(rawTextLines, growable: true)
          ..sort((a, b) {
            final rowTol =
                math.max(a.bounds.height, b.bounds.height).clamp(6.0, 24.0) * 0.55;
            if ((a.bounds.top - b.bounds.top).abs() <= rowTol) {
              return a.bounds.left.compareTo(b.bounds.left);
            }
            return a.bounds.top.compareTo(b.bounds.top);
          });

        // Detect TOC / Index / List-of-Plates pages before merging wrapped prose
        int tocHintCount = 0;
        for (int li = 0; li < sortedRawLines.length; li++) {
          final txt = cleanPdfKerning(sortedRawLines[li].text.trim());
          if (isTocOrIndexLine(txt)) tocHintCount++;
          if (li > 0) {
            final prevLine = sortedRawLines[li - 1];
            final curLine = sortedRawLines[li];
            final rowTol = math.max(prevLine.bounds.height, curLine.bounds.height) * 0.55;
            if ((prevLine.bounds.top - curLine.bounds.top).abs() <= rowTol &&
                _shortPageNumberTokenRegex.hasMatch(txt)) {
              tocHintCount++;
            }
          }
        }
        final firstHeading = sortedRawLines.isNotEmpty
            ? cleanPdfKerning(sortedRawLines.first.text.trim()).toLowerCase()
            : '';
        final isTocOrIndexPage = tocHintCount >= 3 ||
            RegExp(r'^(?:contents|table of contents|index|list of (?:plates|illustrations|figures)|فهرست)')
                .hasMatch(firstHeading);

        final extractedLines = <_ExtractedPdfLine>[];

        for (final line in sortedRawLines) {
          final rawLineText = cleanPdfKerning(line.text.trim());
          if (rawLineText.isEmpty) continue;
          if (_pdfPromoSpamRegex.hasMatch(rawLineText)) continue;

          final bounds = line.bounds;
          final bool inTopBand = bounds.top < pageHeight * 0.11;
          final bool inBotBand =
              (bounds.top + bounds.height) > pageHeight * 0.89;
          final normEdge =
              rawLineText.toLowerCase().replaceAll(RegExp(r'\s+'), ' ').trim();
          final bool isIsolatedRoman = isStandaloneRomanNumeral(rawLineText) &&
              (rawLineText != 'I' ||
                  line.fontSize >= 14.5 ||
                  (bounds.left > pageWidth * 0.22 &&
                      (bounds.left + bounds.width) < pageWidth * 0.78));

          if (!isIsolatedRoman && (inTopBand || inBotBand)) {
            if (!isTocOrIndexPage &&
                (RegExp(r'^\d{1,4}$').hasMatch(rawLineText) ||
                    repeatingEdgeTexts.contains(normEdge))) {
              continue;
            }
          }

          final bool lineLooksToc = isTocOrIndexPage || isTocOrIndexLine(rawLineText);

          // Combine left TOC/index title + right-hand page number/Roman numeral on the SAME Y row
          if (extractedLines.isNotEmpty && !isIsolatedRoman) {
            final prev = extractedLines.last;
            final sameRowTol = math.max(prev.height, bounds.height) * 0.55;
            final isSameRow = (bounds.top - prev.top).abs() <= sameRowTol &&
                bounds.left > prev.left + prev.width * 0.6;
            if (isSameRow &&
                (isTocOrIndexPage ||
                    _shortPageNumberTokenRegex.hasMatch(rawLineText))) {
              prev.text = '${prev.text}   $rawLineText';
              prev.width = math.max(prev.width, (bounds.left + bounds.width) - prev.left);
              prev.isTocOrIndex = true;
              continue;
            }
          }

          DocItemLabel label = DocItemLabel.text;
          final styleStr = line.fontStyle.toString();
          final looksLikeSentence =
              rawLineText.length > 100 || terminalPunct.hasMatch(rawLineText);
          final bool isCenteredLine = bounds.left > pageWidth * 0.20 &&
              (bounds.left + bounds.width) < pageWidth * 0.80 &&
              rawLineText.length <= 75;
          final bool isExplicitSection = !looksLikeSentence &&
              rawLineText.length <= 80 &&
              (_chapterPrefixRegex.hasMatch(rawLineText) ||
                  (_numericHeadingRegex.hasMatch(rawLineText) &&
                      (line.fontSize >= 13.0 ||
                          styleStr.contains('bold') ||
                          isCenteredLine)));

          if (isIsolatedRoman || isExplicitSection) {
            label = DocItemLabel.sectionHeader;
          } else if (line.fontSize > 22 && !looksLikeSentence) {
            label = DocItemLabel.title;
          } else if ((line.fontSize > 17 ||
                  (line.fontSize >= 13.5 && styleStr.contains('bold'))) &&
              !looksLikeSentence &&
              rawLineText.length <= 80) {
            label = DocItemLabel.sectionHeader;
          } else if (line.fontSize > 13 &&
              styleStr.contains('italic') &&
              !looksLikeSentence) {
            label = DocItemLabel.subtitle;
          } else if (rawLineText.startsWith(RegExp(r'^\d+[\.\)]\s')) ||
              rawLineText.startsWith(RegExp(r'^[-•]\s'))) {
            label = DocItemLabel.listItem;
          }

          // Merge visually wrapped PDF prose lines (NEVER collapse TOC/index lines or Roman headings!)
          if (extractedLines.isNotEmpty) {
            final prev = extractedLines.last;
            final isPrevHeader = prev.label == DocItemLabel.title ||
                prev.label == DocItemLabel.sectionHeader;
            final isCurHeader = label == DocItemLabel.title ||
                label == DocItemLabel.sectionHeader;
            final isCurListItem = label == DocItemLabel.listItem;
            final lineGap = bounds.top - (prev.top + prev.height);
            final sameColumn = (bounds.left - prev.left).abs() < 50;
            final isHyphenBreak = RegExp(r'[A-Za-zÀ-ÿ]-$').hasMatch(prev.text) &&
                RegExp(r'^[a-zà-ÿ]').hasMatch(rawLineText);

            final canMerge = !isTocOrIndexPage &&
                !prev.isTocOrIndex &&
                !lineLooksToc &&
                !isPrevHeader &&
                !isCurHeader &&
                !isCurListItem &&
                (!terminalPunct.hasMatch(prev.text) || isHyphenBreak) &&
                sameColumn &&
                lineGap >= -prev.height * 0.5 &&
                lineGap <= prev.height * 2.5 &&
                (line.fontSize - prev.fontSize).abs() < 2.5;

            if (canMerge) {
              if (isHyphenBreak) {
                prev.text =
                    '${prev.text.substring(0, prev.text.length - 1)}$rawLineText';
              } else {
                prev.text = '${prev.text} $rawLineText';
              }
              final right =
                  (bounds.left + bounds.width) > (prev.left + prev.width)
                      ? (bounds.left + bounds.width)
                      : (prev.left + prev.width);
              final bottom = bounds.top + bounds.height;
              prev.left = bounds.left < prev.left ? bounds.left : prev.left;
              prev.width = right - prev.left;
              prev.height = bottom - prev.top;
              continue;
            }
          }

          extractedLines.add(
            _ExtractedPdfLine(
              text: rawLineText,
              left: bounds.left,
              top: bounds.top,
              width: bounds.width,
              height: bounds.height,
              fontSize: line.fontSize,
              fontStyle: styleStr,
              fontName: line.fontName,
              label: label,
              isTocOrIndex: lineLooksToc,
            ),
          );
        }

        for (final el in extractedLines) {
          final finalText = cleanPdfKerning(el.text);
          if (_pdfPromoSpamRegex.hasMatch(finalText)) continue;
          if (!isTocOrIndexPage &&
              _isLongNearDuplicate(finalText, seenLongParagraphs)) {
            continue;
          }
          if (i == document.pages.count - 1 &&
              i >= 2 &&
              RegExp(r'^[A-Z]{2,5}$').hasMatch(finalText.trim())) {
            // Skip stray watermark/back-cover isolated word artifacts like "OUT"
            continue;
          }
          final normLong =
              finalText.toLowerCase().replaceAll(RegExp(r'\s+'), ' ').trim();
          if (normLong.length >= 75) {
            seenLongParagraphs.add(normLong);
          }

          pageElements.add(
            DocumentElement.textBlock(
              text: finalText,
              orig: finalText,
              x: el.left,
              y: el.top,
              width: el.width,
              height: el.height,
              fontSize: el.fontSize,
              fontWeight: el.fontStyle.contains('bold') ? 'bold' : 'normal',
              fontStyle: el.fontStyle.contains('italic') ? 'italic' : 'normal',
              fontFamily: el.fontName,
              label: el.label,
              contentLayer: ContentLayer.body,
              selfRef: '#/p$pageNumber/t${pageElements.length}',
              readingOrder: globalReadingOrder++,
            ),
          );
        }

        final sortedElements = _safeSortBlocks(
          pageElements,
          pageWidth,
          allowTwoColumnSplit: !isTocOrIndexPage,
        );

        pages.add(
          PageLayout(
            pageNumber: pageNumber,
            elements: sortedElements,
            pageWidth: pageWidth,
            pageHeight: pageHeight,
          ),
        );
      }

      final title = document.documentInformation?.title ?? '';
      final author = document.documentInformation?.author ?? '';
      final imageResult = _extractRasterImagesWithAnchors(bytes, pages);

      return _PdfParseResult(
        layout: DocumentLayout(
          pages: pages,
          title: title.isNotEmpty ? cleanPdfKerning(title) : _extractTitleFromPath(filePath),
          author: cleanPdfKerning(author),
          sourceFormat: 'pdf',
          totalPages: pages.length,
          extractedImages: imageResult.images,
        ),
        missingPlatePageIndices: imageResult.missingPlatePageIndices,
      );
    } catch (e) {
      throw Exception('PDF extraction failed: $e');
    } finally {
      document?.dispose();
    }
  }

  /// Extracts embedded raster images & full-page plates (`width > 300 && height > 300`
  /// OR `bytes >= 5120`), skipping icons/logos, and tracks any pages whose scanned plates
  /// require Android PdfRenderer rescue (e.g. CCITT/JBIG2/JP2 or empty-text plate pages).
  static ({List<ExtractedImage> images, List<int> missingPlatePageIndices})
      _extractRasterImagesWithAnchors(
    Uint8List pdfBytes,
    List<PageLayout> pages,
  ) {
    final anchored = <ExtractedImage>[];
    final pagesWithImage = <int>{};
    final pagesWithUnextractedImageObj = <int>{};

    try {
      final pageEndBlock = <int>[];
      int runningBlocks = 0;
      for (final p in pages) {
        runningBlocks += p.elements.whereType<TextBlock>().length;
        pageEndBlock.add(runningBlocks - 1);
      }

      final rawText = latin1.decode(pdfBytes, allowInvalid: true);
      final objRegex = RegExp(r'(\d+)\s+\d+\s+obj\b');
      final objMatches = objRegex.allMatches(rawText).toList();
      final objRanges = <int, (int start, int end, String header)>{};
      final pageObjectIds = <int>[];

      for (int idx = 0; idx < objMatches.length; idx++) {
        final m = objMatches[idx];
        final id = int.tryParse(m.group(1)!);
        if (id == null) continue;
        final start = m.start;
        final end = idx + 1 < objMatches.length
            ? objMatches[idx + 1].start
            : pdfBytes.length;
        final headerEnd = math.min(end, start + 8192);
        final header = rawText.substring(start, headerEnd);
        objRanges[id] = (start, end, header);
        if (RegExp(r'/Type\s*/Page\b(?!s)').hasMatch(header)) {
          pageObjectIds.add(id);
        }
      }

      void collectXObjImageRefs(
        String xObjText,
        Set<int> outImgIds,
        Set<int> visitedFormIds,
      ) {
        final section =
            RegExp(r'/XObject\s*<<([\s\S]*?)>>').firstMatch(xObjText)?.group(1) ??
                xObjText;
        for (final ref in RegExp(r'/\S+\s+(\d+)\s+\d+\s+R').allMatches(section)) {
          final objId = int.tryParse(ref.group(1)!);
          if (objId == null) continue;
          final target = objRanges[objId];
          if (target == null) continue;
          if (RegExp(r'/Subtype\s*/Image\b').hasMatch(target.$3)) {
            outImgIds.add(objId);
          } else if (RegExp(r'/Subtype\s*/Form\b').hasMatch(target.$3) &&
              visitedFormIds.add(objId)) {
            var formHdr = target.$3;
            final formResRef = RegExp(r'/Resources\s+(\d+)\s+\d+\s+R').firstMatch(formHdr);
            if (formResRef != null) {
              final rid = int.tryParse(formResRef.group(1)!);
              if (rid != null && objRanges.containsKey(rid)) {
                formHdr = '$formHdr\n${objRanges[rid]!.$3}';
              }
            }
            collectXObjImageRefs(formHdr, outImgIds, visitedFormIds);
          }
        }
      }

      bool mappedViaPages = false;
      if (pageObjectIds.length == pages.length && pages.isNotEmpty) {
        final usedImageObjIds = <int>{};
        for (int pIdx = 0; pIdx < pageObjectIds.length; pIdx++) {
          final pageInfo = objRanges[pageObjectIds[pIdx]];
          if (pageInfo == null) continue;
          var pageDict = pageInfo.$3;

          final resRef = RegExp(r'/Resources\s+(\d+)\s+\d+\s+R').firstMatch(pageDict);
          if (resRef != null) {
            final resId = int.tryParse(resRef.group(1)!);
            if (resId != null && objRanges.containsKey(resId)) {
              pageDict = '$pageDict\n${objRanges[resId]!.$3}';
            }
          }
          final xObjDictRef = RegExp(r'/XObject\s+(\d+)\s+\d+\s+R').firstMatch(pageDict);
          var xObjSource = pageDict;
          if (xObjDictRef != null) {
            final xObjId = int.tryParse(xObjDictRef.group(1)!);
            if (xObjId != null && objRanges.containsKey(xObjId)) {
              xObjSource = objRanges[xObjId]!.$3;
            }
          }

          final pageImageIds = <int>{};
          collectXObjImageRefs(xObjSource, pageImageIds, <int>{});

          for (final imgObjId in pageImageIds) {
            if (usedImageObjIds.contains(imgObjId)) continue;
            final imgRange = objRanges[imgObjId];
            if (imgRange == null) continue;
            usedImageObjIds.add(imgObjId);

            final objSlice =
                Uint8List.sublistView(pdfBytes, imgRange.$1, imgRange.$2);
            final imgs = MangaLoaderService.extractEmbeddedImagesFromPdfBytes(
              objSlice,
              fullPdfBytes: pdfBytes,
              targetObjectId: imgObjId,
            );
            if (imgs.isEmpty) {
              // Skip adding mask objects to missingPlatePageIndices
              if (!RegExp(r'/ImageMask\s+true\b').hasMatch(imgRange.$3)) {
                pagesWithUnextractedImageObj.add(pIdx);
              }
              continue;
            }
            for (final imgBytes in imgs) {
              final dims = ExtractedImage.probeDimensions(imgBytes);
              if (ExtractedImage.isJunkImage(
                '',
                imgBytes.length,
                width: dims.width,
                height: dims.height,
              )) {
                continue;
              }
              final pageTexts =
                  pages[pIdx].elements.whereType<TextBlock>().toList();
              final textCountOnPage = pageTexts.length;
              final pageTextChars = pageTexts.fold<int>(
                0,
                (s, b) => s + b.text.trim().length,
              );
              final isCover = anchored.isEmpty &&
                  pIdx == 0 &&
                  ((textCountOnPage <= 2) ||
                      (textCountOnPage <= 4 &&
                          pageTextChars <= 160 &&
                          (dims.width >= 350 || dims.height >= 350)));
              final anchor = isCover ? -1 : pageEndBlock[pIdx];
              final imgId = 'IMG_${anchored.length}';
              String caption = '';
              if (!isCover) {
                for (final tb in pageTexts) {
                  if (ExtractedImage.extractFigureNumber(tb.text) != null &&
                      tb.text.trim().length <= 180) {
                    caption = tb.text.trim();
                    break;
                  }
                }
              }
              anchored.add(
                ExtractedImage(
                  bytes: imgBytes,
                  isCover: isCover,
                  afterBlockIndex: anchor,
                  mimeType: 'image/jpeg',
                  name: isCover ? 'pdf_cover.jpg' : 'pdf_page_${pIdx + 1}.jpg',
                  width: dims.width,
                  height: dims.height,
                  id: imgId,
                  pageIndex: pIdx,
                  caption: caption,
                  tempFilePath: ExtractedImage.writeTempImageAsset(
                    imgBytes,
                    id: imgId,
                    mimeType: 'image/jpeg',
                    namespace: 'pdf',
                  ),
                ),
              );
              pages[pIdx] = pages[pIdx].copyWith(
                elements: <DocumentElement>[
                  if (isCover)
                    DocumentElement.imageBlock(
                      imageBytes: imgBytes,
                      width: dims.width.toDouble(),
                      height: dims.height.toDouble(),
                      mimeType: 'image/jpeg',
                      altText: 'Cover',
                      selfRef: '#/cover',
                      readingOrder: -1,
                    ),
                  ...pages[pIdx].elements,
                  if (!isCover)
                    DocumentElement.imageBlock(
                      imageBytes: imgBytes,
                      width: dims.width.toDouble(),
                      height: dims.height.toDouble(),
                      mimeType: 'image/jpeg',
                      altText: 'Image p${pIdx + 1}',
                      selfRef: '#/p${pIdx + 1}/img${anchored.length}',
                    ),
                ],
              );
              pagesWithImage.add(pIdx);
              mappedViaPages = true;
            }
          }
        }
      }

      // Fallback when PDF uses compressed /ObjStm pages: scan embedded images directly
      if (!mappedViaPages && pages.isNotEmpty) {
        final rawImages =
            MangaLoaderService.extractEmbeddedImagesFromPdfBytes(pdfBytes);
        for (int idx = 0; idx < rawImages.length; idx++) {
          final imgBytes = rawImages[idx];
          final dims = ExtractedImage.probeDimensions(imgBytes);
          if (ExtractedImage.isJunkImage(
            '',
            imgBytes.length,
            width: dims.width,
            height: dims.height,
          )) {
            continue;
          }
          final pageTexts = pages.first.elements.whereType<TextBlock>().toList();
          final pageZeroTexts = pageTexts.length;
          final pageZeroChars = pageTexts.fold<int>(
            0,
            (s, b) => s + b.text.trim().length,
          );
          final isCover = anchored.isEmpty &&
              ((pageZeroTexts <= 2) ||
                  (pageZeroTexts <= 4 &&
                      pageZeroChars <= 160 &&
                      (dims.width >= 350 || dims.height >= 350)));
          final targetPageIdx = isCover
              ? 0
              : (idx * pages.length ~/ math.max(1, rawImages.length))
                  .clamp(0, pages.length - 1);
          final anchor = isCover ? -1 : pageEndBlock[targetPageIdx];
          final imgId = 'IMG_${anchored.length}';
          String caption = '';
          if (!isCover) {
            for (final tb in pages[targetPageIdx].elements.whereType<TextBlock>()) {
              if (ExtractedImage.extractFigureNumber(tb.text) != null &&
                  tb.text.trim().length <= 180) {
                caption = tb.text.trim();
                break;
              }
            }
          }
          anchored.add(
            ExtractedImage(
              bytes: imgBytes,
              isCover: isCover,
              afterBlockIndex: anchor,
              mimeType: 'image/jpeg',
              name: isCover ? 'pdf_cover.jpg' : 'pdf_img_${idx + 1}.jpg',
              width: dims.width,
              height: dims.height,
              id: imgId,
              pageIndex: targetPageIdx,
              caption: caption,
              tempFilePath: ExtractedImage.writeTempImageAsset(
                imgBytes,
                id: imgId,
                mimeType: 'image/jpeg',
                namespace: 'pdf',
              ),
            ),
          );
          pages[targetPageIdx] = pages[targetPageIdx].copyWith(
            elements: <DocumentElement>[
              if (isCover)
                DocumentElement.imageBlock(
                  imageBytes: imgBytes,
                  width: dims.width.toDouble(),
                  height: dims.height.toDouble(),
                  mimeType: 'image/jpeg',
                  altText: 'Cover',
                  selfRef: '#/cover',
                  readingOrder: -1,
                ),
              ...pages[targetPageIdx].elements,
              if (!isCover)
                DocumentElement.imageBlock(
                  imageBytes: imgBytes,
                  width: dims.width.toDouble(),
                  height: dims.height.toDouble(),
                  mimeType: 'image/jpeg',
                  altText: 'Image ${idx + 1}',
                  selfRef: '#/p${targetPageIdx + 1}/img${idx + 1}',
                ),
            ],
          );
          pagesWithImage.add(targetPageIdx);
        }
      }
    } catch (e) {
      debugPrint('[PdfLayoutParser] Non-fatal raster image extraction skip: $e');
    }

    // Identify pages whose plates/illustrations couldn't be extracted via pure Dart
    final missingPlates = <int>[];
    for (int pIdx = 0; pIdx < pages.length; pIdx++) {
      if (pagesWithImage.contains(pIdx)) continue;
      final pageTexts = pages[pIdx].elements.whereType<TextBlock>().toList();
      final totalChars = pageTexts.fold<int>(0, (s, b) => s + b.text.trim().length);
      if (pagesWithUnextractedImageObj.contains(pIdx) ||
          (pageTexts.length <= 2 && totalChars < 60)) {
        missingPlates.add(pIdx);
      }
    }

    return (images: anchored, missingPlatePageIndices: missingPlates);
  }

  static String _extractTitleFromPath(String filePath) {
    final name = filePath.split(Platform.pathSeparator).last;
    return name.replaceAll(RegExp(r'\.[^.]+$'), '');
  }

  /// Preserves strict top-to-bottom reading order and only separates into columns
  /// when genuine parallel columns exist (never splitting TOC/index pages).
  static List<DocumentElement> _safeSortBlocks(
    List<DocumentElement> blocks,
    double pageWidth, {
    bool allowTwoColumnSplit = true,
  }) {
    if (blocks.length <= 1) return blocks;

    final sortedByY = List<DocumentElement>.from(blocks, growable: true)
      ..sort((a, b) {
        if ((a.y - b.y).abs() <= 6.0) {
          return a.x.compareTo(b.x);
        }
        return a.y.compareTo(b.y);
      });

    if (!allowTwoColumnSplit) return sortedByY;

    final midPoint = pageWidth / 2.0;
    final leftColumn = <DocumentElement>[];
    final rightColumn = <DocumentElement>[];
    final fullWidth = <DocumentElement>[];

    for (final block in sortedByY) {
      final bx = block.x;
      final bw = block.width;

      if (bx < midPoint && (bx + bw) > (midPoint + (pageWidth * 0.15))) {
        fullWidth.add(block);
      } else if (bx + bw * 0.5 < midPoint) {
        leftColumn.add(block);
      } else {
        rightColumn.add(block);
      }
    }

    // Only apply two-column split when left & right prose columns sit in genuinely disjoint horizontal halves
    if (leftColumn.length >= 3 && rightColumn.length >= 3) {
      final genuineTwoColumn =
          leftColumn.every((b) => (b.x + b.width) <= midPoint * 1.15) &&
              rightColumn.every((b) => b.x >= midPoint * 0.82);
      if (genuineTwoColumn) {
        final leftTop = leftColumn.first.y;
        final leftBottom = leftColumn.last.y;
        final rightTop = rightColumn.first.y;
        final rightBottom = rightColumn.last.y;
        final overlap =
            leftTop < rightBottom - 20.0 && rightTop < leftBottom - 20.0;
        if (overlap) {
          return [...fullWidth, ...leftColumn, ...rightColumn];
        }
      }
    }

    return sortedByY;
  }
}
