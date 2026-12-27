import 'dart:convert';
import 'dart:developer' as dev;
import 'dart:io';
import 'dart:ui';
import 'dart:typed_data';
import 'dart:math' as math;

import 'package:archive/archive.dart';
import 'package:path_provider/path_provider.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import '../entities/document_element.dart';
import '../entities/document_content.dart';
import '../../../../core/services/persian_typography_engine.dart'
    show cleanExportText, polishPersianTypography, sanitizePdfRenderText;

class LayoutExporter {
  static final RegExp _footnoteRegex = RegExp(
    r'\[\[\s*FOOTNOTE\s*(?::|：|\-|–|—)?\s*([\s\S]{1,800}?)\s*\]\]'
    r'|\[\s*FOOTNOTE\s*(?::|：|\-|–|—)?\s*([^\]\[]{1,800}?)\s*\]'
    r'|\]\]\s*FOOTNOTE\s*(?::|：|\-|–|—)?\s*([\s\S]{1,800}?)\s*\[\['
    r'|\]\s*FOOTNOTE\s*(?::|：|\-|–|—)?\s*([^\]\[]{1,800}?)\s*\[',
    caseSensitive: false,
  );
  static final RegExp _malformedFootnoteRegex = RegExp(
    r'(?:\[\[?\s*FOOTNOTE\b[^\n\]]*\]?\]?|\]?\]?\s*FOOTNOTE\b[^\n\[]*\[?\[?)',
    caseSensitive: false,
  );
  static final RegExp _inlineFootnoteTokenRegex = RegExp(
    r'\uFFF0FNPH_([A-J]+)\uFFF1',
  );
  static final RegExp _superscriptRunRegex = RegExp(
    r'[\u00B2\u00B3\u00B9\u2070\u2074-\u2079]+',
  );

  /// Strips tatweel (`ـ`) and optional Arabic tashkeel diacritics (`ً ٌ ٍ َ ُ ِ ّ ْ`)
  /// strictly on PDF heading strings before shaping so Persian bold heading glyphs
  /// render completely intact while preserving precomposed `آ`, ZWNJ (`\u200C`), and RTL order.
  static String sanitizePdfHeadingText(String input) {
    if (input.isEmpty) return input;
    return input
        .replaceAll(RegExp(r'[\u0640\u064B-\u0652\u0670]'), '')
        .replaceAll(RegExp(r'[ \t]{2,}'), ' ')
        .trim();
  }

  /// Converts a positive integer into Unicode superscript digits (`¹`, `²`, `³`, `⁴`, ...).
  static String toSuperscriptDigits(int n) {
    const supDigits = ['⁰', '¹', '²', '³', '⁴', '⁵', '⁶', '⁷', '⁸', '⁹'];
    final s = '$n';
    final buf = StringBuffer();
    for (int i = 0; i < s.length; i++) {
      final d = int.tryParse(s[i]);
      buf.write(d != null ? supDigits[d] : s[i]);
    }
    return buf.toString();
  }

  static String _encodeFnMarker(int n) {
    final letters = '$n'
        .codeUnits
        .map((c) => String.fromCharCode(65 + (c - 48)))
        .join();
    return '\uFFF0FNPH_$letters\uFFF1';
  }

  static int? _decodeFnMarker(String alphaId) {
    final digits = StringBuffer();
    for (int i = 0; i < alphaId.length; i++) {
      final code = alphaId.codeUnitAt(i) - 65;
      if (code < 0 || code > 9) return null;
      digits.write(code);
    }
    return int.tryParse(digits.toString());
  }

  /// Parses all `[[FOOTNOTE: ...]]` and `[FOOTNOTE: ...]` tags (including RTL-inverted or
  /// unnumbered glosses), returning cleaned body text with inline markers plus ordered notes.
  static ({String body, List<({int index, String note})> notes}) _extractFootnotes(
    String input, {
    required int startingIndex,
    String Function(int index)? inlineMarkerBuilder,
  }) {
    final notes = <({int index, String note})>[];
    int nextIdx = startingIndex;

    var replaced = input.replaceAllMapped(_footnoteRegex, (m) {
      final rawInner =
          (m.group(1) ?? m.group(2) ?? m.group(3) ?? m.group(4) ?? '').trim();
      final numbered = RegExp(
        r'^(?:(\d{1,3}|[۰-۹]{1,3}|[*†‡])\s*(?:-|\.|–|—|:|：)\s*)(.+)$',
        dotAll: true,
      ).firstMatch(rawInner);
      final cleanedBody = (numbered != null ? numbered.group(2)! : rawInner)
          .replaceAll(_malformedFootnoteRegex, '')
          .trim();
      if (cleanedBody.isEmpty) return '';
      final currentNum = nextIdx++;
      notes.add((index: currentNum, note: cleanedBody));
      return inlineMarkerBuilder != null
          ? inlineMarkerBuilder(currentNum)
          : toSuperscriptDigits(currentNum);
    });

    // Clean any malformed/unclosed literal FOOTNOTE wrapper so raw syntax never leaks
    replaced = replaced
        .replaceAll(_malformedFootnoteRegex, '')
        .replaceAllMapped(
          RegExp(r'[ \t]+([\u00B2\u00B3\u00B9\u2070\u2074-\u2079]+)'),
          (m) => m.group(1)!,
        )
        .replaceAllMapped(
          RegExp(r'[ \t]+(\uFFF0FNPH_[A-J]+\uFFF1)'),
          (m) => m.group(1)!,
        );
    return (body: replaced, notes: notes);
  }

  static String _renderHtmlInlineFootnotes(
    String xmlEscapedText, {
    required bool rtl,
  }) {
    return xmlEscapedText.replaceAllMapped(_inlineFootnoteTokenRegex, (m) {
      final numVal = _decodeFnMarker(m.group(1)!) ?? 1;
      final label = rtl ? formatPdfPageNumber(numVal, rtl: true) : '$numVal';
      return '<sup><a id="fnref-$numVal" href="#fn-$numVal">[$label]</a></sup>';
    });
  }

  static String _renderPlainInlineFootnotes(
    String text, {
    required bool rtl,
  }) {
    return text.replaceAllMapped(_inlineFootnoteTokenRegex, (m) {
      final numVal = _decodeFnMarker(m.group(1)!) ?? 1;
      final label = rtl ? formatPdfPageNumber(numVal, rtl: true) : '$numVal';
      return '[$label]';
    });
  }
  static final RegExp _imagePlaceholderRegex = RegExp(
    r'\[\[\s*IMAGE[_\-\s]*([0-9۰-۹٠-٩]+)\s*\]\]',
    caseSensitive: false,
  );
  static final RegExp _romanNumeralHeadingRegex = RegExp(
    r'^(?=[IVXLCDM]{1,6}$)M{0,2}(CM|CD|D?C{0,3})(XC|XL|L?X{0,3})(IX|IV|V?I{0,3})$',
  );
  static final RegExp _universalChapterRegex = RegExp(
    r'^(?:فصل(?:\s|$)|بخش(?:\s|$)|باب(?:\s|$)|دفتر(?:\s|$)|پرده(?:\s|$)|گفتار(?:\s|$)|'
    r'مقدمه$|پیشگفتار$|پیش‌گفتار$|پی‌گفتار$|موخره$|خاتمه$|یادداشت‌ها$|'
    r'chapter(?:\s|$)|part(?:\s|$)|section(?:\s|$)|book(?:\s|$)|'
    r'prologue$|epilogue$|preface$|foreword$|introduction$|appendix(?:\s|$)|notes$|'
    r'(?:\d{1,3}|[۰-۹]{1,3})\.(?:\s|$))',
    caseSensitive: false,
  );
  // EPUB/PDF release/junk watermarks that should be silently dropped (never strip genuine story dates)
  static final RegExp _junkReleaseRegex = RegExp(
    r'(ePub\s*(base)?\s*r\d+(\.\d+)?|Titivillus|تیتیویلوس|z-?library|1lib(\.\w+)?|'
    r'faggotcrimewave|bootygang|noblogs\.org|@protonmail\.com|'
    r'made\s+with\s+pirated\s+copies|you\s+can\s+steal\s+too|anti-?copyright|'
    r'(?:generated\s+by\s+|created\s+with\s+)?\bcalibre\s+\d+(?:\.\d+)*|'
    r'Editor\s*digital|Digital\s*editor|ویرایشگر\s*دیجیتال|'
    r'Diseño\s*de\s*cubierta|Cover\s*design|طراحی\s*جلد|'
    r'^\s*[\d\./-]+\s*(تیتیویلوس|Titivillus)\s*|'
    r'(تیتیویلوس|Titivillus)\s*[\d\./-]+|'
    r'پایه\s*r\d+(\.\d+)?)',
    caseSensitive: false,
  );
  static final RegExp _markdownBoldRegex = RegExp(r'\*\*(.*?)\*\*');
  static final RegExp _markdownItalicRegex = RegExp(r'\*(.*?)\*');
  static final RegExp _markdownHeaderRegex = RegExp(r'^#{1,6}\s+(.*)');
  static final RegExp _explicitChapterRegex = RegExp(
    r'^(?:فصل\s+|chapter\s+|part\s+)',
    caseSensitive: false,
  );
  static final RegExp _punctuationOnlyRegex = RegExp(
    r'^[\s\|\-—_«»\.\*#~،؛:!?؟]+$',
  );

  static String _stripImagePlaceholders(String input) =>
      input.replaceAll(_imagePlaceholderRegex, '').trim();

  static int? _parsePlaceholderKey(String? rawNum) {
    if (rawNum == null || rawNum.isEmpty) return null;
    const pDigits = '۰۱۲۳۴۵۶۷۸۹';
    const aDigits = '٠١٢٣٤٥٦٧٨٩';
    final buf = StringBuffer();
    for (int i = 0; i < rawNum.length; i++) {
      final ch = rawNum[i];
      final pi = pDigits.indexOf(ch);
      final ai = aDigits.indexOf(ch);
      buf.write(pi >= 0 ? pi : (ai >= 0 ? ai : ch));
    }
    return int.tryParse(buf.toString());
  }

  /// Recognizes clean standalone Roman numeral section headings (`I`, `II`, `III`, `IV`, `V`, ...).
  static bool isRomanNumeralHeading(String cleanText) {
    final t = cleanText.trim();
    if (t.isEmpty || t.length > 6 || t.contains('\n')) return false;
    return _romanNumeralHeadingRegex.hasMatch(t);
  }

  /// Checks if text contains RTL characters (Arabic, Persian, Hebrew, etc.)
  static bool _containsRtl(String text) {
    return RegExp(
      r'[\u0600-\u06FF\u0750-\u077F\u08A0-\u08FF\uFB50-\uFDFF\uFE70-\uFEFF]',
    ).hasMatch(text);
  }

  /// Checks if [text] is a near-duplicate of [previous] using normalized exact match
  /// or >= 92% word-token overlap (for >= 6 words).
  /// NEVER compares raw character length ratios (which falsely drops consecutive prose lines!).
  static bool _isNearDuplicate(String text, String? previous) {
    if (previous == null || previous.isEmpty) return false;
    final cleanText = text.replaceAll(RegExp(r'\s+'), ' ').trim();
    final cleanPrev = previous.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (cleanText.isEmpty) return false;
    if (cleanText == cleanPrev) return true;

    final wordsA = cleanText.toLowerCase().split(' ').where((w) => w.isNotEmpty).toSet();
    final wordsB = cleanPrev.toLowerCase().split(' ').where((w) => w.isNotEmpty).toSet();
    if (wordsA.length < 6 || wordsB.length < 6) return false;
    final intersection = wordsA.intersection(wordsB).length;
    final union = wordsA.union(wordsB).length;
    return union > 0 && (intersection / union) >= 0.92;
  }

  /// Exports a DocumentLayout to PDF in minimalist A5 Persian/RTL book layout.
  /// When share is true, opens the system share sheet after saving.
  static Future<String> exportToPdf({
    required DocumentLayout layout,
    required String fileName,
    String direction = 'ltr',
    String? aiForeword,
    bool share = true,
    void Function(int currentPage, int totalPages)? onProgress,
  }) async {
    final bytes = await exportPdfBytes(
      layout: layout,
      direction: direction,
      aiForeword: aiForeword,
      onProgress: onProgress,
    );

    // Write to temporary directory for reliable sharing on Android
    final dir = await getTemporaryDirectory();
    final filePath = '${dir.path}/$fileName';
    final file = File(filePath);
    await file.writeAsBytes(bytes);

    if (share) {
      await Share.shareXFiles([XFile(filePath)],
          subject: fileName, text: 'Translated: ${layout.title}');
    }

    return filePath;
  }

  static String formatPdfPageNumber(int pageNumber, {bool rtl = false}) {
    final ascii = '$pageNumber';
    if (!rtl) return ascii;
    const persianDigits = ['۰', '۱', '۲', '۳', '۴', '۵', '۶', '۷', '۸', '۹'];
    final buf = StringBuffer();
    for (int i = 0; i < ascii.length; i++) {
      final d = int.tryParse(ascii[i]);
      buf.write(d != null ? persianDigits[d] : ascii[i]);
    }
    return buf.toString();
  }

  /// Strict text sanitizer applied right before drawing ANY string into Syncfusion PDF.
  /// Replaces exotic/invisible spaces & stray Greek `Ά` (`U+0386`) while preserving `\u200C` ZWNJ.
  static String cleanPdfText(String input) => sanitizePdfRenderText(input);

  /// ONLY matches explicit chapter headers starting with `فصل ` / `Chapter ` / `Part `.
  /// Removes all loose short-line / no-period heuristics so regular story text ALWAYS
  /// renders in uniform 11pt Regular body typography.
  static bool isExplicitChapterHeading(String cleanText) {
    final t = cleanText.trim();
    if (t.isEmpty || t.length > 85 || t.contains('\n')) return false;
    return _explicitChapterRegex.hasMatch(t);
  }

  /// Universal chapter/section heading matcher covering `DocItemLabel.sectionHeader`,
  /// Roman numerals (`I`, `II`, ...), numeric markers (`1.`, `۱.`), `Chapter N`,
  /// `Part N`, `فصل ...`, `بخش ...`, and standalone short titles.
  static bool isUniversalSectionHeading(
    String cleanText, {
    DocItemLabel label = DocItemLabel.text,
  }) {
    final t = cleanText.trim();
    if (t.isEmpty || t.length > 90 || t.contains('\n')) return false;
    if (label == DocItemLabel.sectionHeader) {
      return !RegExp(r'[.!?؟؛]\s*$').hasMatch(t) ||
          isRomanNumeralHeading(t.replaceAll('.', '')) ||
          _universalChapterRegex.hasMatch(t);
    }
    if (isExplicitChapterHeading(t) || isRomanNumeralHeading(t)) return true;
    if (_universalChapterRegex.hasMatch(t)) {
      return t.length <= 75 && !RegExp(r'[،؛!?؟]\s*$').hasMatch(t);
    }
    return false;
  }

  /// Splits collapsed multi-dialogue or multi-line blocks cleanly into separate paragraphs:
  /// - Splits on line breaks (`\r?\n+`)
  /// - Splits before new Persian dialogue markers (`«` or dash turn after `[.؟!…»]`)
  static List<String> splitDialogueParagraphs(String text) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return const [];

    final out = <String>[];
    for (final rawLine in trimmed.split(RegExp(r'\r?\n+'))) {
      var line = rawLine.trim();
      if (line.isEmpty) continue;

      line = line.replaceAllMapped(
        RegExp(r'([.؟!…»])\s*(?:[—–-]\s*)?(?=«)'),
        (m) => '${m.group(1)}\n',
      );
      line = line.replaceAllMapped(
        RegExp(r'([.؟!…»])\s+(?=[—–]\s*\S)'),
        (m) => '${m.group(1)}\n',
      );

      for (final part in line.split('\n')) {
        var clean = part.trim();
        if (clean.isEmpty) continue;
        clean = clean.replaceFirst(RegExp(r'^[—–-]+\s*(?=«)'), '');
        if (clean.isNotEmpty) {
          out.add(clean);
        }
      }
    }
    return out;
  }

  static bool _isRecentDuplicate(String candidate, List<String> recentNormalized) {
    final clean = candidate.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (clean.isEmpty) return false;
    if (recentNormalized.isNotEmpty && clean == recentNormalized.last) {
      return true;
    }
    if (clean.length < 70) return false;
    for (final prev in recentNormalized) {
      if (_isNearDuplicate(clean, prev)) return true;
    }
    return false;
  }

  static void _recordRecentBlock(String text, List<String> recentNormalized) {
    final clean = text.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (clean.isEmpty) return;
    recentNormalized.add(clean);
    if (recentNormalized.length > 12) {
      recentNormalized.removeAt(0);
    }
  }

  static Future<Uint8List> exportPdfBytes({
    required DocumentLayout layout,
    String direction = 'ltr',
    String? aiForeword,
    void Function(int currentPage, int totalPages)? onProgress,
  }) async {
    final effectiveDirection =
        (layout.defaultDirection == 'rtl' ||
            (aiForeword != null && _containsRtl(aiForeword)))
        ? 'rtl'
        : direction;
    final isRtl = effectiveDirection == 'rtl';
    final allText = layout.allTextBlocks.map((b) => b.text).join(' ');
    final effectiveRtl = isRtl || _containsRtl(allText);

    // Load literary Naskh (Persian body), static flat Vazirmatn-Bold (Persian headings — 0 nested
    // compounds so Syncfusion subsetting never drops isolated ن/ی glyphs), Lora (Latin + superscripts),
    // and PlayfairDisplay Bold (Roman numerals/Latin titles).
    // Every font passes through sanitizeTtfZeroWidthGlyphs so U+200C (ZWNJ) / U+200D never render a vertical bar.
    final naskhBodyData = await _loadSanitizedFontBytesWithFallback(
      'assets/fonts/NotoNaskhArabic-Regular.ttf',
      'assets/fonts/NotoSansArabic-Regular.ttf',
    );
    // Static Vazirmatn Regular (0 nested compounds, complete آنگوس & Persian/Latin coverage)
    // avoids 8pt GSUB/overlap drops inside PDF footnotes.
    final sansRegularData =
        await _loadSanitizedFontBytes('assets/fonts/NotoSansArabic-Regular.ttf');
    final headingBoldData = await _loadSanitizedFontBytesWithFallback(
      'assets/fonts/Vazirmatn-Bold.ttf',
      'assets/fonts/NotoSansArabic-Regular.ttf',
    );
    final loraFontData =
        await _loadSanitizedFontBytes('assets/fonts/Lora-Regular.ttf');
    final playfairBoldData = await _loadSanitizedFontBytesWithFallback(
      'assets/fonts/PlayfairDisplay-Bold.ttf',
      'assets/fonts/Lora-Regular.ttf',
    );

    final document = PdfDocument();
    // Minimalist A5 book page size: 148 x 210 mm = 419.53 x 595.28 pt
    document.pageSettings.size = const Size(419.53, 595.28);
    document.pageSettings.margins.all = 0;

    // Endymion-inspired generous A5 margins
    const double leftMargin = 48.0;
    const double rightMargin = 48.0;
    const double topMargin = 54.0;
    const double bottomMargin = 54.0;
    const double paragraphSpacing = 9.0;
    const double bodyLineSpacing = 6.8;
    const double headerY = 22.0;

    final darkInkBrush = PdfSolidBrush(PdfColor(31, 41, 55)); // #1F2937
    final mutedGrayBrush = PdfSolidBrush(PdfColor(135, 140, 150));
    final footerBrush = PdfSolidBrush(PdfColor(95, 100, 110));
    final warmDividerPen = PdfPen(PdfColor(186, 138, 66), width: 0.75);
    final footnoteRulePen = PdfPen(PdfColor(168, 173, 182), width: 0.5);
    final imageBorderPen = PdfPen(PdfColor(220, 224, 230), width: 0.65);

    // Add initial page to read exact A5 client dimensions
    document.pages.add();
    final pageSize = document.pages[0].getClientSize();
    final pageWidth = pageSize.width;
    final pageHeight = pageSize.height;
    final contentWidth = pageWidth - leftMargin - rightMargin;
    final footerNumY = pageHeight - 30.0;

    // Reuse single loaded PdfTrueTypeFont instances across ALL pages.
    final bodyFontRegular = PdfTrueTypeFont(naskhBodyData, 10.2);
    final chapterHeadingBold = PdfTrueTypeFont(headingBoldData, 14.0);
    final page1TitleFont = PdfTrueTypeFont(headingBoldData, 16.0);
    final authorSubFont = PdfTrueTypeFont(naskhBodyData, 9.5);
    final headerFont = PdfTrueTypeFont(naskhBodyData, 7.8);
    final captionFontRtl =
        PdfTrueTypeFont(naskhBodyData, 8.5, style: PdfFontStyle.italic);
    final footnoteFontRtl = PdfTrueTypeFont(sansRegularData, 8.0);
    final footerFontRtl = PdfTrueTypeFont(sansRegularData, 9.0);

    final latinBodyFont = PdfTrueTypeFont(loraFontData, 10.2);
    final superscriptFont = PdfTrueTypeFont(loraFontData, 9.5);
    final latinChapterHeadingFont = PdfTrueTypeFont(playfairBoldData, 14.0);
    final romanHeadingFont = PdfTrueTypeFont(playfairBoldData, 16.0);
    final latinPage1TitleFont = PdfTrueTypeFont(playfairBoldData, 16.0);
    final latinAuthorSubFont = PdfTrueTypeFont(loraFontData, 9.5);
    final latinHeaderFont = PdfTrueTypeFont(loraFontData, 7.8);
    final captionFontLtr =
        PdfTrueTypeFont(loraFontData, 8.5, style: PdfFontStyle.italic);
    final footnoteFontLtr = PdfTrueTypeFont(loraFontData, 8.0);
    final footerFont = PdfTrueTypeFont(loraFontData, 9.0);

    // Clean book title for Title Page and interior running headers (NEVER emit generic 'ترجمه کتاب')
    String cleanBookTitle = cleanPdfText(
      layout.title
          .replaceAll(
            RegExp(r'\.(pdf|epub|docx?|txt|md|srt|vtt|cbz|cbr)$', caseSensitive: false),
            '',
          )
          .replaceAll(RegExp(r'\s*\(.*?\)\s*'), ' ')
          .replaceAll('_', ' '),
    ).trim();
    if (_junkReleaseRegex.hasMatch(cleanBookTitle) ||
        cleanBookTitle == 'ترجمه کتاب' ||
        cleanBookTitle == 'Translation') {
      cleanBookTitle = '';
    }
    String? promotedTitleNormalized;
    // If Page 1 starts with a translated Title block (e.g. "مسیحای آخر") while metadata title
    // is empty or English, promote the translated title cleanly and avoid printing it twice.
    if (effectiveRtl &&
        (cleanBookTitle.isEmpty || !_containsRtl(cleanBookTitle)) &&
        layout.pages.isNotEmpty) {
      final firstBlocks =
          layout.pages.first.elements.whereType<TextBlock>().take(6);
      for (final b in firstBlocks) {
        final rawT = b.text
            .replaceAll(_footnoteRegex, '')
            .replaceAll(_malformedFootnoteRegex, '')
            .replaceAll(_imagePlaceholderRegex, '')
            .trim();
        final t = sanitizePdfHeadingText(
          cleanPdfText(cleanExportText(rawT, isRtl: true)),
        );
        final words = t.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).length;
        if (b.label == DocItemLabel.title &&
            t.isNotEmpty &&
            t.length <= 90 &&
            words <= 12 &&
            _containsRtl(t) &&
            !RegExp(r'[.!?؟؛]').hasMatch(t)) {
          cleanBookTitle = t;
          promotedTitleNormalized = t.replaceAll(RegExp(r'\s+'), ' ').trim();
          break;
        }
      }
    }
    if (_containsRtl(cleanBookTitle)) {
      cleanBookTitle = sanitizePdfHeadingText(cleanBookTitle);
    }
    final bool hasRealTitle = cleanBookTitle.isNotEmpty &&
        cleanBookTitle != 'ترجمه کتاب' &&
        cleanBookTitle != 'Translation';

    final coverImg = layout.coverImage;
    var currentPage = document.pages[0];
    var graphics = currentPage.graphics;
    double yOffset = topMargin;

    // Collect all TextBlocks linearly for marker discovery and Google/local figure matching
    final flatBlocks = <TextBlock>[];
    for (final p in layout.pages) {
      for (final el in p.elements) {
        if (el is TextBlock && el.text.trim().isNotEmpty) {
          flatBlocks.add(el);
        }
      }
    }
    final markerKeysPresent = <int>{};
    for (final tb in flatBlocks) {
      for (final m in _imagePlaceholderRegex.allMatches(tb.text)) {
        final key = _parsePlaceholderKey(m.group(1));
        if (key != null) markerKeysPresent.add(key);
      }
    }

    // Resolve Cover & Inline Images (preferring LLM [[IMAGE_k]] placement, else figure-ref or anchor index).
    ExtractedImage? resolvedCover = (coverImg != null &&
            !ExtractedImage.isJunkImage(
              coverImg.name,
              coverImg.bytes.length,
              width: coverImg.width,
              height: coverImg.height,
            ))
        ? coverImg
        : null;
    final inlineByKey = <int, ExtractedImage>{};
    final inlineByAnchor = <int, List<ExtractedImage>>{};

    int? findBestAnchorForUnmarkedImage(ExtractedImage im, int fallbackAnchor) {
      final figNum = ExtractedImage.extractFigureNumber(im.caption) ??
          ExtractedImage.extractFigureNumber(im.name);
      if (figNum != null && flatBlocks.isNotEmpty) {
        int? bestIdx;
        int bestDist = 1 << 30;
        for (int bi = 0; bi < flatBlocks.length; bi++) {
          final bNum = ExtractedImage.extractFigureNumber(flatBlocks[bi].text);
          if (bNum == figNum) {
            final dist = (bi - fallbackAnchor).abs();
            if (dist < bestDist) {
              bestDist = dist;
              bestIdx = bi;
            }
          }
        }
        if (bestIdx != null) return bestIdx;
      }
      return fallbackAnchor;
    }

    if (layout.extractedImages.isNotEmpty) {
      for (int idx = 0; idx < layout.extractedImages.length; idx++) {
        final img = layout.extractedImages[idx];
        if (ExtractedImage.isJunkImage(
          img.name,
          img.bytes.length,
          width: img.width,
          height: img.height,
        )) {
          continue;
        }
        if (img.isCover) {
          resolvedCover ??= img;
          continue;
        }
        final key = img.numericId ?? idx;
        if (markerKeysPresent.contains(key)) {
          inlineByKey[key] = img;
        } else {
          final anchor = findBestAnchorForUnmarkedImage(img, img.afterBlockIndex) ??
              img.afterBlockIndex;
          inlineByAnchor.putIfAbsent(anchor, () => []).add(img);
        }
      }
    } else {
      // Fallback for callers that embedded ImageBlocks inside page.elements without extractedImages
      int scanTextIdx = 0;
      int fallbackKey = 0;
      for (int pi = 0; pi < layout.pages.length; pi++) {
        final p = layout.pages[pi];
        final hasPageTexts = p.elements.any(
          (e) => e is TextBlock && e.text.trim().isNotEmpty,
        );
        for (final el in p.elements) {
          if (el is TextBlock && el.text.trim().isNotEmpty) {
            scanTextIdx++;
          } else if (el is ImageBlock &&
              el.imageBytes.isNotEmpty &&
              !ExtractedImage.isJunkImage(
                el.altText,
                el.imageBytes.length,
                width: el.width.round(),
                height: el.height.round(),
              )) {
            final isCov = resolvedCover == null &&
                (el.selfRef == '#/cover' ||
                    el.altText.toLowerCase().contains('cover') ||
                    (pi == 0 && !hasPageTexts));
            if (isCov) {
              resolvedCover = ExtractedImage(
                bytes: el.imageBytes,
                isCover: true,
                afterBlockIndex: -1,
                mimeType: el.mimeType,
                name: el.altText,
                width: el.width.round(),
                height: el.height.round(),
                id: 'IMG_0',
                pageIndex: pi,
              );
            } else {
              final imgObj = ExtractedImage(
                bytes: el.imageBytes,
                isCover: false,
                afterBlockIndex: scanTextIdx - 1,
                mimeType: el.mimeType,
                name: el.altText,
                width: el.width.round(),
                height: el.height.round(),
                id: 'IMG_${fallbackKey++}',
                pageIndex: pi,
              );
              inlineByAnchor
                  .putIfAbsent(scanTextIdx - 1, () => [])
                  .add(imgObj);
            }
          }
        }
      }
    }

    final tokenWidthCache = <PdfFont, Map<String, double>>{};
    final fontSpaceWidthCache = <PdfFont, double>{};
    final fontLineHeightCache = <PdfFont, double>{};

    double singleLineHeightFor(PdfFont font) {
      return fontLineHeightCache.putIfAbsent(font, () {
        final s = font.measureString(
          'آزمونAg',
          format: PdfStringFormat(textDirection: PdfTextDirection.leftToRight),
        );
        return math.max(11.0, s.height);
      });
    }

    double spaceWidthFor(PdfFont font) {
      return fontSpaceWidthCache.putIfAbsent(font, () {
        final fmt = PdfStringFormat(textDirection: PdfTextDirection.leftToRight);
        final pair = font.measureString('ب ب', format: fmt).width;
        final single = font.measureString('ب', format: fmt).width;
        final diff = pair - 2.0 * single;
        return diff.clamp(1.8, 4.6);
      });
    }

    double measureAtomWidth(PdfFont font, String text, {required bool isLtr}) {
      final cacheKey = '${isLtr ? 'L' : 'R'}:$text';
      final map = tokenWidthCache.putIfAbsent(font, () => <String, double>{});
      return map.putIfAbsent(cacheKey, () {
        final m = font.measureString(
          text,
          format: PdfStringFormat(
            textDirection:
                isLtr ? PdfTextDirection.leftToRight : PdfTextDirection.rightToLeft,
          ),
        );
        return m.width;
      });
    }

    double measureLineSegmentsWidth(
      List<_PdfVisualSegment> segments,
      PdfFont font,
    ) {
      final sp = spaceWidthFor(font);
      double total = 0.0;
      for (final seg in segments) {
        if (seg.gapBefore) total += sp;
        final segText = seg.isLtr ? seg.atoms.join(' ') : seg.atoms.first;
        final segFont = seg.isSuperscript ? superscriptFont : font;
        total += measureAtomWidth(segFont, segText, isLtr: seg.isLtr);
      }
      return total;
    }

    List<String> wrapLinesForWidth(
      String text,
      PdfFont font,
      double maxWidth, {
      required bool rtlWrap,
    }) {
      final out = <String>[];
      for (final rawParaLine in text.split('\n')) {
        final words = rawParaLine
            .trim()
            .split(RegExp(r'\s+'))
            .where((w) => w.isNotEmpty)
            .expand((w) {
          final singleW = rtlWrap
              ? measureLineSegmentsWidth(_buildRtlVisualSegments(w), font)
              : font
                  .measureString(
                    w,
                    format: PdfStringFormat(
                      textDirection: PdfTextDirection.leftToRight,
                    ),
                  )
                  .width;
          if (singleW <= maxWidth - 2.0 || w.length <= 12) {
            return <String>[w];
          }
          final parts = <String>[];
          var curPart = '';
          for (final ch in w.split('')) {
            final cand = '$curPart$ch';
            final cw = font
                .measureString(
                  cand,
                  format: PdfStringFormat(
                    textDirection: rtlWrap
                        ? PdfTextDirection.rightToLeft
                        : PdfTextDirection.leftToRight,
                  ),
                )
                .width;
            if (curPart.isEmpty || cw <= maxWidth - 4.0) {
              curPart = cand;
            } else {
              parts.add(curPart);
              curPart = ch;
            }
          }
          if (curPart.isNotEmpty) parts.add(curPart);
          return parts;
        }).toList();
        if (words.isEmpty) continue;
        String current = '';
        for (final word in words) {
          final candidate = current.isEmpty ? word : '$current $word';
          final double width;
          if (rtlWrap) {
            final segs = _buildRtlVisualSegments(candidate);
            width = measureLineSegmentsWidth(segs, font);
          } else {
            width = font
                .measureString(
                  candidate,
                  format: PdfStringFormat(
                    textDirection: PdfTextDirection.leftToRight,
                  ),
                )
                .width;
          }
          if (current.isEmpty || width <= maxWidth - 1.5) {
            current = candidate;
          } else {
            out.add(current);
            current = word;
          }
        }
        if (current.isNotEmpty) {
          out.add(current);
        }
      }
      return out;
    }

    final pageFootnotes = <PdfPage, List<String>>{};

    double calcFootnotesReserveForList(List<String>? list) {
      if (list == null || list.isEmpty) return 0.0;
      double total = 10.0; // separator gap + 0.5pt line
      for (final fn in list) {
        final fnHasArabic = _containsRtl(fn);
        final fnFont = fnHasArabic ? footnoteFontRtl : footnoteFontLtr;
        final lines = wrapLinesForWidth(
          fn,
          fnFont,
          contentWidth,
          rtlWrap: fnHasArabic,
        );
        final lineCount = math.max(1, lines.length);
        total += lineCount * (singleLineHeightFor(fnFont) + 3.0) + 2.5;
      }
      return total + 4.0;
    }

    double calcFootnotesReserve(PdfPage page) =>
        calcFootnotesReserveForList(pageFootnotes[page]);

    double calcFootnotesReserveWithPending(PdfPage page, List<String> additions) {
      if (additions.isEmpty) return calcFootnotesReserve(page);
      final combined = <String>[...?pageFootnotes[page], ...additions];
      return calcFootnotesReserveForList(combined);
    }

    double currentEffectiveBottom() =>
        pageHeight - bottomMargin - calcFootnotesReserve(currentPage);

    bool drawAnchoredImageSafely(
      Uint8List imgBytes, {
      required bool isCoverPage,
      String caption = '',
    }) {
      try {
        final pdfImg = PdfBitmap(imgBytes);
        final naturalW = pdfImg.width.toDouble();
        final naturalH = pdfImg.height.toDouble();
        if (naturalW <= 0 || naturalH <= 0) return false;

        if (isCoverPage) {
          const double coverPad = 14.0;
          final maxW = pageWidth - coverPad * 2;
          final maxH = pageHeight - coverPad * 2;
          final scale = math.min(maxW / naturalW, maxH / naturalH);
          final drawW = naturalW * scale;
          final drawH = naturalH * scale;
          final drawX = (pageWidth - drawW) / 2.0;
          final drawY = (pageHeight - drawH) / 2.0;
          graphics.drawImage(pdfImg, Rect.fromLTWH(drawX, drawY, drawW, drawH));
          return true;
        }

        final availH = pageHeight - topMargin - bottomMargin;
        final maxW = contentWidth * 0.94;
        final maxH = availH * 0.68;
        final maxScale = math.min(maxW / naturalW, maxH / naturalH);
        final scale = (naturalW > maxW || naturalH > maxH)
            ? maxScale
            : math.min(maxScale, 1.0);
        final drawW = naturalW * scale;
        final drawH = naturalH * scale;

        String cleanCaption = cleanPdfText(caption.trim());
        if (effectiveRtl && _containsRtl(cleanCaption)) {
          cleanCaption = cleanPdfText(polishPersianTypography(cleanCaption));
        }
        double captionH = 0.0;
        PdfFont? capFont;
        PdfStringFormat? capFmt;
        if (cleanCaption.isNotEmpty) {
          final capRtl = _containsRtl(cleanCaption);
          capFont = capRtl ? captionFontRtl : captionFontLtr;
          capFmt = PdfStringFormat(
            alignment: PdfTextAlignment.center,
            textDirection: capRtl
                ? PdfTextDirection.rightToLeft
                : PdfTextDirection.leftToRight,
            wordWrap: PdfWordWrapType.word,
          );
          final capSize = capFont.measureString(
            cleanCaption,
            layoutArea: Size(contentWidth, 80),
            format: capFmt,
          );
          captionH = capSize.height + 6.0;
        }

        if (currentEffectiveBottom() - yOffset < drawH + captionH + 14.0) {
          currentPage = document.pages.add();
          graphics = currentPage.graphics;
          yOffset = topMargin;
        }
        final drawX = leftMargin + (contentWidth - drawW) / 2.0;
        yOffset += 5.0;

        // Soft rounded border & crisp clipping around inline illustrations
        const double radius = 6.0;
        const double d = radius * 2;
        final imgRect = Rect.fromLTWH(drawX, yOffset, drawW, drawH);
        final clipPath = PdfPath()
          ..addArc(Rect.fromLTWH(imgRect.left, imgRect.top, d, d), 180, 90)
          ..addArc(
              Rect.fromLTWH(imgRect.right - d, imgRect.top, d, d), 270, 90)
          ..addArc(
              Rect.fromLTWH(imgRect.right - d, imgRect.bottom - d, d, d), 0, 90)
          ..addArc(
              Rect.fromLTWH(imgRect.left, imgRect.bottom - d, d, d), 90, 90)
          ..closeFigure();
        graphics.save();
        graphics.setClip(path: clipPath);
        graphics.drawImage(pdfImg, imgRect);
        graphics.restore();
        graphics.drawPath(clipPath, pen: imageBorderPen);

        yOffset += drawH + 6.0;
        if (cleanCaption.isNotEmpty && capFont != null && capFmt != null) {
          graphics.drawString(
            cleanCaption,
            capFont,
            brush: footerBrush,
            bounds: Rect.fromLTWH(leftMargin, yOffset, contentWidth, captionH),
            format: capFmt,
          );
          yOffset += captionH;
        } else {
          yOffset += 5.0;
        }
        return true;
      } catch (e) {
        dev.log('Corrupt/unsupported image skipped during PDF export: $e');
        return false;
      }
    }

    // 1. Cover Page (Page 1): dedicated spotless cover image, then start Title & Story on Page 2
    bool hasCoverPage = false;
    if (resolvedCover != null &&
        drawAnchoredImageSafely(resolvedCover.bytes, isCoverPage: true)) {
      hasCoverPage = true;
      currentPage = document.pages.add();
      graphics = currentPage.graphics;
      yOffset = topMargin;
    }

    // 2. Optional AI foreword page
    bool hasForeword = false;
    if (aiForeword != null && aiForeword.trim().isNotEmpty) {
      hasForeword = true;
      final forewordRtl = _containsRtl(aiForeword);
      final fTitle = forewordRtl ? 'پیشگفتار' : 'Foreword';
      graphics.drawString(
        fTitle,
        forewordRtl ? chapterHeadingBold : latinChapterHeadingFont,
        brush: darkInkBrush,
        bounds: Rect.fromLTWH(leftMargin, yOffset, contentWidth, 26),
        format: PdfStringFormat(
          textDirection: forewordRtl ? PdfTextDirection.rightToLeft : PdfTextDirection.leftToRight,
          alignment: PdfTextAlignment.center,
        ),
      );
      yOffset += 28.0;
      PdfTextElement(
        text: cleanPdfText(aiForeword.trim()),
        font: forewordRtl ? bodyFontRegular : latinBodyFont,
        brush: darkInkBrush,
        format: PdfStringFormat(
          lineSpacing: bodyLineSpacing,
          alignment: PdfTextAlignment.justify,
          textDirection: forewordRtl ? PdfTextDirection.rightToLeft : PdfTextDirection.leftToRight,
          wordWrap: PdfWordWrapType.word,
        ),
      ).draw(
        page: currentPage,
        bounds: Rect.fromLTWH(leftMargin, yOffset, contentWidth, pageHeight - bottomMargin - yOffset),
        format: PdfLayoutFormat(
          layoutType: PdfLayoutType.paginate,
          breakType: PdfLayoutBreakType.fitPage,
          paginateBounds: Rect.fromLTWH(
            leftMargin,
            topMargin,
            contentWidth,
            pageHeight - topMargin - bottomMargin,
          ),
        ),
      );
      currentPage = document.pages.add();
      graphics = currentPage.graphics;
      yOffset = topMargin;
    }

    // 3. Minimalist centered Title + Author + ONE thin divider on Title Page (only when real metadata exists)
    final String cleanAuthor = cleanPdfText(
      effectiveRtl && _containsRtl(layout.author)
          ? polishPersianTypography(layout.author)
          : layout.author,
    ).trim();
    final bool hasCleanAuthor =
        cleanAuthor.isNotEmpty && !_junkReleaseRegex.hasMatch(cleanAuthor);
    final String? cleanAuthorNormalized = hasCleanAuthor
        ? cleanAuthor.replaceAll(RegExp(r'\s+'), ' ').trim()
        : null;

    if (hasRealTitle || hasCleanAuthor) {
      if (hasRealTitle) {
        final titleRtl = _containsRtl(cleanBookTitle);
        final tFont = titleRtl ? page1TitleFont : latinPage1TitleFont;
        final tFormat = PdfStringFormat(
          alignment: PdfTextAlignment.center,
          textDirection:
              titleRtl ? PdfTextDirection.rightToLeft : PdfTextDirection.leftToRight,
          wordWrap: PdfWordWrapType.word,
        );
        final measuredTitle = tFont.measureString(
          cleanBookTitle,
          layoutArea: Size(contentWidth, 160),
          format: tFormat,
        );
        final titleH = math.max(24.0, measuredTitle.height + 6.0);
        graphics.drawString(
          cleanBookTitle,
          tFont,
          brush: darkInkBrush,
          bounds: Rect.fromLTWH(leftMargin, yOffset, contentWidth, titleH),
          format: tFormat,
        );
        yOffset += titleH + 2.0;
      }

      if (hasCleanAuthor) {
        final aRtl = _containsRtl(cleanAuthor);
        final aFont = aRtl ? authorSubFont : latinAuthorSubFont;
        final aFmt = PdfStringFormat(
          alignment: PdfTextAlignment.center,
          textDirection:
              aRtl ? PdfTextDirection.rightToLeft : PdfTextDirection.leftToRight,
          wordWrap: PdfWordWrapType.word,
        );
        final measuredAuthor = aFont.measureString(
          cleanAuthor,
          layoutArea: Size(contentWidth, 60),
          format: aFmt,
        );
        final authorH = math.max(16.0, measuredAuthor.height + 4.0);
        graphics.drawString(
          cleanAuthor,
          aFont,
          brush: footerBrush,
          bounds: Rect.fromLTWH(leftMargin, yOffset, contentWidth, authorH),
          format: aFmt,
        );
        yOffset += authorH + 4.0;
      }

      yOffset += 4.0;
      graphics.drawLine(
        PdfPen(PdfColor(209, 213, 219), width: 0.7),
        Offset(leftMargin, yOffset),
        Offset(pageWidth - rightMargin, yOffset),
      );
      yOffset += 18.0;
    }

    int totalInputBlocks = 0;
    int totalRenderedBlocks = 0;
    int globalBlockIndex = 0;
    int renderedChapterCount = 0;
    int pdfFootnoteCounter = 1;
    bool storyStarted = false;
    final chapterOpeningPageIndices = <int>{};
    final placedMarkerKeys = <int>{};
    final recentRenderedParagraphs = <String>[
      if (hasRealTitle) cleanBookTitle.replaceAll(RegExp(r'\s+'), ' ').trim(),
    ];

    void paintRtlOrMixedLineAt({
      required PdfGraphics targetGraphics,
      required String lineText,
      required double atY,
      required PdfFont font,
      required PdfBrush brush,
      required bool justified,
      required bool centered,
    }) {
      final double lineH = singleLineHeightFor(font);
      final bool hasSpecialInlineSpan = RegExp(
        r'[A-Za-z\u00B2\u00B3\u00B9\u2070\u2074-\u2079]',
      ).hasMatch(lineText);
      if (!justified && !hasSpecialInlineSpan) {
        targetGraphics.drawString(
          lineText,
          font,
          brush: brush,
          bounds: Rect.fromLTWH(leftMargin, atY, contentWidth, lineH + 4.0),
          format: PdfStringFormat(
            alignment: centered ? PdfTextAlignment.center : PdfTextAlignment.right,
            textDirection: PdfTextDirection.rightToLeft,
          ),
        );
        return;
      }

      final segments = _buildRtlVisualSegments(lineText);
      if (segments.isEmpty) return;

      final double sp = spaceWidthFor(font);
      int gapCount = 0;
      double glyphsWidth = 0.0;
      final segWidths = <double>[];
      final segTexts = <String>[];
      final segFonts = <PdfFont>[];
      for (final seg in segments) {
        if (seg.gapBefore) gapCount++;
        final segText = seg.isLtr ? seg.atoms.join(' ') : seg.atoms.first;
        final segFont = seg.isSuperscript ? superscriptFont : font;
        final w = measureAtomWidth(segFont, segText, isLtr: seg.isLtr);
        segTexts.add(segText);
        segWidths.add(w);
        segFonts.add(segFont);
        glyphsWidth += w;
      }

      final double naturalWidth = glyphsWidth + gapCount * sp;
      double effectiveGap = sp;
      if (justified && gapCount >= 1 && naturalWidth >= contentWidth * 0.56) {
        final computedGap = math.max(sp * 0.7, (contentWidth - glyphsWidth) / gapCount);
        if (computedGap <= lineH * 1.65) {
          effectiveGap = computedGap;
        }
      }

      final double totalDrawWidth = glyphsWidth + gapCount * effectiveGap;
      double cursorRight = centered
          ? leftMargin + (contentWidth + math.min(contentWidth, totalDrawWidth)) / 2.0
          : (leftMargin + contentWidth);

      for (int si = 0; si < segments.length; si++) {
        final seg = segments[si];
        final w = segWidths[si];
        final segText = segTexts[si];
        final segFont = segFonts[si];
        if (seg.gapBefore) {
          cursorRight -= effectiveGap;
        }
        if (!seg.isLtr) {
          targetGraphics.drawString(
            segText,
            segFont,
            brush: brush,
            bounds: Rect.fromLTWH(
              cursorRight - w - 3.0,
              atY,
              w + 3.0,
              lineH + 4.0,
            ),
            format: PdfStringFormat(
              alignment: PdfTextAlignment.right,
              textDirection: PdfTextDirection.rightToLeft,
            ),
          );
        } else {
          // Cohesive embedded English/Latin or superscript run inside its exact RTL slot
          final double drawY = seg.isSuperscript ? math.max(0.0, atY - 0.5) : atY;
          targetGraphics.drawString(
            segText,
            segFont,
            brush: seg.isSuperscript ? footerBrush : brush,
            bounds: Rect.fromLTWH(
              cursorRight - w,
              drawY,
              w + 3.0,
              lineH + 4.0,
            ),
            format: PdfStringFormat(
              alignment: PdfTextAlignment.left,
              textDirection: PdfTextDirection.leftToRight,
            ),
          );
        }
        cursorRight -= w;
      }
    }

    void drawSingleRtlOrMixedLine(
      String lineText, {
      required PdfFont font,
      required PdfBrush brush,
      required bool justified,
      required bool centered,
      List<String> pendingLineFootnotes = const [],
    }) {
      final double lineH = singleLineHeightFor(font);
      final double lineAdvance = lineH + bodyLineSpacing;
      final double projectedBottom = pageHeight -
          bottomMargin -
          calcFootnotesReserveWithPending(currentPage, pendingLineFootnotes);
      if (projectedBottom - yOffset < lineH + 2.0) {
        currentPage = document.pages.add();
        graphics = currentPage.graphics;
        yOffset = topMargin;
      }

      paintRtlOrMixedLineAt(
        targetGraphics: graphics,
        lineText: lineText,
        atY: yOffset,
        font: font,
        brush: brush,
        justified: justified,
        centered: centered,
      );

      yOffset += lineAdvance;
      if (pendingLineFootnotes.isNotEmpty) {
        pageFootnotes
            .putIfAbsent(currentPage, () => [])
            .addAll(pendingLineFootnotes);
      }
    }

    final Rect pageContentBounds = Rect.fromLTWH(
      leftMargin,
      topMargin,
      contentWidth,
      pageHeight - topMargin - bottomMargin,
    );

    bool drawProseOrHeadingSegment(
      String segmentRaw, {
      required DocItemLabel elLabel,
      required int pageIdx,
    }) {
      final fnExtract = _extractFootnotes(
        segmentRaw,
        startingIndex: pdfFootnoteCounter,
        inlineMarkerBuilder: toSuperscriptDigits,
      );
      pdfFootnoteCounter += fnExtract.notes.length;
      final pendingNotes = <({String sup, String formattedNote})>[
        for (final n in fnExtract.notes)
          () {
            var noteBody = cleanExportText(
              n.note,
              isRtl: effectiveRtl || _containsRtl(n.note),
            );
            noteBody = cleanPdfText(noteBody);
            final labelStr = effectiveRtl
                ? formatPdfPageNumber(n.index, rtl: true)
                : '${n.index}';
            return (
              sup: toSuperscriptDigits(n.index),
              formattedNote: '$labelStr. $noteBody',
            );
          }(),
      ];

      List<String> takeNotesForLine(String line, {bool flushAllRemaining = false}) {
        if (pendingNotes.isEmpty) return const [];
        if (flushAllRemaining) {
          final all = pendingNotes.map((e) => e.formattedNote).toList();
          pendingNotes.clear();
          return all;
        }
        final matchedSups =
            _superscriptRunRegex.allMatches(line).map((m) => m.group(0)!).toSet();
        if (matchedSups.isEmpty) return const [];
        final picked = <String>[];
        pendingNotes.removeWhere((item) {
          if (matchedSups.contains(item.sup)) {
            picked.add(item.formattedNote);
            return true;
          }
          return false;
        });
        return picked;
      }

      String displayText = fnExtract.body
          .replaceAll(_imagePlaceholderRegex, '')
          .replaceAllMapped(_markdownHeaderRegex, (m) => m[1] ?? '')
          .replaceAllMapped(_markdownBoldRegex, (m) => m[1] ?? '')
          .replaceAllMapped(_markdownItalicRegex, (m) => m[1] ?? '')
          .replaceAll('\r', '')
          .trim();

      displayText = displayText.replaceAllMapped(
        RegExp(r'\b([B-HJ-Z])\s+([a-z]{1,})\b'),
        (m) => '${m[1]}${m[2]}',
      );
      displayText = displayText.replaceAllMapped(
        RegExp(r'\b([A-Z]{2,})\s+s\b'),
        (m) => '${m[1]}s',
      );
      displayText = cleanExportText(
        displayText,
        isRtl: effectiveRtl || _containsRtl(displayText),
      );
      displayText = cleanPdfText(displayText).replaceAllMapped(
        RegExp(r'[ \t]+([\u00B2\u00B3\u00B9\u2070\u2074-\u2079]+)'),
        (m) => m.group(1)!,
      );

      if (displayText.isEmpty ||
          _junkReleaseRegex.hasMatch(displayText) ||
          _punctuationOnlyRegex.hasMatch(displayText)) {
        if (pendingNotes.isNotEmpty) {
          pageFootnotes
              .putIfAbsent(currentPage, () => [])
              .addAll(pendingNotes.map((e) => e.formattedNote));
          pendingNotes.clear();
        }
        return false;
      }

      final subParagraphs = splitDialogueParagraphs(displayText);
      if (subParagraphs.isEmpty) return false;

      final bool isSingleLineRoman =
          subParagraphs.length == 1 && isRomanNumeralHeading(subParagraphs.first);
      final bool useChapterHeadingStyle = subParagraphs.length == 1 &&
          isUniversalSectionHeading(subParagraphs.first, label: elLabel);

      bool drewAnyForSegment = false;
      for (int spIdx = 0; spIdx < subParagraphs.length; spIdx++) {
        final bool isFinalSubPara = spIdx == subParagraphs.length - 1;
        var subPara = cleanPdfText(subParagraphs[spIdx]).trim();
        if (subPara.isEmpty) continue;
        if (subPara == 'ترجمه کتاب' || subPara == 'Translation') {
          continue;
        }
        final normSub = subPara.replaceAll(RegExp(r'\s+'), ' ').trim();
        if (promotedTitleNormalized != null && normSub == promotedTitleNormalized) {
          promotedTitleNormalized = null;
          continue;
        }
        if (cleanAuthorNormalized != null &&
            pageIdx == 0 &&
            !storyStarted &&
            normSub == cleanAuthorNormalized) {
          continue;
        }
        if (!useChapterHeadingStyle &&
            _isRecentDuplicate(subPara, recentRenderedParagraphs)) {
          continue;
        }

        final bool hasRtlChars = _containsRtl(subPara);
        final bool blockIsRtl = effectiveRtl || hasRtlChars;
        final bool isShortMetadata = pageIdx == 0 &&
            !storyStarted &&
            renderedChapterCount == 0 &&
            !useChapterHeadingStyle &&
            (elLabel == DocItemLabel.title ||
                elLabel == DocItemLabel.subtitle ||
                (subParagraphs.length == 1 &&
                    subPara.length <= 85 &&
                    !RegExp(r'[.؟!…]\s*$').hasMatch(subPara)));

        if (useChapterHeadingStyle ||
            (isShortMetadata &&
                (elLabel == DocItemLabel.title ||
                    elLabel == DocItemLabel.subtitle))) {
          subPara = sanitizePdfHeadingText(subPara);
          if (subPara.isEmpty) continue;
        }

        final PdfFont blockFont = isSingleLineRoman
            ? romanHeadingFont
            : (hasRtlChars
                ? (useChapterHeadingStyle
                    ? chapterHeadingBold
                    : (elLabel == DocItemLabel.title
                        ? page1TitleFont
                        : (elLabel == DocItemLabel.subtitle
                            ? authorSubFont
                            : bodyFontRegular)))
                : (useChapterHeadingStyle
                    ? latinChapterHeadingFont
                    : (elLabel == DocItemLabel.title
                        ? latinPage1TitleFont
                        : (elLabel == DocItemLabel.subtitle
                            ? latinAuthorSubFont
                            : latinBodyFont))));

        if (useChapterHeadingStyle) {
          storyStarted = true;
          final hFmt = PdfStringFormat(
            alignment: PdfTextAlignment.center,
            textDirection: hasRtlChars
                ? PdfTextDirection.rightToLeft
                : PdfTextDirection.leftToRight,
            lineSpacing: 4.0,
            wordWrap: PdfWordWrapType.word,
          );
          final hSize = blockFont.measureString(
            subPara,
            layoutArea: Size(contentWidth, 120),
            format: hFmt,
          );
          final drawH = math.max(22.0, hSize.height + 4.0);

          if (renderedChapterCount > 0) {
            // Endymion style: Page Break only (NO empty blank separator page between chapters)
            if (yOffset > topMargin + 4.0) {
              currentPage = document.pages.add();
              graphics = currentPage.graphics;
            }
            chapterOpeningPageIndices.add(document.pages.count - 1);
            // Drop chapter heading 23% down the new opening page
            yOffset = math.max(topMargin, pageHeight * 0.23);
          } else {
            // keepWithNext: never leave Chapter 1 stranded near bottom without space for prose below
            if (yOffset <= topMargin + 4.0) {
              chapterOpeningPageIndices.add(document.pages.count - 1);
              yOffset = math.max(topMargin, pageHeight * 0.23);
            } else if (currentEffectiveBottom() - yOffset < drawH + 88.0) {
              currentPage = document.pages.add();
              graphics = currentPage.graphics;
              chapterOpeningPageIndices.add(document.pages.count - 1);
              yOffset = math.max(topMargin, pageHeight * 0.23);
            } else {
              yOffset += 14.0;
            }
          }

          final headingNotes = takeNotesForLine(subPara, flushAllRemaining: true);
          if (hasRtlChars &&
              RegExp(r'[A-Za-z\u00B2\u00B3\u00B9\u2070\u2074-\u2079]').hasMatch(subPara)) {
            final savedY = yOffset;
            drawSingleRtlOrMixedLine(
              subPara,
              font: blockFont,
              brush: darkInkBrush,
              justified: false,
              centered: true,
              pendingLineFootnotes: headingNotes,
            );
            yOffset = math.max(yOffset - bodyLineSpacing, savedY + drawH) + 6.0;
          } else {
            graphics.drawString(
              subPara,
              blockFont,
              brush: darkInkBrush,
              bounds: Rect.fromLTWH(leftMargin, yOffset, contentWidth, drawH),
              format: hFmt,
            );
            yOffset += drawH + 6.0;
            if (headingNotes.isNotEmpty) {
              pageFootnotes
                  .putIfAbsent(currentPage, () => [])
                  .addAll(headingNotes);
            }
          }
          final sepW = isSingleLineRoman
              ? math.min(96.0, contentWidth * 0.30)
              : math.min(136.0, contentWidth * 0.44);
          final sepStart = leftMargin + (contentWidth - sepW) / 2.0;
          graphics.drawLine(
            warmDividerPen,
            Offset(sepStart, yOffset),
            Offset(sepStart + sepW, yOffset),
          );
          yOffset += 18.0;
          renderedChapterCount++;
          drewAnyForSegment = true;
          continue;
        }

        if (isShortMetadata) {
          final metaBrush =
              elLabel == DocItemLabel.title ? darkInkBrush : footerBrush;
          final metaLines = wrapLinesForWidth(
            subPara,
            blockFont,
            contentWidth,
            rtlWrap: hasRtlChars,
          );
          if (metaLines.isNotEmpty) {
            final double estH =
                metaLines.length * (singleLineHeightFor(blockFont) + 4.0);
            if (currentEffectiveBottom() - yOffset < math.min(estH, 48.0)) {
              currentPage = document.pages.add();
              graphics = currentPage.graphics;
              yOffset = topMargin;
            }
            for (int mi = 0; mi < metaLines.length; mi++) {
              final line = metaLines[mi];
              final lineNotes = takeNotesForLine(
                line,
                flushAllRemaining: isFinalSubPara && mi == metaLines.length - 1,
              );
              if (hasRtlChars) {
                drawSingleRtlOrMixedLine(
                  line,
                  font: blockFont,
                  brush: metaBrush,
                  justified: false,
                  centered: true,
                  pendingLineFootnotes: lineNotes,
                );
              } else {
                final lineH = singleLineHeightFor(blockFont);
                final projBot = pageHeight -
                    bottomMargin -
                    calcFootnotesReserveWithPending(currentPage, lineNotes);
                if (projBot - yOffset < lineH + 2.0) {
                  currentPage = document.pages.add();
                  graphics = currentPage.graphics;
                  yOffset = topMargin;
                }
                graphics.drawString(
                  line,
                  blockFont,
                  brush: metaBrush,
                  bounds: Rect.fromLTWH(
                    leftMargin,
                    yOffset,
                    contentWidth,
                    lineH + 4.0,
                  ),
                  format: PdfStringFormat(
                    alignment: PdfTextAlignment.center,
                    textDirection: PdfTextDirection.leftToRight,
                  ),
                );
                yOffset += lineH + bodyLineSpacing;
                if (lineNotes.isNotEmpty) {
                  pageFootnotes
                      .putIfAbsent(currentPage, () => [])
                      .addAll(lineNotes);
                }
              }
            }
            yOffset += 4.0;
            drewAnyForSegment = true;
            _recordRecentBlock(subPara, recentRenderedParagraphs);
            continue;
          }
        }

        storyStarted = true;
        final bool isListItem = elLabel == DocItemLabel.listItem ||
            RegExp(r'^(?:[-•▪◦–—]|(?:\d{1,3}|[۰-۹]{1,3})[.\)ـ\-])\s+')
                .hasMatch(subPara);

        if (blockIsRtl) {
          if (hasRtlChars) {
            final visualLines = wrapLinesForWidth(
              subPara,
              blockFont,
              contentWidth,
              rtlWrap: true,
            );
            if (visualLines.isNotEmpty) {
              final bool canJustify = visualLines.length >= 2 && !isListItem;
              for (int li = 0; li < visualLines.length; li++) {
                final bool isLastVisualLine = li == visualLines.length - 1;
                final lineNotes = takeNotesForLine(
                  visualLines[li],
                  flushAllRemaining: isFinalSubPara && isLastVisualLine,
                );
                drawSingleRtlOrMixedLine(
                  visualLines[li],
                  font: blockFont,
                  brush: darkInkBrush,
                  justified: canJustify && !isLastVisualLine,
                  centered: false,
                  pendingLineFootnotes: lineNotes,
                );
              }
              yOffset += math.max(0.0, paragraphSpacing - bodyLineSpacing);
              drewAnyForSegment = true;
              _recordRecentBlock(subPara, recentRenderedParagraphs);
            }
          } else {
            // Standalone pure-Latin/English block inside an RTL book: keep English order LTR
            // and align cleanly on the RIGHT margin so it never drifts to the left margin.
            final latinLines = wrapLinesForWidth(
              subPara,
              blockFont,
              contentWidth,
              rtlWrap: false,
            );
            final double lineH = singleLineHeightFor(blockFont);
            for (int li = 0; li < latinLines.length; li++) {
              final line = latinLines[li];
              final lineNotes = takeNotesForLine(
                line,
                flushAllRemaining: isFinalSubPara && li == latinLines.length - 1,
              );
              final projBot = pageHeight -
                  bottomMargin -
                  calcFootnotesReserveWithPending(currentPage, lineNotes);
              if (projBot - yOffset < lineH + 2.0) {
                currentPage = document.pages.add();
                graphics = currentPage.graphics;
                yOffset = topMargin;
              }
              graphics.drawString(
                line,
                blockFont,
                brush: darkInkBrush,
                bounds: Rect.fromLTWH(
                  leftMargin,
                  yOffset,
                  contentWidth,
                  lineH + 4.0,
                ),
                format: PdfStringFormat(
                  alignment: PdfTextAlignment.right,
                  textDirection: PdfTextDirection.leftToRight,
                ),
              );
              yOffset += lineH + bodyLineSpacing;
              if (lineNotes.isNotEmpty) {
                pageFootnotes
                    .putIfAbsent(currentPage, () => [])
                    .addAll(lineNotes);
              }
            }
            if (latinLines.isNotEmpty) {
              yOffset += math.max(0.0, paragraphSpacing - bodyLineSpacing);
              drewAnyForSegment = true;
              _recordRecentBlock(subPara, recentRenderedParagraphs);
            }
          }
          continue;
        }

        final bool useJustify = !isListItem &&
            (wrapLinesForWidth(
                  subPara,
                  blockFont,
                  contentWidth,
                  rtlWrap: false,
                ).length >=
                2);
        final PdfTextAlignment proseAlign =
            useJustify ? PdfTextAlignment.justify : PdfTextAlignment.left;

        final textFormat = PdfStringFormat(
          alignment: proseAlign,
          textDirection: PdfTextDirection.leftToRight,
          lineSpacing: bodyLineSpacing,
          paragraphIndent: 0.0,
          wordWrap: PdfWordWrapType.word,
        );

        PdfLayoutResult? drawChunk(String chunkText) {
          final availY = currentEffectiveBottom() - yOffset;
          if (availY < 24.0) {
            currentPage = document.pages.add();
            graphics = currentPage.graphics;
            yOffset = topMargin;
          }
          final textEl = PdfTextElement(
            text: chunkText,
            font: blockFont,
            brush: darkInkBrush,
            format: textFormat,
          );
          var res = textEl.draw(
            page: currentPage,
            bounds: Rect.fromLTWH(
              leftMargin,
              yOffset,
              contentWidth,
              math.max(22.0, currentEffectiveBottom() - yOffset),
            ),
            format: PdfLayoutFormat(
              layoutType: PdfLayoutType.paginate,
              breakType: PdfLayoutBreakType.fitPage,
              paginateBounds: pageContentBounds,
            ),
          );
          if (res == null) {
            currentPage = document.pages.add();
            graphics = currentPage.graphics;
            yOffset = topMargin;
            res = textEl.draw(
              page: currentPage,
              bounds: Rect.fromLTWH(
                leftMargin,
                yOffset,
                contentWidth,
                pageHeight - bottomMargin - yOffset,
              ),
              format: PdfLayoutFormat(
                layoutType: PdfLayoutType.paginate,
                breakType: PdfLayoutBreakType.fitPage,
                paginateBounds: pageContentBounds,
              ),
            );
          }
          if (res != null) {
            currentPage = res.page;
            graphics = currentPage.graphics;
            yOffset = res.bounds.bottom + paragraphSpacing;
          }
          return res;
        }

        if (currentEffectiveBottom() - yOffset < 28.0) {
          currentPage = document.pages.add();
          graphics = currentPage.graphics;
          yOffset = topMargin;
        }

        final primaryResult = drawChunk(subPara);
        if (primaryResult != null) {
          drewAnyForSegment = true;
          _recordRecentBlock(subPara, recentRenderedParagraphs);
        } else {
          final safeChunks = _splitLongParagraphForPdf(subPara, 900);
          bool drewSub = false;
          for (final subChunk in safeChunks) {
            if (drawChunk(subChunk) != null) {
              drewSub = true;
            }
          }
          if (drewSub) {
            drewAnyForSegment = true;
            _recordRecentBlock(subPara, recentRenderedParagraphs);
          }
        }
      }
      if (pendingNotes.isNotEmpty) {
        for (final rem in pendingNotes) {
          pageFootnotes
              .putIfAbsent(currentPage, () => [])
              .add(rem.formattedNote);
          if (yOffset > currentEffectiveBottom() - 2.0) {
            pageFootnotes[currentPage]!.removeLast();
            currentPage = document.pages.add();
            graphics = currentPage.graphics;
            yOffset = topMargin;
            pageFootnotes
                .putIfAbsent(currentPage, () => [])
                .add(rem.formattedNote);
          }
        }
        pendingNotes.clear();
      }
      return drewAnyForSegment;
    }

    // Draw any pre-story non-cover inline images anchored before block 0
    final preStoryKeys = inlineByAnchor.keys.where((k) => k < 0).toList()..sort();
    for (final k in preStoryKeys) {
      for (final preImg in inlineByAnchor[k]!) {
        drawAnchoredImageSafely(
          preImg.bytes,
          isCoverPage: false,
          caption: preImg.caption,
        );
      }
    }

    // 4. Strictly iterate pages 0..N-1 and TextBlocks 0..M-1 in exact top-to-bottom reading order,
    // placing [[IMAGE_k]] markers inline where referenced or falling back to source anchors.
    for (int pageIdx = 0; pageIdx < layout.pages.length; pageIdx++) {
      onProgress?.call(pageIdx + 1, layout.pages.length);
      if (pageIdx > 0) {
        await Future<void>.delayed(Duration.zero);
      }
      final page = layout.pages[pageIdx];

      for (final el in page.elements) {
        if (el is! TextBlock) continue;
        final currentBlockIndex = globalBlockIndex;
        final anchoredAfterThis = inlineByAnchor[currentBlockIndex];
        globalBlockIndex++;

        final rawText = el.text;
        if (rawText.trim().isNotEmpty) {
          final cleanedCheck = cleanPdfText(
            _stripImagePlaceholders(
              rawText
                  .replaceAll(_footnoteRegex, '')
                  .replaceAll(_malformedFootnoteRegex, ''),
            ),
          ).trim();
          final hasMarkers = _imagePlaceholderRegex.hasMatch(rawText);
          final hasFootnotesOnly =
              cleanedCheck.isEmpty && !hasMarkers && _footnoteRegex.hasMatch(rawText);
          if (hasFootnotesOnly) {
            final standaloneFn = _extractFootnotes(
              rawText,
              startingIndex: pdfFootnoteCounter,
            );
            pdfFootnoteCounter += standaloneFn.notes.length;
            for (final n in standaloneFn.notes) {
              var noteBody = cleanExportText(
                n.note,
                isRtl: effectiveRtl || _containsRtl(n.note),
              );
              noteBody = cleanPdfText(noteBody);
              final labelStr = effectiveRtl
                  ? formatPdfPageNumber(n.index, rtl: true)
                  : '${n.index}';
              final formatted = '$labelStr. $noteBody';
              pageFootnotes.putIfAbsent(currentPage, () => []).add(formatted);
              if (yOffset > currentEffectiveBottom() - 2.0) {
                pageFootnotes[currentPage]!.removeLast();
                currentPage = document.pages.add();
                graphics = currentPage.graphics;
                yOffset = topMargin;
                pageFootnotes.putIfAbsent(currentPage, () => []).add(formatted);
              }
            }
          } else if (cleanedCheck.isNotEmpty || hasMarkers) {
            if (cleanedCheck.isNotEmpty &&
                !_junkReleaseRegex.hasMatch(cleanedCheck) &&
                !_punctuationOnlyRegex.hasMatch(cleanedCheck)) {
              totalInputBlocks++;
            }

            bool blockDrew = false;
            if (!hasMarkers) {
              blockDrew = drawProseOrHeadingSegment(
                rawText,
                elLabel: el.label,
                pageIdx: pageIdx,
              );
            } else {
              int cursor = 0;
              for (final m in _imagePlaceholderRegex.allMatches(rawText)) {
                final before = rawText.substring(cursor, m.start);
                if (before.trim().isNotEmpty) {
                  if (drawProseOrHeadingSegment(
                    before,
                    elLabel: el.label,
                    pageIdx: pageIdx,
                  )) {
                    blockDrew = true;
                  }
                }
                final imgKey = _parsePlaceholderKey(m.group(1));
                final matchedImg =
                    imgKey != null ? inlineByKey[imgKey] : null;
                if (matchedImg != null && !placedMarkerKeys.contains(imgKey)) {
                  placedMarkerKeys.add(imgKey!);
                  drawAnchoredImageSafely(
                    matchedImg.bytes,
                    isCoverPage: false,
                    caption: matchedImg.caption,
                  );
                }
                cursor = m.end;
              }
              final tail = rawText.substring(cursor);
              if (tail.trim().isNotEmpty) {
                if (drawProseOrHeadingSegment(
                  tail,
                  elLabel: el.label,
                  pageIdx: pageIdx,
                )) {
                  blockDrew = true;
                }
              }
            }

            if (blockDrew) {
              totalRenderedBlocks++;
            }
          }
        }

        // Re-insert any inline images anchored immediately after this paragraph
        if (anchoredAfterThis != null) {
          for (final inlineImg in anchoredAfterThis) {
            drawAnchoredImageSafely(
              inlineImg.bytes,
              isCoverPage: false,
              caption: inlineImg.caption,
            );
          }
        }
      }
    }

    // Flush any remaining inline images (trailing anchors or unmarked fallback)
    final trailingKeys = inlineByAnchor.keys
        .where((k) => k >= globalBlockIndex)
        .toList()
      ..sort();
    for (final k in trailingKeys) {
      for (final img in inlineByAnchor[k]!) {
        drawAnchoredImageSafely(
          img.bytes,
          isCoverPage: false,
          caption: img.caption,
        );
      }
    }
    for (final entry in inlineByKey.entries) {
      if (!placedMarkerKeys.contains(entry.key)) {
        drawAnchoredImageSafely(
          entry.value.bytes,
          isCoverPage: false,
          caption: entry.value.caption,
        );
      }
    }

    dev.log(
      'A5 PDF Export parity audit: inputBlocks=$totalInputBlocks renderedBlocks=$totalRenderedBlocks cover=$hasCoverPage inlineImages=${inlineByAnchor.values.fold<int>(0, (s, l) => s + l.length) + inlineByKey.length}',
      name: 'LayoutExporter',
    );
    assert(totalRenderedBlocks <= totalInputBlocks);

    if (document.pages.count == 0) {
      document.pages.add();
    }

    // Post-processing: subtle centered running header (strictly suppressed on cover, title page,
    // chapter-opening pages, and whenever title falls back to generic placeholders like 'ترجمه کتاب'),
    // bottom-of-page footnotes under a 0.5pt divider rule, and centered localized page numbers.
    final int totalPages = document.pages.count;
    final int titlePageIdx = (hasCoverPage ? 1 : 0) + (hasForeword ? 1 : 0);
    String headerDisplayText = cleanPdfText(cleanBookTitle);
    if (headerDisplayText.length > 48) {
      headerDisplayText = '${headerDisplayText.substring(0, 48)}...';
    }
    final bool suppressRunningHeader = !hasRealTitle ||
        headerDisplayText.isEmpty ||
        headerDisplayText == 'ترجمه کتاب' ||
        headerDisplayText == 'Translation' ||
        (effectiveRtl && !_containsRtl(headerDisplayText));
    final bool headerIsRtl = effectiveRtl || _containsRtl(headerDisplayText);
    int visiblePageNum = 0;

    for (int i = 0; i < totalPages; i++) {
      if (i > 0 && i % 10 == 0) {
        await Future<void>.delayed(Duration.zero);
      }
      if (hasCoverPage && i == 0) {
        continue; // Keep Cover spotless
      }

      visiblePageNum++;
      final page = document.pages[i];
      final pg = page.graphics;

      if (!suppressRunningHeader &&
          i > titlePageIdx &&
          !chapterOpeningPageIndices.contains(i)) {
        pg.drawString(
          headerDisplayText,
          headerIsRtl ? headerFont : latinHeaderFont,
          brush: mutedGrayBrush,
          bounds: Rect.fromLTWH(leftMargin, headerY, contentWidth, 16),
          format: PdfStringFormat(
            textDirection: headerIsRtl
                ? PdfTextDirection.rightToLeft
                : PdfTextDirection.leftToRight,
            alignment: PdfTextAlignment.center,
          ),
        );
      }

      // Render Endymion-style bottom-of-page footnotes under short 0.5pt divider rule
      final notes = pageFootnotes[page];
      if (notes != null && notes.isNotEmpty) {
        final fnReserve = calcFootnotesReserve(page);
        double fnY = (pageHeight - bottomMargin - fnReserve + 4.0)
            .clamp(topMargin + 40.0, footerNumY - 24.0);
        final sepWidth = math.min(110.0, contentWidth * 0.36);
        final firstIsRtl = effectiveRtl || _containsRtl(notes.first);
        final double sepLeft = firstIsRtl
            ? (pageWidth - rightMargin - sepWidth)
            : leftMargin;
        pg.drawLine(
          footnoteRulePen,
          Offset(sepLeft, fnY),
          Offset(sepLeft + sepWidth, fnY),
        );
        fnY += 6.0;
        for (final fn in notes) {
          if (fnY >= footerNumY - 12.0) break;
          final bool fnRtl = effectiveRtl || _containsRtl(fn);
          final bool fnHasArabic = _containsRtl(fn);
          final fnFont = fnHasArabic ? footnoteFontRtl : footnoteFontLtr;
          final double fnLineH = singleLineHeightFor(fnFont);
          if (fnHasArabic) {
            final wrappedLines = wrapLinesForWidth(
              fn,
              fnFont,
              contentWidth,
              rtlWrap: true,
            );
            for (final fLine in wrappedLines) {
              if (fnY >= footerNumY - 10.0) break;
              paintRtlOrMixedLineAt(
                targetGraphics: pg,
                lineText: fLine,
                atY: fnY,
                font: fnFont,
                brush: footerBrush,
                justified: false,
                centered: false,
              );
              fnY += fnLineH + 3.0;
            }
            fnY += 2.5;
          } else {
            final fnFmt = PdfStringFormat(
              alignment:
                  fnRtl ? PdfTextAlignment.right : PdfTextAlignment.left,
              textDirection: PdfTextDirection.leftToRight,
              lineSpacing: 3.0,
              wordWrap: PdfWordWrapType.word,
            );
            final m = fnFont.measureString(
              fn,
              layoutArea: Size(contentWidth, footerNumY - fnY - 6.0),
              format: fnFmt,
            );
            pg.drawString(
              fn,
              fnFont,
              brush: footerBrush,
              bounds: Rect.fromLTWH(
                leftMargin,
                fnY,
                contentWidth,
                math.max(12.0, m.height + 2.0),
              ),
              format: fnFmt,
            );
            fnY += m.height + 2.5;
          }
        }
      }

      final String pageNumText =
          formatPdfPageNumber(visiblePageNum, rtl: effectiveRtl);
      pg.drawString(
        pageNumText,
        effectiveRtl ? footerFontRtl : footerFont,
        brush: footerBrush,
        bounds: Rect.fromLTWH(leftMargin, footerNumY, contentWidth, 16),
        format: PdfStringFormat(
          alignment: PdfTextAlignment.center,
          textDirection: effectiveRtl
              ? PdfTextDirection.rightToLeft
              : PdfTextDirection.leftToRight,
        ),
      );
    }

    final List<int> rawBytes = await document.save();
    document.dispose();
    return Uint8List.fromList(rawBytes);
  }

  /// Loads font bytes from assets as Uint8List.
  static Future<Uint8List> _loadFontBytes(String assetPath) async {
    final data = await rootBundle.load(assetPath);
    return data.buffer.asUint8List();
  }

  static Future<Uint8List> _loadSanitizedFontBytes(String assetPath) async {
    final raw = await _loadFontBytes(assetPath);
    return sanitizeTtfZeroWidthGlyphs(raw);
  }

  static Future<Uint8List> _loadSanitizedFontBytesWithFallback(
    String primaryAssetPath,
    String fallbackAssetPath,
  ) async {
    try {
      return await _loadSanitizedFontBytes(primaryAssetPath);
    } catch (_) {
      return _loadSanitizedFontBytes(fallbackAssetPath);
    }
  }

  /// Inspects `U+200C` (ZWNJ) & `U+200D` (ZWJ) advance width & glyph contour byte length
  /// inside a TrueType `.ttf` binary.
  static ({
    int zwnjAdvanceWidth,
    int zwnjGlyphLength,
    int zwjAdvanceWidth,
    int zwjGlyphLength,
  }) inspectTtfZeroWidthGlyphMetrics(Uint8List ttfBytes) {
    final parsed = _parseTtfTables(ttfBytes);
    if (parsed == null) {
      return const (
        zwnjAdvanceWidth: 0,
        zwnjGlyphLength: 0,
        zwjAdvanceWidth: 0,
        zwjGlyphLength: 0,
      );
    }
    int advFor(int gid) {
      if (gid <= 0) return 0;
      final hmtx = parsed.tables['hmtx']!;
      final nhm = parsed.numHMetrics;
      if (gid < nhm) {
        return ByteData.sublistView(hmtx).getUint16(gid * 4, Endian.big);
      }
      return ByteData.sublistView(hmtx)
          .getUint16((nhm - 1) * 4, Endian.big);
    }

    int lenFor(int gid) {
      if (gid <= 0 || gid >= parsed.numGlyphs) return 0;
      return parsed.glyphOffsets[gid + 1] - parsed.glyphOffsets[gid];
    }

    final zwnjGid = parsed.gidForCodePoint(0x200C) ?? 0;
    final zwjGid = parsed.gidForCodePoint(0x200D) ?? 0;
    return (
      zwnjAdvanceWidth: advFor(zwnjGid),
      zwnjGlyphLength: lenFor(zwnjGid),
      zwjAdvanceWidth: advFor(zwjGid),
      zwjGlyphLength: lenFor(zwjGid),
    );
  }

  /// Strips visible vertical-wall contour outlines and advance widths from `U+200C` (ZWNJ)
  /// and `U+200D` (ZWJ) in a TrueType font so Persian cursive breaks remain clean without
  /// visible bars or horizontal gaps in PDF output.
  static Uint8List sanitizeTtfZeroWidthGlyphs(Uint8List rawBytes) {
    final parsed = _parseTtfTables(rawBytes);
    if (parsed == null) return rawBytes;

    final targetGids = <int>{};
    for (final cp in const [
      0x200B,
      0x200C,
      0x200D,
      0x200E,
      0x200F,
      0x202A,
      0x202B,
      0x202C,
      0x202D,
      0x202E,
      0x2060,
      0x2066,
      0x2067,
      0x2068,
      0x2069,
      0xFEFF,
    ]) {
      final gid = parsed.gidForCodePoint(cp);
      if (gid != null && gid > 0 && gid < parsed.numGlyphs) {
        targetGids.add(gid);
      }
    }
    if (targetGids.isEmpty) return rawBytes;

    final hmtxView = ByteData.sublistView(parsed.tables['hmtx']!);
    bool alreadyClean = true;
    for (final gid in targetGids) {
      final glen = parsed.glyphOffsets[gid + 1] - parsed.glyphOffsets[gid];
      final adv = gid < parsed.numHMetrics
          ? hmtxView.getUint16(gid * 4, Endian.big)
          : hmtxView.getUint16((parsed.numHMetrics - 1) * 4, Endian.big);
      if (glen > 0 || adv != 0) {
        alreadyClean = false;
        break;
      }
    }
    if (alreadyClean) return rawBytes;

    // Rebuild glyf & loca cleanly while preserving every glyph ID 0..numGlyphs-1
    final oldGlyf = parsed.tables['glyf']!;
    final newGlyfBuilder = BytesBuilder(copy: false);
    final newOffsets = List<int>.filled(parsed.numGlyphs + 1, 0);
    for (int g = 0; g < parsed.numGlyphs; g++) {
      newOffsets[g] = newGlyfBuilder.length;
      if (!targetGids.contains(g)) {
        final s = parsed.glyphOffsets[g];
        final e = parsed.glyphOffsets[g + 1];
        if (e > s && e <= oldGlyf.length) {
          newGlyfBuilder.add(oldGlyf.sublist(s, e));
          if (parsed.locaFmt == 0 && (newGlyfBuilder.length & 1) != 0) {
            newGlyfBuilder.addByte(0);
          } else if (parsed.locaFmt != 0 && (newGlyfBuilder.length & 3) != 0) {
            final pad = 4 - (newGlyfBuilder.length & 3);
            newGlyfBuilder.add(Uint8List(pad));
          }
        }
      }
    }
    newOffsets[parsed.numGlyphs] = newGlyfBuilder.length;
    while ((newGlyfBuilder.length & 3) != 0) {
      newGlyfBuilder.addByte(0);
    }

    final newLoca = Uint8List((parsed.numGlyphs + 1) * (parsed.locaFmt == 0 ? 2 : 4));
    final locaBd = ByteData.sublistView(newLoca);
    for (int g = 0; g <= parsed.numGlyphs; g++) {
      if (parsed.locaFmt == 0) {
        locaBd.setUint16(g * 2, newOffsets[g] >> 1, Endian.big);
      } else {
        locaBd.setUint32(g * 4, newOffsets[g], Endian.big);
      }
    }

    final newHmtx = Uint8List.fromList(parsed.tables['hmtx']!);
    final newHmtxBd = ByteData.sublistView(newHmtx);
    for (final gid in targetGids) {
      if (gid < parsed.numHMetrics) {
        newHmtxBd.setUint32(gid * 4, 0, Endian.big);
      } else {
        final off = parsed.numHMetrics * 4 + (gid - parsed.numHMetrics) * 2;
        if (off + 2 <= newHmtx.length) {
          newHmtxBd.setUint16(off, 0, Endian.big);
        }
      }
    }

    final newHead = Uint8List.fromList(parsed.tables['head']!);
    ByteData.sublistView(newHead).setUint32(8, 0, Endian.big);

    final updatedTables = <String, Uint8List>{
      ...parsed.tables,
      'glyf': newGlyfBuilder.takeBytes(),
      'loca': newLoca,
      'hmtx': newHmtx,
      'head': newHead,
    };

    final sortedTags = updatedTables.keys.toList()..sort();
    final headerLen = 12 + sortedTags.length * 16;
    final alignedStart = (headerLen + 3) & ~3;
    final bodyBuilder = BytesBuilder(copy: false);
    if (alignedStart > headerLen) {
      bodyBuilder.add(Uint8List(alignedStart - headerLen));
    }

    int cursor = alignedStart;
    final dirBytes = Uint8List(sortedTags.length * 16);
    final dirBd = ByteData.sublistView(dirBytes);
    int headTableFileOffset = 0;

    int tableChecksum(Uint8List bytes) {
      int sum = 0;
      final pad = (4 - (bytes.length & 3)) & 3;
      final full = pad == 0 ? bytes : (Uint8List(bytes.length + pad)..setRange(0, bytes.length, bytes));
      final bd = ByteData.sublistView(full);
      for (int i = 0; i < full.length; i += 4) {
        sum = (sum + bd.getUint32(i, Endian.big)) & 0xFFFFFFFF;
      }
      return sum;
    }

    for (int i = 0; i < sortedTags.length; i++) {
      final tag = sortedTags[i];
      final tbytes = updatedTables[tag]!;
      final chk = tableChecksum(tbytes);
      final base = i * 16;
      for (int j = 0; j < 4; j++) {
        dirBytes[base + j] = tag.codeUnitAt(j);
      }
      dirBd.setUint32(base + 4, chk, Endian.big);
      dirBd.setUint32(base + 8, cursor, Endian.big);
      dirBd.setUint32(base + 12, tbytes.length, Endian.big);
      if (tag == 'head') headTableFileOffset = cursor;

      bodyBuilder.add(tbytes);
      final pad = (4 - (tbytes.length & 3)) & 3;
      if (pad > 0) bodyBuilder.add(Uint8List(pad));
      cursor += tbytes.length + pad;
    }

    final outBuilder = BytesBuilder(copy: false)
      ..add(rawBytes.sublist(0, 12))
      ..add(dirBytes)
      ..add(bodyBuilder.takeBytes());
    final out = outBuilder.takeBytes();
    final adj = (0xB1B0AFBA - tableChecksum(out)) & 0xFFFFFFFF;
    ByteData.sublistView(out).setUint32(headTableFileOffset + 8, adj, Endian.big);
    return out;
  }

  static _ParsedSfntTables? _parseTtfTables(Uint8List bytes) {
    if (bytes.length < 28) return null;
    final bd = ByteData.sublistView(bytes);
    final numTables = bd.getUint16(4, Endian.big);
    if (bytes.length < 12 + numTables * 16) return null;

    final tables = <String, Uint8List>{};
    for (int i = 0; i < numTables; i++) {
      final off = 12 + i * 16;
      final tag = latin1.decode(bytes.sublist(off, off + 4));
      final tOff = bd.getUint32(off + 8, Endian.big);
      final tLen = bd.getUint32(off + 12, Endian.big);
      if (tOff + tLen > bytes.length) return null;
      tables[tag] = Uint8List.sublistView(bytes, tOff, tOff + tLen);
    }
    if (!tables.containsKey('cmap') ||
        !tables.containsKey('glyf') ||
        !tables.containsKey('loca') ||
        !tables.containsKey('hmtx') ||
        !tables.containsKey('head') ||
        !tables.containsKey('hhea') ||
        !tables.containsKey('maxp')) {
      return null;
    }

    final numGlyphs =
        ByteData.sublistView(tables['maxp']!).getUint16(4, Endian.big);
    final locaFmt =
        ByteData.sublistView(tables['head']!).getUint16(50, Endian.big);
    final numHMetrics =
        ByteData.sublistView(tables['hhea']!).getUint16(34, Endian.big);

    final loca = tables['loca']!;
    final locaBd = ByteData.sublistView(loca);
    final glyphOffsets = List<int>.filled(numGlyphs + 1, 0);
    for (int g = 0; g <= numGlyphs; g++) {
      glyphOffsets[g] = locaFmt == 0
          ? locaBd.getUint16(g * 2, Endian.big) * 2
          : locaBd.getUint32(g * 4, Endian.big);
    }

    return _ParsedSfntTables(
      tables: tables,
      numGlyphs: numGlyphs,
      locaFmt: locaFmt,
      numHMetrics: numHMetrics,
      glyphOffsets: glyphOffsets,
    );
  }

  static String _mimeTypeForExtension(String ext) {
    switch (ext.toLowerCase()) {
      case 'pdf':
        return 'application/pdf';
      case 'docx':
        return 'application/vnd.openxmlformats-officedocument.wordprocessingml.document';
      case 'epub':
        return 'application/epub+zip';
      case 'json':
        return 'application/json';
      case 'html':
        return 'text/html';
      case 'md':
        return 'text/markdown';
      case 'txt':
        return 'text/plain';
      default:
        return 'application/octet-stream';
    }
  }

  /// Shares file content using the share_plus package.
  /// Uses XFile.fromData to avoid relying on the file path returned by
  /// FilePicker.platform.saveFile, which may be a synthetic Downloads path
  /// rather than the actual save location on Android SAF.
  /// The name and mimeType are passed so that receiving apps can identify
  /// the file type correctly. Note: on io platforms, cross_file's XFile.fromData
  /// ignores the name parameter (uses path instead), so we also pass mimeType
  /// for content-type identification. The subject parameter provides the name
  /// in the share sheet UI.
  static Future<void> shareFile(Uint8List bytes, String fileName) async {
    final ext = fileName.split('.').last;
    await Share.shareXFiles(
      [XFile.fromData(bytes, name: fileName, mimeType: _mimeTypeForExtension(ext))],
      subject: fileName,
    );
  }

  /// Exports to DOCX (Office Open XML) format using the archive package.
  /// Produces a genuine .docx ZIP archive containing document.xml,
  /// [Content_Types].xml, and core metadata — valid for Microsoft Word and LibreOffice.
  static Future<String> exportToDocx({
    required DocumentLayout layout,
    required String fileName,
    String direction = 'ltr',
  }) async {
    final bytes = await exportDocxBytes(
      layout: layout,
      direction: direction,
    );
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/$fileName');
    await file.writeAsBytes(bytes, flush: true);
    return file.path;
  }

  /// Generates DOCX (OOXML) bytes only — does NOT write to disk.
  /// Callers can save the returned bytes via FilePicker.platform.saveFile.
  static Future<Uint8List> exportDocxBytes({
    required DocumentLayout layout,
    String direction = 'ltr',
  }) async {
    final archive = Archive();

    // [Content_Types].xml — must be first entry, stored uncompressed, valid OOXML <Types> tag
    const contentTypes = '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">
  <Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>
  <Default Extension="xml" ContentType="application/xml"/>
  <Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/>
  <Override PartName="/docProps/core.xml" ContentType="application/vnd.openxmlformats-package.core-properties+xml"/>
  <Override PartName="/docProps/app.xml" ContentType="application/vnd.openxmlformats-package.extended-properties+xml"/>
</Types>''';
    archive.add(ArchiveFile.noCompress(
      '[Content_Types].xml',
      utf8.encode(contentTypes).length,
      utf8.encode(contentTypes),
    ));

    // _rels/.rels
    const relsXml = '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
  <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/>
  <Relationship Id="rId2" Type="http://schemas.openxmlformats.org/package/2006/relationships/metadata/core-properties" Target="docProps/core.xml"/>
  <Relationship Id="rId3" Type="http://schemas.openxmlformats.org/package/2006/relationships/metadata/extended-properties" Target="docProps/app.xml"/>
</Relationships>''';
    archive.add(ArchiveFile(
      '_rels/.rels',
      utf8.encode(relsXml).length,
      utf8.encode(relsXml),
    ));

    // docProps/core.xml
    final coreXml = _buildDocPropsCore(layout.title, layout.author);
    archive.add(ArchiveFile(
      'docProps/core.xml',
      utf8.encode(coreXml).length,
      utf8.encode(coreXml),
    ));

    // docProps/app.xml
    const appXml = '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Properties xmlns="http://schemas.openxmlformats.org/officeDocument/2006/extended-properties">
  <Application>Holkimanyus</Application>
  <DocSecurity>0</DocSecurity>
  <ScaleFactor>100</ScaleFactor>
  <Orientation>Portrait</Orientation>
  <PageSize>Letter</PageSize>
</Properties>''';
    archive.add(ArchiveFile(
      'docProps/app.xml',
      utf8.encode(appXml).length,
      utf8.encode(appXml),
    ));

    // word/_rels/document.xml.rels
    const docRelsXml = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"/>';
    archive.add(ArchiveFile(
      'word/_rels/document.xml.rels',
      utf8.encode(docRelsXml).length,
      utf8.encode(docRelsXml),
    ));

    // word/document.xml — the actual document content
    final documentXml = _buildDocxDocumentXml(layout, direction);
    archive.add(ArchiveFile(
      'word/document.xml',
      utf8.encode(documentXml).length,
      utf8.encode(documentXml),
    ));

    // word/fontTable.xml
    const fontTableXml = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n<fonts xmlns="http://schemas.openxmlformats.org/wordprocessingml/2006/main"/>';
    archive.add(ArchiveFile(
      'word/fontTable.xml',
      utf8.encode(fontTableXml).length,
      utf8.encode(fontTableXml),
    ));

    // word/settings.xml
    const settingsXml = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n<w:settings xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"/>';
    archive.add(ArchiveFile(
      'word/settings.xml',
      utf8.encode(settingsXml).length,
      utf8.encode(settingsXml),
    ));

    return Uint8List.fromList(ZipEncoder().encode(archive)!);
  }

  static String _buildDocPropsCore(String title, String? author) {
    final now = DateTime.now().toUtc().toIso8601String();
    return '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n'
        '<cp:coreProperties xmlns:cp="http://schemas.openxmlformats.org/package/2006/metadata/core-properties" xmlns:dc="http://purl.org/dc/elements/1.1/" xmlns:dcterms="http://purl.org/dc/terms/" xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance">'
        '  <dc:title>${_xmlEscape(title)}</dc:title>\n'
        '  <dc:creator>${_xmlEscape(author ?? "")}</dc:creator>\n'
        '  <dcterms:created xsi:type="dcterms:dateTime">${now}</dcterms:created>\n'
        '  <dcterms:modified xsi:type="dcterms:dateTime">${now}</dcterms:modified>\n'
        '</cp:coreProperties>';
  }

  static String _buildDocxDocumentXml(DocumentLayout layout, String direction) {
    final allText = layout.allTextBlocks.map((b) => b.text).join(' ');
    final isRtlBook =
        direction == 'rtl' ||
        layout.defaultDirection == 'rtl' ||
        _containsRtl(allText);
    final dirAttr = isRtlBook ? ' w:bidiVisual="1"' : '';
    final chapters = _partitionChaptersForExport(layout, isRtlBook: isRtlBook);

    final buffer = StringBuffer();
    buffer.writeln('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>');
    buffer.writeln(
      '<w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"$dirAttr>',
    );
    buffer.writeln('  <w:body>');

    final cleanTitle = cleanExportText(layout.title, isRtl: isRtlBook);
    if (cleanTitle.isNotEmpty && !_junkReleaseRegex.hasMatch(cleanTitle)) {
      final tRtl = isRtlBook || _containsRtl(cleanTitle);
      buffer.writeln('    <w:p>');
      buffer.writeln(
        '      <w:pPr>${tRtl ? '<w:bidi/>' : ''}<w:jc w:val="center"/></w:pPr>',
      );
      buffer.writeln('      <w:r>');
      buffer.writeln('        <w:rPr><w:b/><w:sz w:val="32"/></w:rPr>');
      buffer.writeln(
        '        <w:t xml:space="preserve">${_xmlEscape(cleanTitle)}</w:t>',
      );
      buffer.writeln('      </w:r>');
      buffer.writeln('    </w:p>');
    }

    for (int ci = 0; ci < chapters.length; ci++) {
      final chap = chapters[ci];
      if (ci > 0) {
        buffer.writeln(
          '    <w:p><w:r><w:br w:type="page"/></w:r></w:p>',
        );
      }
      if (chap.heading.isNotEmpty) {
        final hRtl = isRtlBook || _containsRtl(chap.heading);
        buffer.writeln('    <w:p>');
        buffer.writeln(
          '      <w:pPr><w:pStyle w:val="Heading1"/>${ci > 0 ? '<w:pageBreakBefore/>' : ''}<w:keepNext/>${hRtl ? '<w:bidi/>' : ''}<w:jc w:val="center"/></w:pPr>',
        );
        buffer.writeln('      <w:r>');
        buffer.writeln('        <w:rPr><w:b/><w:sz w:val="28"/></w:rPr>');
        buffer.writeln(
          '        <w:t xml:space="preserve">${_xmlEscape(chap.heading)}</w:t>',
        );
        buffer.writeln('      </w:r>');
        buffer.writeln('    </w:p>');
      }

      for (final item in chap.items) {
        final rawText = item.text;
        if (rawText == null || rawText.trim().isEmpty) continue;
        for (final para in rawText.split(RegExp(r'\n+'))) {
          final clean = para.trim();
          if (clean.isEmpty) continue;
          final pRtl = isRtlBook || _containsRtl(clean);
          final jc = clean.length >= 42
              ? 'both'
              : (pRtl ? 'right' : 'left');
          final isBold = _markdownBoldRegex.hasMatch(clean);
          final isItalic = _markdownItalicRegex.hasMatch(clean);
          final text = clean
              .replaceAllMapped(_markdownBoldRegex, (m) => m[1] ?? '')
              .replaceAllMapped(_markdownItalicRegex, (m) => m[1] ?? '');

          buffer.writeln('    <w:p>');
          buffer.writeln(
            '      <w:pPr>${pRtl ? '<w:bidi/>' : ''}<w:jc w:val="$jc"/></w:pPr>',
          );
          buffer.write(
            _buildDocxRunsXml(
              text,
              isBold: isBold,
              isItalic: isItalic,
              rtl: pRtl,
            ),
          );
          buffer.writeln('    </w:p>');
        }
      }

      if (chap.footnotes.isNotEmpty) {
        for (int fi = 0; fi < chap.footnotes.length; fi++) {
          final fn = _renderPlainInlineFootnotes(chap.footnotes[fi], rtl: isRtlBook);
          final fnRtl = isRtlBook || _containsRtl(fn);
          final borderXml = fi == 0
              ? '<w:pBdr><w:top w:val="single" w:sz="4" w:space="4" w:color="A8ADB6"/></w:pBdr>'
              : '';
          buffer.writeln('    <w:p>');
          buffer.writeln(
            '      <w:pPr>$borderXml${fnRtl ? '<w:bidi/>' : ''}<w:jc w:val="${fnRtl ? 'right' : 'left'}"/></w:pPr>',
          );
          buffer.writeln('      <w:r>');
          buffer.writeln(
            '        <w:rPr><w:color w:val="5F646E"/><w:sz w:val="16"/></w:rPr>',
          );
          buffer.writeln(
            '        <w:t xml:space="preserve">${_xmlEscape(fn)}</w:t>',
          );
          buffer.writeln('      </w:r>');
          buffer.writeln('    </w:p>');
        }
      }
    }

    buffer.writeln('    <w:sectPr>${isRtlBook ? '<w:bidi/>' : ''}</w:sectPr>');
    buffer.writeln('  </w:body>');
    buffer.writeln('</w:document>');
    return buffer.toString();
  }

  /// Exports to EPUB 3 format — proper ZIP archive with manifest, spine, NCX, and XHTML content.
  static Future<String> exportToEpub({
    required DocumentLayout layout,
    required String fileName,
  }) async {
    final bytes = await exportEpubBytes(layout: layout);
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/$fileName');
    await file.writeAsBytes(bytes);
    return file.path;
  }

  /// Generates EPUB 3 bytes only — does NOT write to disk.
  /// Callers can save the returned bytes via public Downloads or SAF FilePicker.
  static Future<Uint8List> exportEpubBytes({
    required DocumentLayout layout,
  }) async {
    final archive = Archive();

    // mimetype must be first entry, stored uncompressed
    archive.add(ArchiveFile.noCompress('mimetype', 20, 'application/epub+zip'.codeUnits));

    // META-INF/container.xml
    const containerXml = '''<?xml version="1.0" encoding="UTF-8"?>
<container version="1.0" xmlns="urn:oasis:names:tc:opendocument:xmlns:container">
  <rootfiles>
    <rootfile full-path="OEBPS/content.opf" media-type="application/oebps-package+xml"/>
  </rootfiles>
</container>''';
    archive.add(ArchiveFile(
      'META-INF/container.xml',
      utf8.encode(containerXml).length,
      utf8.encode(containerXml),
    ));

    final allText = layout.allTextBlocks.map((b) => b.text).join(' ');
    final bool isRtlBook = layout.defaultDirection == 'rtl' || _containsRtl(allText);

    // Optional Cover Page & Anchor-based inline images if not already inside pages
    String? epubCoverHref;
    String? epubCoverMime;
    final epubCover = layout.coverImage;
    final chapters = <String>[];

    if (epubCover != null &&
        !ExtractedImage.isJunkImage(
          epubCover.name,
          epubCover.bytes.length,
          width: epubCover.width,
          height: epubCover.height,
        )) {
      epubCoverMime = _detectImageMimeType(epubCover.bytes);
      final coverExt = epubCoverMime == 'image/png' ? 'png' : 'jpg';
      epubCoverHref = 'images/cover.$coverExt';
      archive.add(
        ArchiveFile(
          'OEBPS/$epubCoverHref',
          epubCover.bytes.length,
          epubCover.bytes,
        ),
      );
      final hasExplicitCoverPage = layout.pages.isNotEmpty &&
          layout.pages.first.elements.any(
            (e) => e is ImageBlock && e.selfRef == '#/cover',
          );
      if (!hasExplicitCoverPage) {
        final coverHtml = '''<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE html>
<html xmlns="http://www.w3.org/1999/xhtml">
<head><title>Cover</title><style>body{margin:0;text-align:center;}img{max-width:100%;max-height:100vh;height:auto;}</style></head>
<body><div><img src="$epubCoverHref" alt="Cover" /></div></body>
</html>''';
        final coverXhtmlBytes = utf8.encode(coverHtml);
        archive.add(ArchiveFile(
          'OEBPS/cover.xhtml',
          coverXhtmlBytes.length,
          coverXhtmlBytes,
        ));
        chapters.add('cover.xhtml');
      }
    }

    // Partition content into universal chapters so every chapter opens on its own XHTML page
    final exportedChapters = _partitionChaptersForExport(
      layout,
      isRtlBook: isRtlBook,
      includeImages: true,
    );
    final chapterTitles = <String>[];
    final coverOffset = chapters.length;

    for (int ci = 0; ci < exportedChapters.length; ci++) {
      final chap = exportedChapters[ci];
      final chapNum = ci + 1;
      final fileName = 'chapter_$chapNum.xhtml';
      final chapTitle = chap.heading.isNotEmpty
          ? chap.heading
          : (layout.title.isNotEmpty && ci == 0 ? layout.title : 'Page $chapNum');
      final chapHtml = _buildChapterXhtml(
        bookTitle: cleanExportText(layout.title, isRtl: isRtlBook),
        chapter: chap,
        chapterNum: chapNum,
        isRtlBook: isRtlBook,
      );
      final chapBytes = utf8.encode(chapHtml);
      archive.add(ArchiveFile('OEBPS/$fileName', chapBytes.length, chapBytes));
      chapters.add(fileName);
      chapterTitles.add(chapTitle);
    }

    // Ensure at least one chapter exists
    if (chapters.isEmpty) {
      final fallbackHtml = _buildChapterXhtml(
        bookTitle: layout.title,
        chapter: const _ExportChapter(heading: '', items: [], footnotes: []),
        chapterNum: 1,
        isRtlBook: isRtlBook,
      );
      final bytes = utf8.encode(fallbackHtml);
      archive.add(ArchiveFile('OEBPS/chapter_1.xhtml', bytes.length, bytes));
      chapters.add('chapter_1.xhtml');
      chapterTitles.add(layout.title.isNotEmpty ? layout.title : 'Page 1');
    }

    // OEBPS/nav.xhtml (required for valid EPUB 3 navigation document)
    final navContent = _buildNavXhtml(
      layout.title,
      chapters,
      isRtlBook,
      chapterTitles: [
        if (coverOffset > 0) 'Cover',
        ...chapterTitles,
      ],
    );
    final navBytes = utf8.encode(navContent);
    archive.add(ArchiveFile('OEBPS/nav.xhtml', navBytes.length, navBytes));

    // OEBPS/content.opf
    final opfContent = _buildOpf(
      layout.title,
      layout.author,
      chapters,
      isRtlBook,
      coverHref: epubCoverHref,
      coverMime: epubCoverMime,
    );
    archive.add(ArchiveFile('OEBPS/content.opf', utf8.encode(opfContent).length, utf8.encode(opfContent)));

    // OEBPS/toc.ncx (backward compatibility for EPUB 2 readers)
    final ncxBuffer = StringBuffer();
    ncxBuffer.writeln('<?xml version="1.0" encoding="UTF-8"?>');
    ncxBuffer.writeln('<ncx xmlns="http://www.daisy.org/z3986/2005/ncx/" version="2005-1">');
    ncxBuffer.writeln('  <head><meta name="dtb:uid" content="holkimanyus"/></head>');
    ncxBuffer.writeln('  <docTitle><text>${_xmlEscape(layout.title.isNotEmpty ? layout.title : "Translation")}</text></docTitle>');
    ncxBuffer.writeln('  <navMap>');
    for (int i = 0; i < chapters.length; i++) {
      final num = i + 1;
      final labelTitle = (coverOffset > 0 && i == 0)
          ? 'Cover'
          : (i - coverOffset < chapterTitles.length
              ? chapterTitles[i - coverOffset]
              : 'Page $num');
      ncxBuffer.writeln('    <navPoint id="navPoint-$num" playOrder="$num">');
      ncxBuffer.writeln('      <navLabel><text>${_xmlEscape(labelTitle)}</text></navLabel>');
      ncxBuffer.writeln('      <content src="${chapters[i]}"/>');
      ncxBuffer.writeln('    </navPoint>');
    }
    ncxBuffer.writeln('  </navMap>');
    ncxBuffer.writeln('</ncx>');
    final ncxBytes = utf8.encode(ncxBuffer.toString());
    archive.add(ArchiveFile('OEBPS/toc.ncx', ncxBytes.length, ncxBytes));

    return Uint8List.fromList(ZipEncoder().encode(archive)!);
  }

  static String _detectImageMimeType(Uint8List bytes) {
    if (bytes.length >= 4 &&
        bytes[0] == 0x89 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x4E &&
        bytes[3] == 0x47) {
      return 'image/png';
    }
    if (bytes.length >= 3 && bytes[0] == 0x47 && bytes[1] == 0x49 && bytes[2] == 0x46) {
      return 'image/gif';
    }
    if (bytes.length >= 12 &&
        bytes[0] == 0x52 &&
        bytes[1] == 0x49 &&
        bytes[2] == 0x46 &&
        bytes[3] == 0x46 &&
        bytes[8] == 0x57 &&
        bytes[9] == 0x45 &&
        bytes[10] == 0x42 &&
        bytes[11] == 0x50) {
      return 'image/webp';
    }
    return 'image/jpeg';
  }

  static String _buildNavXhtml(
    String title,
    List<String> chapters,
    bool isRtl, {
    List<String> chapterTitles = const [],
  }) {
    final dirAttr = isRtl ? ' dir="rtl" lang="fa"' : ' lang="en"';
    final displayTitle = title.isNotEmpty ? title : 'Translation';
    final buffer = StringBuffer();
    buffer.writeln('<?xml version="1.0" encoding="UTF-8"?>');
    buffer.writeln('<!DOCTYPE html>');
    buffer.writeln(
      '<html xmlns="http://www.w3.org/1999/xhtml" xmlns:epub="http://www.idpf.org/2007/ops"$dirAttr>',
    );
    buffer.writeln('<head><title>${_xmlEscape(displayTitle)}</title></head>');
    buffer.writeln('<body${isRtl ? ' dir="rtl"' : ''}>');
    buffer.writeln('  <nav epub:type="toc" id="toc">');
    buffer.writeln('    <h1>${_xmlEscape(displayTitle)}</h1>');
    buffer.writeln('    <ol>');
    for (int i = 0; i < chapters.length; i++) {
      final label = i < chapterTitles.length && chapterTitles[i].trim().isNotEmpty
          ? chapterTitles[i]
          : 'Page ${i + 1}';
      buffer.writeln('      <li><a href="${chapters[i]}">${_xmlEscape(label)}</a></li>');
    }
    buffer.writeln('    </ol>');
    buffer.writeln('  </nav>');
    buffer.writeln('</body>');
    buffer.writeln('</html>');
    return buffer.toString();
  }

  static String _buildChapterXhtml({
    required String bookTitle,
    required _ExportChapter chapter,
    required int chapterNum,
    required bool isRtlBook,
  }) {
    final dirAttr = isRtlBook ? ' dir="rtl"' : '';
    final langAttr = isRtlBook ? ' lang="fa"' : ' lang="en"';
    final buffer = StringBuffer();
    buffer.writeln('<?xml version="1.0" encoding="UTF-8"?>');
    buffer.writeln('<!DOCTYPE html>');
    buffer.writeln('<html xmlns="http://www.w3.org/1999/xhtml"$dirAttr$langAttr>');
    buffer.writeln('<head>');
    buffer.writeln(
      '  <title>${_xmlEscape(chapter.heading.isNotEmpty ? chapter.heading : "Chapter $chapterNum")}</title>',
    );
    buffer.writeln('  <style>');
    buffer.writeln(
      '    body { font-family: "Noto Naskh Arabic", "Vazirmatn", "Noto Sans Arabic", Tahoma, serif; margin: 1.4em; line-height: 1.9; color: #1f2937; direction: ${isRtlBook ? 'rtl' : 'ltr'}; }',
    );
    buffer.writeln('    h1 { text-align: center; margin-bottom: 1.2em; }');
    buffer.writeln(
      '    h2.chapter-heading { text-align: center; margin: 1.5em auto 0.6em; padding-bottom: 0.45em; border-bottom: 1px solid #ba8a42; width: 42%; page-break-before: always; break-before: page; }',
    );
    buffer.writeln(
      '    p { margin: 0.7em 0; text-align: justify; }',
    );
    buffer.writeln(
      '    .footnotes { margin-top: 2em; padding-top: 0.6em; border-top: 0.5pt solid #a8adb6; font-size: 0.8em; color: #5f646e; width: 100%; }',
    );
    buffer.writeln('  </style>');
    buffer.writeln('</head>');
    buffer.writeln('<body$dirAttr>');
    if (chapterNum == 1 && bookTitle.isNotEmpty) {
      buffer.writeln('  <h1>${_xmlEscape(bookTitle)}</h1>');
    }
    if (chapter.heading.isNotEmpty) {
      buffer.writeln('  <h2 class="chapter-heading">${_xmlEscape(chapter.heading)}</h2>');
    }
    for (final item in chapter.items) {
      if (item.text != null && item.text!.trim().isNotEmpty) {
        for (final para in item.text!.split(RegExp(r'\n+'))) {
          final cleanPara = para.trim();
          if (cleanPara.isEmpty) continue;
          final paraRtl = isRtlBook || _containsRtl(cleanPara);
          final align = cleanPara.length < 42
              ? (paraRtl ? 'right' : 'left')
              : 'justify';
          buffer.writeln(
            '  <p dir="${paraRtl ? 'rtl' : 'ltr'}" style="text-align:$align">${_renderHtmlInlineFootnotes(_xmlEscape(cleanPara), rtl: paraRtl)}</p>',
          );
        }
      } else if (item.imgBytes != null && item.imgBytes!.isNotEmpty) {
        final mime = _detectImageMimeType(item.imgBytes!);
        final b64 = base64Encode(item.imgBytes!);
        buffer.writeln(
          '  <div style="text-align:center; margin:1.1em 0;"><img src="data:$mime;base64,$b64" alt="${_xmlEscape(item.alt)}" style="max-width:100%; height:auto; border-radius:6px;" />${item.caption.isNotEmpty ? '<p style="font-size:0.85em; color:#6b7280; text-align:center;">${_xmlEscape(item.caption)}</p>' : ''}</div>',
        );
      }
    }
    if (chapter.footnotes.isNotEmpty) {
      buffer.writeln('  <aside class="footnotes">');
      for (final fn in chapter.footnotes) {
        final fnRtl = isRtlBook || _containsRtl(fn);
        final idMatch = RegExp(r'^([0-9۰-۹]+)\.').firstMatch(fn.trim());
        final rawDigits = idMatch?.group(1) ?? '';
        final fnIdNum = _parsePlaceholderKey(rawDigits);
        final idAttr = fnIdNum != null ? ' id="fn-$fnIdNum"' : '';
        buffer.writeln(
          '    <p$idAttr dir="${fnRtl ? 'rtl' : 'ltr'}" style="text-align:${fnRtl ? 'right' : 'left'}; margin:0.25em 0;">${_xmlEscape(fn)}</p>',
        );
      }
      buffer.writeln('  </aside>');
    }
    buffer.writeln('</body>');
    buffer.writeln('</html>');
    return buffer.toString();
  }

  static String _buildOpf(
    String title,
    String author,
    List<String> chapters,
    bool isRtl, {
    String? coverHref,
    String? coverMime,
  }) {
    final buffer = StringBuffer();
    buffer.writeln('<?xml version="1.0" encoding="UTF-8"?>');
    buffer.writeln('<package xmlns="http://www.idpf.org/2007/opf" unique-identifier="id" version="3.0">');
    buffer.writeln('  <metadata xmlns:dc="http://purl.org/dc/elements/1.1/">');
    buffer.writeln('    <dc:title>${_xmlEscape(title.isNotEmpty ? title : "Translation")}</dc:title>');
    if (author.isNotEmpty) {
      buffer.writeln('    <dc:creator>${_xmlEscape(author)}</dc:creator>');
    }
    if (coverHref != null) {
      buffer.writeln('    <meta name="cover" content="cover-image"/>');
    }
    buffer.writeln('    <dc:language>${isRtl ? "fa" : "en"}</dc:language>');
    buffer.writeln('    <dc:identifier id="id">holkimanyus-${DateTime.now().millisecondsSinceEpoch}</dc:identifier>');
    buffer.writeln('  </metadata>');
    buffer.writeln('  <manifest>');
    buffer.writeln('    <item id="nav" href="nav.xhtml" media-type="application/xhtml+xml" properties="nav"/>');
    buffer.writeln('    <item id="ncx" href="toc.ncx" media-type="application/x-dtbncx+xml"/>');
    if (coverHref != null && coverMime != null) {
      buffer.writeln('    <item id="cover-image" href="$coverHref" media-type="$coverMime" properties="cover-image"/>');
    }
    for (int i = 0; i < chapters.length; i++) {
      buffer.writeln('    <item id="chap$i" href="${chapters[i]}" media-type="application/xhtml+xml"/>');
    }
    buffer.writeln('  </manifest>');
    buffer.writeln('  <spine toc="ncx"${isRtl ? ' page-progression-direction="rtl"' : ''}>');
    for (int i = 0; i < chapters.length; i++) {
      buffer.writeln('    <itemref idref="chap$i"/>');
    }
    buffer.writeln('  </spine>');
    buffer.writeln('</package>');
    return buffer.toString();
  }

  /// Exports to JSON format.
  static Future<String> exportToJson({
    required DocumentLayout layout,
    required String fileName,
  }) async {
    final data = <String, dynamic>{
      'title': layout.title,
      'author': layout.author,
      'pages': layout.pages
          .map(
            (p) => <String, dynamic>{
              'pageNumber': p.pageNumber,
              'elements': p.elements
                  .map(
                    (e) => e is TextBlock
                        ? <String, dynamic>{'type': 'text', 'text': e.text}
                        : <String, dynamic>{'type': 'image'},
                  )
                  .toList(),
            },
          )
          .toList(),
    };
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/$fileName.json');
    await file.writeAsString(jsonEncode(data));
    return file.path;
  }

  /// Extracts text from a DocumentLayout as Markdown with clean chapter headings and no AI `---` dividers.
  static String toMarkdown(DocumentLayout layout) {
    final allText = layout.allTextBlocks.map((b) => b.text).join(' ');
    final isRtlBook = layout.defaultDirection == 'rtl' || _containsRtl(allText);
    final chapters = _partitionChaptersForExport(layout, isRtlBook: isRtlBook);
    final buffer = StringBuffer();
    if (layout.title.isNotEmpty && !_junkReleaseRegex.hasMatch(layout.title)) {
      buffer.writeln('# ${cleanExportText(layout.title, isRtl: isRtlBook)}');
      buffer.writeln();
    }
    for (int ci = 0; ci < chapters.length; ci++) {
      final chap = chapters[ci];
      if (ci > 0) buffer.writeln();
      if (chap.heading.isNotEmpty) {
        buffer.writeln('## ${chap.heading}');
        buffer.writeln();
      }
      for (final item in chap.items) {
        if (item.text != null && item.text!.trim().isNotEmpty) {
          buffer.writeln(
            _renderPlainInlineFootnotes(item.text!.trim(), rtl: isRtlBook),
          );
          buffer.writeln();
        }
      }
      if (chap.footnotes.isNotEmpty) {
        for (final fn in chap.footnotes) {
          buffer.writeln('> ${_renderPlainInlineFootnotes(fn, rtl: isRtlBook)}');
        }
        buffer.writeln();
      }
    }
    return buffer.toString().trimRight() + '\n';
  }

  /// Extracts cleaned plain text (TXT) with clear chapter headings and footnotes (no stray `---` dividers).
  static String toPlainText(
    DocumentLayout layout, {
    String direction = 'ltr',
  }) {
    final allText = layout.allTextBlocks.map((b) => b.text).join(' ');
    final isRtlBook = direction == 'rtl' ||
        layout.defaultDirection == 'rtl' ||
        _containsRtl(allText);
    final chapters = _partitionChaptersForExport(layout, isRtlBook: isRtlBook);
    final buffer = StringBuffer();
    if (layout.title.isNotEmpty && !_junkReleaseRegex.hasMatch(layout.title)) {
      buffer.writeln(cleanExportText(layout.title, isRtl: isRtlBook));
      buffer.writeln();
    }
    for (int ci = 0; ci < chapters.length; ci++) {
      final chap = chapters[ci];
      if (ci > 0) {
        buffer.writeln();
      }
      if (chap.heading.isNotEmpty) {
        buffer.writeln(chap.heading);
        buffer.writeln();
      }
      for (final item in chap.items) {
        if (item.text != null && item.text!.trim().isNotEmpty) {
          buffer.writeln(
            _renderPlainInlineFootnotes(item.text!.trim(), rtl: isRtlBook),
          );
          buffer.writeln();
        }
      }
      if (chap.footnotes.isNotEmpty) {
        for (final fn in chap.footnotes) {
          buffer.writeln(_renderPlainInlineFootnotes(fn, rtl: isRtlBook));
        }
        buffer.writeln();
      }
    }
    return buffer.toString().trimRight();
  }

  /// Extracts text and images from a DocumentLayout as a standalone printable RTL/LTR HTML web book.
  static String toHtml(DocumentLayout layout) {
    final allText = layout.allTextBlocks.map((b) => b.text).join(' ');
    final bool isRtlBook =
        layout.defaultDirection == 'rtl' || _containsRtl(allText);
    final rawTitle = layout.title.isNotEmpty && !_junkReleaseRegex.hasMatch(layout.title)
        ? cleanExportText(layout.title, isRtl: isRtlBook)
        : 'Translated Book';
    final dirAttr = isRtlBook ? ' dir="rtl" lang="fa"' : ' dir="ltr" lang="en"';
    final chapters = _partitionChaptersForExport(
      layout,
      isRtlBook: isRtlBook,
      includeImages: true,
    );

    final buffer = StringBuffer();
    buffer.writeln('<!DOCTYPE html>');
    buffer.writeln('<html$dirAttr>');
    buffer.writeln('<head>');
    buffer.writeln('  <meta charset="UTF-8">');
    buffer.writeln('  <meta name="viewport" content="width=device-width, initial-scale=1.0">');
    buffer.writeln('  <title>${_xmlEscape(rawTitle)}</title>');
    buffer.writeln('  <style>');
    buffer.writeln('    :root { color-scheme: light; }');
    buffer.writeln('    body { max-width: 740px; margin: 2rem auto; padding: 0 1.25rem; font-family: "Noto Naskh Arabic", "Vazirmatn", "Noto Sans Arabic", Tahoma, Georgia, serif; font-size: 1.06rem; line-height: 1.9; color: #1b1b1b; background: #fbfaf7; direction: ${isRtlBook ? 'rtl' : 'ltr'}; }');
    buffer.writeln('    header { text-align: center; border-bottom: 1px solid #d8d2c7; padding-bottom: 1.2rem; margin-bottom: 2rem; }');
    buffer.writeln('    h1 { margin: 0 0 0.4rem; font-size: 1.75rem; color: #111; }');
    buffer.writeln('    .author { color: #666; font-size: 0.95rem; margin: 0; }');
    buffer.writeln('    section.chapter { margin-bottom: 2.2rem; }');
    buffer.writeln('    section.chapter + section.chapter { page-break-before: always; break-before: page; padding-top: 1.5rem; }');
    buffer.writeln('    h2.chapter-heading { text-align: center; margin: 1.4rem auto 0.8rem; padding-bottom: 0.45rem; border-bottom: 1px solid #ba8a42; width: 38%; font-size: 1.3rem; page-break-after: avoid; break-after: avoid; }');
    buffer.writeln('    p { margin: 0 0 0.95rem; text-align: justify; }');
    buffer.writeln('    .img-wrap { text-align: center; margin: 1.5rem 0; }');
    buffer.writeln('    .img-wrap img { max-width: 100%; height: auto; border-radius: 6px; border: 1px solid #dce0e6; }');
    buffer.writeln('    .img-caption { font-size: 0.85rem; color: #6b7280; text-align: center; margin-top: 0.35rem; }');
    buffer.writeln('    footer.footnotes { margin-top: 1.8rem; padding-top: 0.6rem; border-top: 0.5pt solid #a8adb6; font-size: 0.82rem; color: #5f646e; }');
    buffer.writeln('    @media print { body { background: #fff; margin: 0.65in auto; max-width: none; } section.chapter + section.chapter { page-break-before: always; break-before: page; } }');
    buffer.writeln('  </style>');
    buffer.writeln('</head>');
    buffer.writeln('<body$dirAttr>');
    buffer.writeln('  <header>');
    buffer.writeln('    <h1>${_xmlEscape(rawTitle)}</h1>');
    if (layout.author.trim().isNotEmpty && !_junkReleaseRegex.hasMatch(layout.author)) {
      buffer.writeln('    <p class="author">${_xmlEscape(cleanExportText(layout.author.trim(), isRtl: isRtlBook))}</p>');
    }
    buffer.writeln('  </header>');
    for (final chap in chapters) {
      buffer.writeln('  <section class="chapter">');
      if (chap.heading.isNotEmpty) {
        buffer.writeln('    <h2 class="chapter-heading">${_xmlEscape(chap.heading)}</h2>');
      }
      for (final item in chap.items) {
        if (item.text != null && item.text!.trim().isNotEmpty) {
          for (final para in item.text!.split(RegExp(r'\n\s*\n+'))) {
            final cleanPara = para.trim();
            if (cleanPara.isEmpty) continue;
            final blockRtl = isRtlBook || _containsRtl(cleanPara);
            final align = cleanPara.length < 42
                ? (blockRtl ? 'right' : 'left')
                : 'justify';
            buffer.writeln(
              '    <p dir="${blockRtl ? 'rtl' : 'ltr'}" style="text-align:$align">${_renderHtmlInlineFootnotes(_xmlEscape(cleanPara), rtl: blockRtl)}</p>',
            );
          }
        } else if (item.imgBytes != null && item.imgBytes!.isNotEmpty) {
          final mime = _detectImageMimeType(item.imgBytes!);
          final b64 = base64Encode(item.imgBytes!);
          buffer.writeln(
            '    <div class="img-wrap"><img src="data:$mime;base64,$b64" alt="${_xmlEscape(item.alt)}" />${item.caption.isNotEmpty ? '<p class="img-caption">${_xmlEscape(item.caption)}</p>' : ''}</div>',
          );
        }
      }
      if (chap.footnotes.isNotEmpty) {
        buffer.writeln('    <footer class="footnotes">');
        for (final fn in chap.footnotes) {
          final fnRtl = isRtlBook || _containsRtl(fn);
          final idMatch = RegExp(r'^([0-9۰-۹]+)\.').firstMatch(fn.trim());
          final rawDigits = idMatch?.group(1) ?? '';
          final fnIdNum = _parsePlaceholderKey(rawDigits);
          final idAttr = fnIdNum != null ? ' id="fn-$fnIdNum"' : '';
          buffer.writeln(
            '      <p$idAttr dir="${fnRtl ? 'rtl' : 'ltr'}" style="text-align:${fnRtl ? 'right' : 'left'}; margin:0.25rem 0;">${_xmlEscape(fn)}</p>',
          );
        }
        buffer.writeln('    </footer>');
      }
      buffer.writeln('  </section>');
    }
    buffer.writeln('</body>');
    buffer.writeln('</html>');
    return buffer.toString();
  }

  static List<_ExportChapter> _partitionChaptersForExport(
    DocumentLayout layout, {
    required bool isRtlBook,
    bool includeImages = false,
  }) {
    final flatBlocks = <TextBlock>[
      for (final p in layout.pages)
        for (final el in p.elements)
          if (el is TextBlock && el.text.trim().isNotEmpty) el,
    ];
    final markerKeysPresent = <int>{};
    for (final tb in flatBlocks) {
      for (final m in _imagePlaceholderRegex.allMatches(tb.text)) {
        final k = _parsePlaceholderKey(m.group(1));
        if (k != null) markerKeysPresent.add(k);
      }
    }

    final hasPageImages = layout.pages.any(
      (p) => p.elements.any((e) => e is ImageBlock && e.imageBytes.isNotEmpty),
    );
    final imgByKey = <int, ExtractedImage>{};
    final imgByAnchor = <int, List<ExtractedImage>>{};
    if (includeImages && !hasPageImages && layout.extractedImages.isNotEmpty) {
      for (int idx = 0; idx < layout.extractedImages.length; idx++) {
        final im = layout.extractedImages[idx];
        if (im.isCover ||
            ExtractedImage.isJunkImage(
              im.name,
              im.bytes.length,
              width: im.width,
              height: im.height,
            )) {
          continue;
        }
        final k = im.numericId ?? idx;
        if (markerKeysPresent.contains(k)) {
          imgByKey[k] = im;
        } else {
          imgByAnchor.putIfAbsent(im.afterBlockIndex, () => []).add(im);
        }
      }
    }

    final chapters = <_ExportChapter>[];
    String curHeading = '';
    var curItems = <({String? text, Uint8List? imgBytes, String alt, String caption})>[];
    var curFootnotes = <String>[];
    final placedMarkerKeys = <int>{};
    final recentRendered = <String>[];
    int exportFootnoteCounter = 1;

    void flushChapter() {
      if (curHeading.isNotEmpty || curItems.isNotEmpty || curFootnotes.isNotEmpty) {
        chapters.add(
          _ExportChapter(
            heading: curHeading,
            items: curItems,
            footnotes: curFootnotes,
          ),
        );
      }
      curHeading = '';
      curItems = [];
      curFootnotes = [];
    }

    if (includeImages && imgByAnchor[-1] != null) {
      for (final im in imgByAnchor[-1]!) {
        curItems.add((
          text: null,
          imgBytes: im.bytes,
          alt: im.name.isNotEmpty ? im.name : 'Image',
          caption: cleanExportText(im.caption, isRtl: isRtlBook),
        ));
      }
    }

    void addTextSegment(String segment, DocItemLabel label) {
      var cleaned = cleanExportText(
        segment.replaceAll(_imagePlaceholderRegex, '').trim(),
        isRtl: isRtlBook || _containsRtl(segment),
      );
      final fnRes = _extractFootnotes(
        cleaned,
        startingIndex: exportFootnoteCounter,
        inlineMarkerBuilder: _encodeFnMarker,
      );
      exportFootnoteCounter += fnRes.notes.length;
      cleaned = fnRes.body.trim();
      for (final n in fnRes.notes) {
        final noteRtl = isRtlBook || _containsRtl(n.note);
        final noteBody = cleanExportText(n.note, isRtl: noteRtl);
        if (noteBody.isNotEmpty) {
          final labelStr =
              noteRtl ? formatPdfPageNumber(n.index, rtl: true) : '${n.index}';
          curFootnotes.add('$labelStr. $noteBody');
        }
      }
      if (cleaned.isEmpty ||
          _junkReleaseRegex.hasMatch(cleaned) ||
          _punctuationOnlyRegex.hasMatch(cleaned)) {
        return;
      }
      final headingCandidate =
          cleaned.replaceAllMapped(_markdownHeaderRegex, (m) => m[1] ?? '').trim();
      final isHeading = isUniversalSectionHeading(headingCandidate, label: label) ||
          _markdownHeaderRegex.hasMatch(cleaned);
      if (isHeading) {
        if (curHeading.isNotEmpty || curItems.isNotEmpty || curFootnotes.isNotEmpty) {
          flushChapter();
        }
        curHeading = _renderPlainInlineFootnotes(headingCandidate, rtl: isRtlBook);
        return;
      }
      for (final para in splitDialogueParagraphs(cleaned)) {
        if (_isRecentDuplicate(para, recentRendered)) continue;
        _recordRecentBlock(para, recentRendered);
        curItems.add((text: para, imgBytes: null, alt: '', caption: ''));
      }
    }

    int blockCursor = 0;
    for (final page in layout.pages) {
      for (final el in page.elements) {
        if (el is TextBlock && el.text.trim().isNotEmpty) {
          final curIdx = blockCursor++;
          final raw = el.text;

          if (includeImages && _imagePlaceholderRegex.hasMatch(raw)) {
            int pos = 0;
            for (final m in _imagePlaceholderRegex.allMatches(raw)) {
              final before = raw.substring(pos, m.start);
              if (before.trim().isNotEmpty) addTextSegment(before, el.label);
              final k = _parsePlaceholderKey(m.group(1));
              final matched = k != null ? imgByKey[k] : null;
              if (matched != null && !placedMarkerKeys.contains(k)) {
                placedMarkerKeys.add(k!);
                curItems.add((
                  text: null,
                  imgBytes: matched.bytes,
                  alt: matched.name.isNotEmpty ? matched.name : 'Image',
                  caption: cleanExportText(matched.caption, isRtl: isRtlBook),
                ));
              }
              pos = m.end;
            }
            final tail = raw.substring(pos);
            if (tail.trim().isNotEmpty) addTextSegment(tail, el.label);
          } else {
            addTextSegment(raw, el.label);
          }

          if (includeImages && imgByAnchor[curIdx] != null) {
            for (final im in imgByAnchor[curIdx]!) {
              curItems.add((
                text: null,
                imgBytes: im.bytes,
                alt: im.name.isNotEmpty ? im.name : 'Image',
                caption: cleanExportText(im.caption, isRtl: isRtlBook),
              ));
            }
          }
        } else if (includeImages &&
            el is ImageBlock &&
            el.imageBytes.isNotEmpty &&
            el.selfRef != '#/cover') {
          curItems.add((
            text: null,
            imgBytes: el.imageBytes,
            alt: el.altText.isNotEmpty ? el.altText : 'Image',
            caption: '',
          ));
        }
      }
    }

    if (includeImages) {
      for (final entry in imgByAnchor.entries) {
        if (entry.key >= blockCursor) {
          for (final im in entry.value) {
            curItems.add((
              text: null,
              imgBytes: im.bytes,
              alt: im.name.isNotEmpty ? im.name : 'Image',
              caption: cleanExportText(im.caption, isRtl: isRtlBook),
            ));
          }
        }
      }
      for (final entry in imgByKey.entries) {
        if (!placedMarkerKeys.contains(entry.key)) {
          curItems.add((
            text: null,
            imgBytes: entry.value.bytes,
            alt: entry.value.name.isNotEmpty ? entry.value.name : 'Image',
            caption: cleanExportText(entry.value.caption, isRtl: isRtlBook),
          ));
        }
      }
    }

    flushChapter();
    return chapters;
  }

  static List<String> _splitLongParagraphForPdf(String text, int maxChars) {
    if (text.length <= maxChars) return [text];
    final result = <String>[];
    final sentences = text.split(RegExp(r'(?<=[.!?؟؛])\s+'));
    var buf = StringBuffer();
    for (final s in sentences) {
      if (buf.length + s.length + 1 > maxChars && buf.isNotEmpty) {
        result.add(buf.toString().trim());
        buf = StringBuffer(s);
      } else {
        if (buf.isNotEmpty) buf.write(' ');
        buf.write(s);
      }
    }
    if (buf.isNotEmpty) result.add(buf.toString().trim());
    return result.isEmpty ? [text] : result;
  }

  static List<_PdfVisualSegment> _buildRtlVisualSegments(String lineText) {
    final rawTokens = lineText
        .trim()
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .toList();
    if (rawTokens.isEmpty) return const [];

    final leadingRegex = RegExp(r'^([«»\(\)\[\]"“”\u0027‘،؛:]+)(.+)$');
    final trailingRegex = RegExp(r'^(.+?)([«»\(\)\[\]"“”\u0027’،؛:؟!]+)$');
    final trailingDotRegex = RegExp(r'^(.+?)(\.)$');
    final hasLatinRegex = RegExp(r'[A-Za-z]');
    final supSplitRegex = RegExp(r'([\u00B2\u00B3\u00B9\u2070\u2074-\u2079]+)');
    final supOnlyRegex = RegExp(r'^[\u00B2\u00B3\u00B9\u2070\u2074-\u2079]+$');
    final numericConnectorRegex = RegExp(r'^[\d۰-۹]+(?:[\-–/:][\d۰-۹]+)*$');

    bool hasRtl(String s) => _containsRtl(s);

    // Peel superscript runs & outer wrappers off tokens while tracking tight attachment (`gapBefore`).
    final atoms = <({String text, bool isLatin, bool isSuperscript, bool gapBefore, bool isNumBridge})>[];
    for (int i = 0; i < rawTokens.length; i++) {
      final rawTok = rawTokens[i];
      final pieces = <String>[];
      int cursor = 0;
      for (final sm in supSplitRegex.allMatches(rawTok)) {
        if (sm.start > cursor) {
          pieces.add(rawTok.substring(cursor, sm.start));
        }
        pieces.add(sm.group(0)!);
        cursor = sm.end;
      }
      if (cursor < rawTok.length) {
        pieces.add(rawTok.substring(cursor));
      }

      for (int pi = 0; pi < pieces.length; pi++) {
        var tok = pieces[pi];
        bool gap = pi == 0 ? (i > 0) : false;

        if (supOnlyRegex.hasMatch(tok)) {
          atoms.add((
            text: tok,
            isLatin: false,
            isSuperscript: true,
            gapBefore: gap,
            isNumBridge: false,
          ));
          continue;
        }

        if (hasLatinRegex.hasMatch(tok) && !hasRtl(tok)) {
          String lead = '';
          String trail = '';
          final lm = leadingRegex.firstMatch(tok);
          if (lm != null && hasLatinRegex.hasMatch(lm.group(2)!)) {
            lead = lm.group(1)!;
            tok = lm.group(2)!;
          }
          final tm = trailingRegex.firstMatch(tok);
          if (tm != null && hasLatinRegex.hasMatch(tm.group(1)!)) {
            tok = tm.group(1)!;
            trail = tm.group(2)!;
          } else {
            final dm = trailingDotRegex.firstMatch(tok);
            if (dm != null &&
                dm.group(1)!.length >= 2 &&
                !dm.group(1)!.contains('.') &&
                hasLatinRegex.hasMatch(dm.group(1)!)) {
              tok = dm.group(1)!;
              trail = '.';
            }
          }
          if (lead.isNotEmpty) {
            atoms.add((text: lead, isLatin: false, isSuperscript: false, gapBefore: gap, isNumBridge: false));
            gap = false;
          }
          atoms.add((text: tok, isLatin: true, isSuperscript: false, gapBefore: gap, isNumBridge: false));
          if (trail.isNotEmpty) {
            atoms.add((text: trail, isLatin: false, isSuperscript: false, gapBefore: false, isNumBridge: false));
          }
        } else {
          final isBridgeNum = numericConnectorRegex.hasMatch(tok) && !hasRtl(tok);
          atoms.add((
            text: tok,
            isLatin: false,
            isSuperscript: false,
            gapBefore: gap,
            isNumBridge: isBridgeNum,
          ));
        }
      }
    }

    final segments = <_PdfVisualSegment>[];
    int idx = 0;
    while (idx < atoms.length) {
      final a = atoms[idx];
      if (a.isSuperscript) {
        segments.add(
          _PdfVisualSegment(
            atoms: [a.text],
            isLtr: true,
            isSuperscript: true,
            gapBefore: a.gapBefore,
          ),
        );
        idx++;
        continue;
      }
      if (!a.isLatin) {
        segments.add(
          _PdfVisualSegment(
            atoms: [a.text],
            isLtr: false,
            isSuperscript: false,
            gapBefore: a.gapBefore,
          ),
        );
        idx++;
        continue;
      }

      // Accumulate maximal contiguous LTR English/Latin run (plus bridging numbers like "1933")
      final runAtoms = <String>[a.text];
      final bool firstGapBefore = a.gapBefore;
      idx++;
      while (idx < atoms.length) {
        final next = atoms[idx];
        if (!next.isSuperscript && next.isLatin) {
          runAtoms.add(next.text);
          idx++;
        } else if (!next.isSuperscript &&
            next.gapBefore &&
            next.isNumBridge &&
            idx + 1 < atoms.length &&
            atoms[idx + 1].isLatin) {
          runAtoms.add(next.text);
          idx++;
        } else {
          break;
        }
      }
      segments.add(
        _PdfVisualSegment(
          atoms: runAtoms,
          isLtr: true,
          isSuperscript: false,
          gapBefore: firstGapBefore,
        ),
      );
    }
    return segments;
  }

  static String _buildDocxRunsXml(
    String text, {
    required bool isBold,
    required bool isItalic,
    required bool rtl,
  }) {
    final buf = StringBuffer();
    String rPrXml({bool sup = false}) {
      final parts = <String>[
        if (isBold) '<w:b/>',
        if (isItalic) '<w:i/>',
        if (sup) '<w:vertAlign w:val="superscript"/><w:color w:val="5F646E"/>',
      ];
      return parts.isEmpty ? '' : '<w:rPr>${parts.join()}</w:rPr>';
    }

    int cursor = 0;
    for (final m in _inlineFootnoteTokenRegex.allMatches(text)) {
      if (m.start > cursor) {
        final seg = text.substring(cursor, m.start);
        buf.writeln('      <w:r>${rPrXml()}<w:t xml:space="preserve">${_xmlEscape(seg)}</w:t></w:r>');
      }
      final numVal = _decodeFnMarker(m.group(1)!) ?? 1;
      final label = rtl ? formatPdfPageNumber(numVal, rtl: true) : '$numVal';
      buf.writeln('      <w:r>${rPrXml(sup: true)}<w:t xml:space="preserve">$label</w:t></w:r>');
      cursor = m.end;
    }
    if (cursor < text.length) {
      final tail = text.substring(cursor);
      buf.writeln('      <w:r>${rPrXml()}<w:t xml:space="preserve">${_xmlEscape(tail)}</w:t></w:r>');
    }
    return buf.toString();
  }

  static String _xmlEscape(String text) {
    return text
        .replaceAll('&', '&amp;')
        .replaceAll('<', '&lt;')
        .replaceAll('>', '&gt;')
        .replaceAll('"', '&quot;')
        .replaceAll("'", '&apos;');
  }
}

class _PdfVisualSegment {
  final List<String> atoms;
  final bool isLtr;
  final bool isSuperscript;
  final bool gapBefore;

  const _PdfVisualSegment({
    required this.atoms,
    required this.isLtr,
    required this.isSuperscript,
    required this.gapBefore,
  });
}

class _ExportChapter {
  final String heading;
  final List<({String? text, Uint8List? imgBytes, String alt, String caption})>
      items;
  final List<String> footnotes;

  const _ExportChapter({
    required this.heading,
    required this.items,
    required this.footnotes,
  });
}

class _ParsedSfntTables {
  final Map<String, Uint8List> tables;
  final int numGlyphs;
  final int locaFmt;
  final int numHMetrics;
  final List<int> glyphOffsets;

  const _ParsedSfntTables({
    required this.tables,
    required this.numGlyphs,
    required this.locaFmt,
    required this.numHMetrics,
    required this.glyphOffsets,
  });

  int? gidForCodePoint(int cp) {
    final cmap = tables['cmap'];
    if (cmap == null || cmap.length < 4) return null;
    final bd = ByteData.sublistView(cmap);
    final nsub = bd.getUint16(2, Endian.big);
    for (int i = 0; i < nsub; i++) {
      final rec = 4 + i * 8;
      if (rec + 8 > cmap.length) break;
      final pid = bd.getUint16(rec, Endian.big);
      final eid = bd.getUint16(rec + 2, Endian.big);
      final subOff = bd.getUint32(rec + 4, Endian.big);
      final isUnicode = (pid == 3 && (eid == 1 || eid == 10)) ||
          (pid == 0 && (eid == 3 || eid == 4));
      if (!isUnicode || subOff + 6 > cmap.length) continue;
      final fmt = bd.getUint16(subOff, Endian.big);
      if (fmt == 4) {
        final segCount = bd.getUint16(subOff + 6, Endian.big) >> 1;
        final endsBase = subOff + 14;
        final startsBase = endsBase + segCount * 2 + 2;
        final deltasBase = startsBase + segCount * 2;
        final rangesBase = deltasBase + segCount * 2;
        if (rangesBase + segCount * 2 > cmap.length) continue;
        for (int s = 0; s < segCount; s++) {
          final endCode = bd.getUint16(endsBase + s * 2, Endian.big);
          final startCode = bd.getUint16(startsBase + s * 2, Endian.big);
          if (cp >= startCode && cp <= endCode) {
            final delta = bd.getInt16(deltasBase + s * 2, Endian.big);
            final ro = bd.getUint16(rangesBase + s * 2, Endian.big);
            if (ro == 0) {
              return (cp + delta) & 0xFFFF;
            }
            final glyphIdxOff =
                rangesBase + s * 2 + ro + (cp - startCode) * 2;
            if (glyphIdxOff + 2 <= cmap.length) {
              final val = bd.getUint16(glyphIdxOff, Endian.big);
              return val == 0 ? 0 : ((val + delta) & 0xFFFF);
            }
          }
        }
      } else if (fmt == 12 && subOff + 16 <= cmap.length) {
        final nGroups = bd.getUint32(subOff + 12, Endian.big);
        final gBase = subOff + 16;
        if (gBase + nGroups * 12 > cmap.length) continue;
        for (int g = 0; g < nGroups; g++) {
          final s = bd.getUint32(gBase + g * 12, Endian.big);
          final e = bd.getUint32(gBase + g * 12 + 4, Endian.big);
          final sg = bd.getUint32(gBase + g * 12 + 8, Endian.big);
          if (cp >= s && cp <= e) {
            return sg + (cp - s);
          }
        }
      }
    }
    return null;
  }
}
