import 'dart:convert';
import 'dart:developer' as dev;
import 'dart:io';
import 'dart:ui';
import 'dart:typed_data';
import 'dart:math' as math;

import 'package:archive/archive.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart' hide PdfDocument, PdfColor;
import 'package:pdf/widgets.dart' as pw;
import 'package:syncfusion_flutter_pdf/pdf.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import '../entities/document_element.dart';
import '../entities/document_content.dart';
import '../../../../core/services/persian_typography_engine.dart'
    show polishPersianTypography;

class LayoutExporter {
  static final Map<String, pw.Font> _fontCache = {};
  static final Map<String, String> _langToFont = {
    'fa': 'assets/fonts/NotoSansArabic-Regular.ttf',
    'ar': 'assets/fonts/NotoSansArabic-Regular.ttf',
    'he': 'assets/fonts/NotoSansHebrew.ttf',
    'ur': 'assets/fonts/NotoSansArabic-Regular.ttf',
    'ja': 'assets/fonts/NotoSansJP.ttf',
    'ko': 'assets/fonts/NotoSansKR.ttf',
    'zh': 'assets/fonts/NotoSansSC.ttf',
  };
  static final RegExp _footnoteRegex = RegExp(
    r'\[FOOTNOTE:\s*(.*?)\s*-\s*(.*?)\]',
  );
  static final RegExp _authorBioRegex = RegExp(
    r'(درباره\s*نویسنده|درباره‌ی\s*نویسنده|About\s*the\s*Author|About\s*Author|sobre\s*el\s*autor|a\s*propos\s*de\s*l.auteur|biography|author\s*bio)\b',
    caseSensitive: false,
  );
  // EPUB release/junk watermarks that should be silently dropped (never strip genuine story dates)
  static final RegExp _junkReleaseRegex = RegExp(
    r'(ePub\s*(base)?\s*r\d+(\.\d+)?|Titivillus|تیتیویلوس|z-?library|1lib(\.\w+)?|'
    r'(?:generated\s+by\s+|created\s+with\s+)?\bcalibre\s+\d+(?:\.\d+)*|'
    r'Editor\s*digital|Digital\s*editor|ویرایشگر\s*دیجیتال|'
    r'Diseño\s*de\s*cubierta|Cover\s*design|طراحی\s*جلد|'
    r'^\s*[\d\./-]+\s*(تیتیویلوس|Titivillus)\s*|'
    r'(تیتیویلوس|Titivillus)\s*[\d\./-]+|'
    r'پایه\s*r\d+(\.\d+)?)',
    caseSensitive: false,
  );
  // Sentence-ending punctuation (including Arabic/Persian)
  static final RegExp _sentenceEndRegex = RegExp(
    r'[.!؟،؛:”"…\.\u061F\u061B\u06D4\u203C]$',
  );
  // Dialogue/quote/opening markers at start of a block
  static final RegExp _dialogueStartRegex = RegExp(
    r'^[«"\u201C\u201E\u2014\u2013\u2022\u060C\u061B-]',
  );
  static final RegExp _markdownBoldRegex = RegExp(r'\*\*(.*?)\*\*');
  static final RegExp _markdownItalicRegex = RegExp(r'\*(.*?)\*');
  static final RegExp _markdownHeaderRegex = RegExp(r'^#{1,6}\s+(.*)');
  static final RegExp _explicitChapterRegex = RegExp(
    r'^(فصل|بخش|قسمت|گفتار|باب|مبحث|دفتر|chapter|part|section|act|book)\b',
    caseSensitive: false,
  );
  static final RegExp _punctuationOnlyRegex = RegExp(
    r'^[\s\|\-—_«»\.\*#~،؛:!?؟]+$',
  );

  /// Checks if text contains RTL characters (Arabic, Persian, Hebrew, etc.)
  static bool _containsRtl(String text) {
    return RegExp(
      r'[\u0600-\u06FF\u0750-\u077F\u08A0-\u08FF\uFB50-\uFDFF\uFE70-\uFEFF]',
    ).hasMatch(text);
  }

  /// Returns the font asset path for a given language code.
  static String _fontPathForLanguage(String languageCode) {
    final lower = languageCode.toLowerCase();
    if (_langToFont.containsKey(lower)) {
      return _langToFont[lower]!;
    }
    // Check if any stored key contains this language
    for (final entry in _langToFont.entries) {
      if (entry.key.contains(lower) || lower.contains(entry.key)) {
        return entry.value;
      }
    }
    return 'assets/fonts/Lora-Regular.ttf';
  }

  /// Loads a font from assets, caching by asset path.
  static Future<pw.Font> _loadFont(String assetPath) async {
    if (_fontCache.containsKey(assetPath)) {
      return _fontCache[assetPath]!;
    }
    try {
      final data = await rootBundle.load(assetPath);
      final font = pw.Font.ttf(data);
      _fontCache[assetPath] = font;
      return font;
    } catch (e, st) {
      dev.log('Failed to load font $assetPath: $e\n$st', level: 900);
      // Fallback to Lora for Latin glyphs
      final fallbackPath = 'assets/fonts/Lora-Regular.ttf';
      if (assetPath == fallbackPath) rethrow;
      return _loadFont(fallbackPath);
    }
  }

  /// Resolves appropriate fonts based on layout content and language.
  /// Returns (primaryFont, latinFallbackFont).
  static Future<(pw.Font primary, pw.Font fallback)> _resolveFonts(
    DocumentLayout layout,
    String? aiForeword,
  ) async {
    // Determine the dominant language from layout or foreword
    String primaryLang = 'en';
    if (layout.defaultDirection == 'rtl') {
      primaryLang = 'fa';
    }
    if (aiForeword != null && _containsRtl(aiForeword)) {
      primaryLang = 'fa';
    }
    // Check first few text blocks for language hint
    for (final block in layout.allTextBlocks.take(5)) {
      if (block.language.isNotEmpty &&
          _langToFont.containsKey(block.language.toLowerCase())) {
        primaryLang = block.language.toLowerCase();
        break;
      }
    }

    final fontAsset = _fontPathForLanguage(primaryLang);
    final primaryFont = await _loadFont(fontAsset);
    final latinFont = await _loadFont('assets/fonts/Lora-Regular.ttf');
    return (primaryFont, latinFont);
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

  /// Paragraph-style merge: groups consecutive TextBlock elements that share
  /// identical font size and boldness into one combined string.
  /// Deduplicates only truly identical or >=92%-word-overlapping consecutive blocks.
  /// NEVER merges two blocks when the first ends with sentence punctuation or
  /// the second starts with a dialogue/quote marker.
  static List<_ParaGroup> _mergeParagraphs(List<DocumentElement> elements) {
    final result = <_ParaGroup>[];
    String? lastKey;
    StringBuffer? buf;
    double? lastSize;
    bool? lastBold;
    String? lastTextBlockText;
    String? lastCleanText;
    int groupSourceCount = 0;

    for (final element in elements) {
      if (element is! TextBlock || element.text.trim().isEmpty) continue;
      if (_punctuationOnlyRegex.hasMatch(element.text.trim())) continue;

      // Skip genuine identical/92%-token-overlapping consecutive duplicate blocks only
      if (_isNearDuplicate(element.text, lastTextBlockText)) {
        continue;
      }
      lastTextBlockText = element.text;
      final cleanCurrent = element.text.trim();

      final isBold = _markdownBoldRegex.hasMatch(element.text);
      final key = '${element.fontSize}_${isBold}';

      final prevEndedSentence = lastCleanText != null && _sentenceEndRegex.hasMatch(lastCleanText);
      final currStartsDialogue = _dialogueStartRegex.hasMatch(cleanCurrent);
      final prevIsFullParagraph = (lastCleanText?.length ?? 0) >= 90;

      final shouldSplit = lastKey != key || lastSize != element.fontSize || lastBold != isBold
          || prevEndedSentence || currStartsDialogue || prevIsFullParagraph;

      if (shouldSplit) {
        if (buf != null) {
          result.add(_ParaGroup(lastKey!, buf.toString(), groupSourceCount));
        }
        lastKey = key;
        lastSize = element.fontSize;
        lastBold = isBold;
        buf = StringBuffer(element.text);
        lastCleanText = cleanCurrent;
        groupSourceCount = 1;
      } else {
        buf!.write('\n${element.text}');
        lastCleanText = cleanCurrent;
        groupSourceCount++;
      }
    }
    if (buf != null) {
      result.add(_ParaGroup(lastKey!, buf.toString(), groupSourceCount));
    }
    return result;
  }

  /// Lays out a chapter opening: optional metadata author subtitle → main title → accent line.
  /// NEVER consumes story paragraphs as subtitle lines. Returns yOffset after accent line.
  static double _layoutChapterOpening({
    required dynamic graphics,
    required double pageWidth,
    required double leftMargin,
    required double rightMargin,
    required double contentWidth,
    required double startY,
    required List<String> headingTexts,
    required bool effectiveRtl,
    required Uint8List arabicFontData,
    required Uint8List latinFontData,
    String? authorText,
  }) {
    var y = startY;
    if (y < 82.0) y = 82.0;

    if (headingTexts.isEmpty) return y;

    final String? subtitleText = (authorText != null &&
            authorText.trim().isNotEmpty &&
            !_junkReleaseRegex.hasMatch(authorText))
        ? authorText.trim()
        : null;
    final String mainTitleText = headingTexts
        .map((h) => h.replaceAll(RegExp(r'^#{1,6}\s*'), '').trim())
        .where((h) => h.isNotEmpty)
        .join(' — ');

    if (mainTitleText.isEmpty) return y;

    // Draw optional document metadata author centered in muted gray 12pt
    if (subtitleText != null) {
      final subRtl = _containsRtl(subtitleText);
      final subtitleFont = subRtl
          ? PdfTrueTypeFont(arabicFontData, 12)
          : PdfTrueTypeFont(latinFontData, 12);
      graphics.drawString(
        subtitleText,
        subtitleFont,
        brush: PdfSolidBrush(PdfColor(115, 115, 115)),
        bounds: Rect.fromLTWH(leftMargin, y, contentWidth, 24),
        format: PdfStringFormat(
          alignment: PdfTextAlignment.center,
          textDirection: subRtl ? PdfTextDirection.rightToLeft : PdfTextDirection.leftToRight,
        ),
      );
      y += 22.0;
    }

    // Draw main heading centered in 20pt Bold deep black with safe measured height
    final titleRtl = _containsRtl(mainTitleText);
    final titleF = titleRtl
        ? PdfTrueTypeFont(arabicFontData, 20, style: PdfFontStyle.bold)
        : PdfTrueTypeFont(latinFontData, 20, style: PdfFontStyle.bold);
    final measured = titleF.measureString(
      mainTitleText,
      layoutArea: Size(contentWidth, 400),
      format: PdfStringFormat(
        alignment: PdfTextAlignment.center,
        textDirection: titleRtl ? PdfTextDirection.rightToLeft : PdfTextDirection.leftToRight,
        wordWrap: PdfWordWrapType.word,
      ),
    );
    final drawH = math.max(30.0, measured.height + 8.0);
    graphics.drawString(
      mainTitleText,
      titleF,
      brush: PdfSolidBrush(PdfColor(20, 20, 20)),
      bounds: Rect.fromLTWH(leftMargin, y, contentWidth, drawH),
      format: PdfStringFormat(
        alignment: PdfTextAlignment.center,
        textDirection: titleRtl ? PdfTextDirection.rightToLeft : PdfTextDirection.leftToRight,
        wordWrap: PdfWordWrapType.word,
      ),
    );
    y += drawH + 4.0;

    // Draw chapter accent line directly under the title
    graphics.drawLine(
      PdfPen(PdfColor(45, 45, 45), width: 0.85),
      Offset(leftMargin, y),
      Offset(pageWidth - rightMargin, y),
    );
    y += 22.0;

    return y;
  }

    /// Exports a DocumentLayout to PDF using the pdf package with MultiPage.
  /// Respects layout.defaultDirection for RTL/LTR layout.
  /// When share is true, opens the system share sheet after saving.
  /// Saves to [getTemporaryDirectory]; use exportPdfBytes + FilePicker for
  /// user-chosen save locations.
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

  /// Generates PDF bytes using syncfusion_flutter_pdf for proper RTL/Arabic
  /// shaping support. Uses NotoSansArabic-Regular.ttf as primary font with
  /// Lora-Regular.ttf for Latin blocks & clean ASCII page numbers. Handles pagination by
  /// adding new pages when content exceeds page bounds.
  static String formatPdfPageNumber(int pageNumber) => '$pageNumber';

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
    // Auto-detect RTL from translated content
    final allText = layout.allTextBlocks.map((b) => b.text).join(' ');
    final effectiveRtl = isRtl || _containsRtl(allText);

    // Load fonts for syncfusion — combined Latin+Arabic via NotoSansArabic (Vazirmatn-based)
    final arabicFontData = await _loadFontBytes('assets/fonts/NotoSansArabic-Regular.ttf');
    final loraFontData = await _loadFontBytes('assets/fonts/Lora-Regular.ttf');

    final document = PdfDocument();
    document.pageSettings.margins.all = 0;

    // Book layout constants — clean paragraph spacing (9pt) & safe footer buffer
    const double leftMargin = 62.0;
    const double rightMargin = 62.0;
    const double topMargin = 82.0;
    const double bottomMargin = 78.0;
    const double paragraphSpacing = 9.0;
    // Running header: title at y=44, no line underneath
    const double headerY = 44.0;
    // Bottom rule + page number — dynamically calculated from page size below
    double footerRuleY = 740.0;
    double footerNumY = 752.0;

    // Add a temporary page to get page size, then remove it if not needed
    document.pages.add();
    final pageSize = document.pages[0].getClientSize();
    final pageWidth = pageSize.width;
    final pageHeight = pageSize.height;
    final contentWidth = pageWidth - leftMargin - rightMargin;

    // Dynamically calculate footer positions based on actual page height
    footerRuleY = pageHeight - 54.0;
    footerNumY = pageHeight - 42.0;

    // Font sizes (page numbers use verified Latin font so ASCII digits render crisp 1..8)
    final bodyFontRegular = PdfTrueTypeFont(arabicFontData, 12.5);
    final bodyFontBold = PdfTrueTypeFont(arabicFontData, 12.5, style: PdfFontStyle.bold);
    final headingFont = PdfTrueTypeFont(arabicFontData, 16.5, style: PdfFontStyle.bold);
    final titleFont = PdfTrueTypeFont(arabicFontData, 20.0, style: PdfFontStyle.bold);
    final headerFont = PdfTrueTypeFont(arabicFontData, 9.5);
    final footerFont = PdfTrueTypeFont(loraFontData, 10.0);
    final latinBodyFont = PdfTrueTypeFont(loraFontData, 12.5);
    final latinBodyBold = PdfTrueTypeFont(loraFontData, 12.5, style: PdfFontStyle.bold);
    final latinHeadingFont = PdfTrueTypeFont(loraFontData, 16.5, style: PdfFontStyle.bold);

    // Clean book title for header
    String bookTitle = layout.title;
    if (bookTitle.isEmpty) {
      bookTitle = 'Translation';
    }
    // Remove .pdf/.epub/.docx extensions and non-greedy parenthetical tags
    bookTitle = bookTitle.replaceAll(RegExp(r'\.(pdf|epub|docx?|txt|cbz|cbr)$', caseSensitive: false), '');
    bookTitle = bookTitle.replaceAll(RegExp(r'\s*\(.*?\)\s*'), ' ').trim();
    if (bookTitle.length > 40) {
      bookTitle = bookTitle.substring(0, 40) + '...';
    }

    // Add foreword page if present
    if (aiForeword != null && aiForeword.trim().isNotEmpty) {
      final forewordPage = document.pages.add();
      final fg = forewordPage.graphics;
      const double m = 72.0;

      final forewordTitle = isRtl ? 'پیشگفتار' : 'Foreword';
      fg.drawString(
        forewordTitle,
        isRtl ? titleFont : latinHeadingFont,
        brush: PdfBrushes.black,
        bounds: Rect.fromLTWH(m, 40, pageWidth - m * 2, 50),
        format: PdfStringFormat(
          textDirection: isRtl ? PdfTextDirection.rightToLeft : PdfTextDirection.leftToRight,
          alignment: PdfTextAlignment.center,
        ),
      );

      fg.drawString(
        aiForeword,
        isRtl ? bodyFontRegular : latinBodyFont,
        brush: PdfBrushes.black,
        bounds: Rect.fromLTWH(m, 100, pageWidth - m * 2, pageHeight - 120),
        format: PdfStringFormat(
          textDirection: isRtl ? PdfTextDirection.rightToLeft : PdfTextDirection.leftToRight,
        ),
      );
    }

    // Start content on the first page (already added above for page size)
    var currentPage = document.pages[0];
    var graphics = currentPage.graphics;
    double yOffset = topMargin;

    // Track whether we've rendered a chapter/title opening on current page
    bool chapterOpeningRendered = false;
    int totalInputBlocks = 0;
    int totalRenderedBlocks = 0;
    final recentRenderedParagraphs = <String>[];

    // Process each source page separately, preserving original page layout
    for (int pageIdx = 0; pageIdx < layout.pages.length; pageIdx++) {
      onProgress?.call(pageIdx + 1, layout.pages.length);
      if (pageIdx > 0) {
        await Future<void>.delayed(Duration.zero);
      }
      final page = layout.pages[pageIdx];

      // Skip empty pages
      final hasText = page.elements.any(
        (e) => e is TextBlock && e.text.trim().isNotEmpty,
      );
      final hasImage = page.elements.any((e) => e is ImageBlock && e.imageBytes.isNotEmpty);
      if (!hasText && !hasImage) {
        continue;
      }

      // Collect ONLY genuine short non-sentence headings (never normal story sentences)
      final firstTextBlocks = page.elements.whereType<TextBlock>().toList();
      final headingBlocks = firstTextBlocks.where((b) {
        final t = b.text.trim();
        if (t.isEmpty || t.length > 100) return false;
        final endsSentence = RegExp(r'[.!?؟،؛:…]$').hasMatch(t);
        if (b.label == DocItemLabel.title || b.label == DocItemLabel.sectionHeader) {
          return !endsSentence;
        }
        if (_markdownHeaderRegex.hasMatch(t)) return true;
        if (_explicitChapterRegex.hasMatch(t) && t.length <= 60) return true;
        if (b.fontSize >= 17.0 && !endsSentence) return true;
        return false;
      }).toList();

      // Filter out release/junk blocks (ePub metadata, z-library, etc.)
      final cleanHeadings = headingBlocks
          .where((b) => !_junkReleaseRegex.hasMatch(b.text))
          .toList();

      // Detect dedicated image pages & manga panels
      final imageBlocks = page.elements
          .whereType<ImageBlock>()
          .where((e) => e.imageBytes.isNotEmpty)
          .toList();
      final textBlocks = page.elements
          .whereType<TextBlock>()
          .where((e) =>
              e.text.trim().isNotEmpty &&
              !_junkReleaseRegex.hasMatch(e.text) &&
              !_punctuationOnlyRegex.hasMatch(e.text.trim()))
          .toList();
      totalInputBlocks += textBlocks.length;
      final isImageOnlyPage = imageBlocks.isNotEmpty && textBlocks.isEmpty;
      final isMangaPage = layout.sourceFormat == 'cbz' ||
          layout.sourceFormat == 'image' ||
          (imageBlocks.isNotEmpty && textBlocks.length <= 4);

      // Determine if this page should start a chapter opening
      final hasChapterHeading = cleanHeadings.isNotEmpty && !chapterOpeningRendered;

      // Start fresh page if dedicated image, chapter heading, or far down the page
      if (pageIdx > 0 &&
          (isImageOnlyPage || hasChapterHeading || ((pageHeight - bottomMargin) - yOffset < 100.0))) {
        currentPage = document.pages.add();
        graphics = currentPage.graphics;
        yOffset = topMargin;
      } else if (pageIdx > 0 && yOffset > topMargin) {
        yOffset += 14.0;
      }

      if (hasChapterHeading) {
        chapterOpeningRendered = true;

        // Layout chapter opening using metadata author + genuine headings only
        final headingTexts = cleanHeadings.map((b) => b.text.trim()).toList();
        yOffset = _layoutChapterOpening(
          graphics: graphics,
          pageWidth: pageWidth,
          leftMargin: leftMargin,
          rightMargin: rightMargin,
          contentWidth: contentWidth,
          startY: yOffset,
          headingTexts: headingTexts,
          effectiveRtl: effectiveRtl,
          arabicFontData: arabicFontData,
          latinFontData: loraFontData,
          authorText: pageIdx == 0 ? layout.author : null,
        );
        totalRenderedBlocks += cleanHeadings.length;
      } else {
        chapterOpeningRendered = false;
      }

      // Elements to render (filter out headings rendered by _layoutChapterOpening)
      final elementsToRender = hasChapterHeading
          ? page.elements.where((e) => !cleanHeadings.contains(e)).toList()
          : page.elements;

      // Group consecutive text blocks into paragraphs while preserving ImageBlock reading order
      final itemsToRender = <_PdfContentItem>[];
      var pendingTextBlocks = <DocumentElement>[];

      void flushPendingText() {
        if (pendingTextBlocks.isNotEmpty) {
          final groups = _mergeParagraphs(pendingTextBlocks);
          for (final g in groups) {
            itemsToRender.add(_PdfTextItem(g));
          }
          pendingTextBlocks = <DocumentElement>[];
        }
      }

      for (final el in elementsToRender) {
        if (el is TextBlock) {
          pendingTextBlocks.add(el);
        } else if (el is ImageBlock && el.imageBytes.isNotEmpty) {
          flushPendingText();
          itemsToRender.add(_PdfImageItem(el));
        }
      }
      flushPendingText();

      bool authorBioRendered = false;

      for (final item in itemsToRender) {
        if (item is _PdfImageItem) {
          try {
            final img = PdfBitmap(item.block.imageBytes);
            final naturalW = img.width.toDouble();
            final naturalH = img.height.toDouble();

            if (naturalW > 0 && naturalH > 0) {
              final maxWidth = contentWidth;
              final maxHeight = isImageOnlyPage
                  ? (pageHeight - topMargin - bottomMargin) * 0.82
                  : (isMangaPage
                      ? (pageHeight - topMargin - bottomMargin) * 0.68
                      : (pageHeight - topMargin - bottomMargin) * 0.65);

              final maxScale = math.min(maxWidth / naturalW, maxHeight / naturalH);
              final scale = (naturalW > maxWidth || naturalH > maxHeight)
                  ? maxScale
                  : (isImageOnlyPage ? maxScale : math.min(maxScale, 1.0));

              final drawW = naturalW * scale;
              final drawH = naturalH * scale;

              const double imgPadding = 12.0;

              if ((pageHeight - bottomMargin) - yOffset < drawH + imgPadding * 2) {
                currentPage = document.pages.add();
                graphics = currentPage.graphics;
                yOffset = topMargin;
              }

              final drawX = leftMargin + (contentWidth - drawW) / 2.0;

              yOffset += imgPadding;
              graphics.drawImage(
                img,
                Rect.fromLTWH(drawX, yOffset, drawW, drawH),
              );
              yOffset += drawH + imgPadding;
            }
          } catch (e) {
            dev.log('Failed to render ImageBlock in PDF export: $e');
          }
          continue;
        }

        final group = (item as _PdfTextItem).group;
        final rawText = group.text;

        // Safe footnote marker stripping (no mutating indices)
        final bool isHeader = _markdownHeaderRegex.hasMatch(rawText.trim());
        String displayText = rawText
            .replaceAll(_footnoteRegex, '')
            .replaceAllMapped(_markdownHeaderRegex, (m) => m[1] ?? '')
            .replaceAllMapped(_markdownBoldRegex, (m) => m[1] ?? '')
            .replaceAllMapped(_markdownItalicRegex, (m) => m[1] ?? '')
            .replaceAll('\r', '')
            .trim();

        // Clean leftover PDF kerning artifacts & apply Persian typography polish
        displayText = displayText.replaceAllMapped(
          RegExp(r'\b([B-HJ-Z])\s+([a-z]{1,})\b'),
          (m) => '${m[1]}${m[2]}',
        );
        displayText = displayText.replaceAllMapped(
          RegExp(r'\b([A-Z]{2,})\s+s\b'),
          (m) => '${m[1]}s',
        );
        displayText = polishPersianTypography(displayText);

        if (displayText.isEmpty ||
            _junkReleaseRegex.hasMatch(displayText) ||
            _punctuationOnlyRegex.hasMatch(displayText)) {
          continue;
        }

        // Determine per-paragraph text direction strictly from block characters
        final bool blockIsRtl = _containsRtl(displayText);

        // Section divider & Author Biography detection
        final isAuthorBio = !authorBioRendered && _authorBioRegex.hasMatch(displayText);
        if (isAuthorBio) {
          authorBioRendered = true;

          if (yOffset > topMargin + 20.0) {
            yOffset += 16.0;
            if ((pageHeight - bottomMargin) - yOffset < 75.0) {
              currentPage = document.pages.add();
              graphics = currentPage.graphics;
              yOffset = topMargin;
            } else {
              graphics.drawString(
                '✦   ✦   ✦',
                bodyFontRegular,
                brush: PdfBrushes.darkGray,
                bounds: Rect.fromLTWH(leftMargin, yOffset, contentWidth, 22),
                format: PdfStringFormat(alignment: PdfTextAlignment.center),
              );
              yOffset += 26.0;
            }
          }

          final hasSubheadInText = displayText.startsWith('درباره نویسنده') ||
              displayText.startsWith('درباره‌ی نویسنده') ||
              displayText.toLowerCase().startsWith('about the author');
          if (!hasSubheadInText) {
            final bioHeaderFont = blockIsRtl ? headingFont : latinHeadingFont;
            graphics.drawString(
              blockIsRtl ? 'درباره نویسنده' : 'About the Author',
              bioHeaderFont,
              brush: PdfBrushes.black,
              bounds: Rect.fromLTWH(leftMargin, yOffset, contentWidth, 26),
              format: PdfStringFormat(
                alignment: blockIsRtl ? PdfTextAlignment.right : PdfTextAlignment.left,
                textDirection: blockIsRtl ? PdfTextDirection.rightToLeft : PdfTextDirection.leftToRight,
              ),
            );
            yOffset += 28.0;
          }
        }

        // Parse the style key
        final parts = group.key.split('_');
        final fontSize = double.tryParse(parts[0]) ?? 12.5;
        final isBold = parts.length > 1 && parts[1] == 'true';
        final isTitleOrHeading = isHeader || fontSize > 15.0;

        // Choose font based on whether text contains RTL characters and styling
        final blockFont = blockIsRtl
            ? (isTitleOrHeading
                ? headingFont
                : (isBold ? bodyFontBold : bodyFontRegular))
            : (isTitleOrHeading
                ? latinHeadingFont
                : (isBold ? latinBodyBold : latinBodyFont));

        // Pre-draw page break check: if remaining space is < 36pt, start a new page
        if ((pageHeight - bottomMargin) - yOffset < 36.0) {
          currentPage = document.pages.add();
          graphics = currentPage.graphics;
          yOffset = topMargin;
        }

        // Preserve blank-line paragraph breaks (\n\n) cleanly with 9pt spacing between paragraphs
        final subParagraphs = displayText
            .split(RegExp(r'\n\s*\n+'))
            .map((p) => p.replaceAll(RegExp(r'\s*\n\s*'), ' ').trim())
            .where((p) => p.isNotEmpty)
            .toList();
        if (subParagraphs.isEmpty) continue;

        final Rect pageContentBounds = Rect.fromLTWH(
          leftMargin,
          topMargin,
          contentWidth,
          pageHeight - topMargin - bottomMargin,
        );

        final textFormat = PdfStringFormat(
          alignment: blockIsRtl ? PdfTextAlignment.right : PdfTextAlignment.left,
          textDirection: blockIsRtl ? PdfTextDirection.rightToLeft : PdfTextDirection.leftToRight,
          lineSpacing: 7.0,
          paragraphIndent: 0.0,
          wordWrap: PdfWordWrapType.word,
        );

        PdfLayoutResult? drawChunk(String chunkText) {
          final el = PdfTextElement(
            text: chunkText,
            font: blockFont,
            brush: PdfBrushes.black,
            format: textFormat,
          );
          var res = el.draw(
            page: currentPage,
            bounds: Rect.fromLTWH(
              leftMargin,
              yOffset,
              contentWidth,
              math.max(20.0, pageHeight - bottomMargin - yOffset),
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
            res = el.draw(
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

        bool drewAnyForGroup = false;
        for (final subPara in subParagraphs) {
          if (_isRecentDuplicate(subPara, recentRenderedParagraphs)) {
            continue;
          }
          if ((pageHeight - bottomMargin) - yOffset < 36.0) {
            currentPage = document.pages.add();
            graphics = currentPage.graphics;
            yOffset = topMargin;
          }
          final primaryResult = drawChunk(subPara);
          if (primaryResult != null) {
            drewAnyForGroup = true;
            _recordRecentBlock(subPara, recentRenderedParagraphs);
          } else {
            // Safeguard: split oversized single paragraph into bounded sub-chunks so zero text is lost
            final safeChunks = _splitLongParagraphForPdf(subPara, 900);
            bool drewSub = false;
            for (final subChunk in safeChunks) {
              if (drawChunk(subChunk) != null) {
                drewSub = true;
              }
            }
            if (drewSub) {
              drewAnyForGroup = true;
              _recordRecentBlock(subPara, recentRenderedParagraphs);
            }
          }
        }
        if (drewAnyForGroup) {
          totalRenderedBlocks += group.sourceBlockCount;
        }

        // Render footnotes separately
        for (final match in _footnoteRegex.allMatches(rawText)) {
          final footnoteText = '${match.group(1)}: ${match.group(2)}';
          final fnIsRtl = _containsRtl(footnoteText);
          final footnoteFont = fnIsRtl
              ? PdfTrueTypeFont(arabicFontData, 9)
              : PdfTrueTypeFont(loraFontData, 9);
          final footnoteFormat = PdfStringFormat(
            alignment: fnIsRtl ? PdfTextAlignment.right : PdfTextAlignment.left,
            textDirection: fnIsRtl ? PdfTextDirection.rightToLeft : PdfTextDirection.leftToRight,
          );

          if (yOffset + 15 > pageHeight - bottomMargin) {
            currentPage = document.pages.add();
            graphics = currentPage.graphics;
            yOffset = topMargin;
          }

          graphics.drawString(
            footnoteText,
            footnoteFont,
            brush: PdfBrushes.black,
            bounds: Rect.fromLTWH(
              leftMargin + 16,
              yOffset,
              contentWidth - 16,
              pageHeight - yOffset - bottomMargin,
            ),
            format: footnoteFormat,
          );
          yOffset += 18.0;
        }
      }

      // If this was an image-only page (e.g. Cover), advance to fresh page for text
      if (isImageOnlyPage && pageIdx + 1 < layout.pages.length) {
        currentPage = document.pages.add();
        graphics = currentPage.graphics;
        yOffset = topMargin;
      }
    }

    dev.log(
      'PDF Export parity audit: inputBlocks=$totalInputBlocks renderedBlocks=$totalRenderedBlocks',
      name: 'LayoutExporter',
    );
    assert(totalRenderedBlocks <= totalInputBlocks);

    // Ensure at least one page exists
    if (document.pages.count == 0) {
      document.pages.add();
    }

    // Post-processing: add running header (metadata ONLY — never consume body text blocks) + page numbers
    final int totalPages = document.pages.count;
    final String cleanMetaTitle = layout.title
        .replaceAll(RegExp(r'\.(pdf|epub|docx?|txt|cbz|cbr)$', caseSensitive: false), '')
        .replaceAll(RegExp(r'\s*\(.*?\)\s*'), ' ')
        .trim();
    final String cleanMetaAuthor = layout.author.trim();
    String headerDisplayText = cleanMetaTitle.isNotEmpty
        ? (cleanMetaAuthor.isNotEmpty && !_junkReleaseRegex.hasMatch(cleanMetaAuthor)
            ? '$cleanMetaTitle — $cleanMetaAuthor'
            : cleanMetaTitle)
        : (cleanMetaAuthor.isNotEmpty ? cleanMetaAuthor : 'Translation');
    headerDisplayText = headerDisplayText
        .replaceAll(RegExp(r'\s*\|\s*'), ' — ')
        .replaceAll(RegExp(r'—+'), '—')
        .trim();
    if (headerDisplayText.length > 52) {
      headerDisplayText = '${headerDisplayText.substring(0, 52)}...';
    }
    final bool headerIsRtl = _containsRtl(headerDisplayText);

    for (int i = 0; i < totalPages; i++) {
      if (i > 0 && i % 10 == 0) {
        await Future<void>.delayed(Duration.zero);
      }
      final page = document.pages[i];
      final pg = page.graphics;

      // Running header strictly aligned to header text's own LTR/RTL direction
      final headerFormat = PdfStringFormat(
        textDirection: headerIsRtl ? PdfTextDirection.rightToLeft : PdfTextDirection.leftToRight,
        alignment: headerIsRtl ? PdfTextAlignment.right : PdfTextAlignment.left,
      );
      pg.drawString(
        headerDisplayText,
        headerFont,
        brush: PdfSolidBrush(PdfColor(135, 135, 135)),
        bounds: Rect.fromLTWH(
          leftMargin,
          headerY,
          contentWidth,
          18,
        ),
        format: headerFormat,
      );

      // Bottom rule: thin light-gray line across content width
      pg.drawLine(
        PdfPen(PdfColor(200, 200, 200), width: 0.5),
        Offset(leftMargin, footerRuleY),
        Offset(pageWidth - rightMargin, footerRuleY),
      );

      // Page number: clean ASCII digits (1, 2, 3...) via verified Latin font
      // so 7 and 8 never render as V and A.
      final int pageNumber = i + 1;
      final String pageNumText = formatPdfPageNumber(pageNumber);
      pg.drawString(
        pageNumText,
        footerFont,
        brush: PdfSolidBrush(PdfColor(100, 100, 100)),
        bounds: Rect.fromLTWH(
          leftMargin,
          footerNumY,
          contentWidth,
          18,
        ),
        format: PdfStringFormat(
          alignment: PdfTextAlignment.center,
          textDirection: PdfTextDirection.leftToRight,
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
    final isRtl = direction == 'rtl' || layout.defaultDirection == 'rtl';
    final dirAttr = isRtl ? ' w:bidiVisual="1"' : '';

    final buffer = StringBuffer();
    buffer.writeln('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>');
    buffer.writeln('<w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"$dirAttr>');
    buffer.writeln('  <w:body>');

    for (final page in layout.pages) {
      if (layout.pages.length > 1) {
        buffer.writeln('    <w:p>');
        buffer.writeln('      <w:r>');
        buffer.writeln('        <w:t>--- Page ${page.pageNumber} ---</w:t>');
        buffer.writeln('      </w:r>');
        buffer.writeln('    </w:p>');
      }
      for (final element in page.elements) {
        if (element is TextBlock && element.text.trim().isNotEmpty) {
          final lines = element.text.split('\n');
          for (final line in lines) {
            final trimmed = line.trim();
            if (trimmed.isEmpty) continue;

            final headerMatch = _markdownHeaderRegex.firstMatch(trimmed);
            if (headerMatch != null) {
              final level = (RegExp(r'^#+').firstMatch(trimmed)?.group(0)?.length ?? 1).clamp(1, 6);
              final heading = trimmed.replaceAll(RegExp(r'^#{1,6}\s*'), '');
              buffer.writeln('    <w:p>');
              buffer.writeln('      <w:pPr><w:pStyle w:val="Heading$level"/></w:pPr>');
              buffer.writeln('      <w:r>');
              buffer.writeln('        <w:t>${_xmlEscape(heading)}</w:t>');
              buffer.writeln('      </w:r>');
              buffer.writeln('    </w:p>');
            } else {
              var text = trimmed;
              final isBold = _markdownBoldRegex.hasMatch(text);
              final isItalic = _markdownItalicRegex.hasMatch(text);
              text = text.replaceAllMapped(_markdownBoldRegex, (m) => m[1] ?? '');
              text = text.replaceAllMapped(_markdownItalicRegex, (m) => m[1] ?? '');

              buffer.writeln('    <w:p>');
              if (isRtl || _containsRtl(text)) {
                buffer.writeln('      <w:pPr><w:bidi/></w:pPr>');
              }
              buffer.writeln('      <w:r>');
              if (isBold && isItalic) {
                buffer.writeln('        <w:rPr><w:b/><w:i/></w:rPr>');
              } else if (isBold) {
                buffer.writeln('        <w:rPr><w:b/></w:rPr>');
              } else if (isItalic) {
                buffer.writeln('        <w:rPr><w:i/></w:rPr>');
              }
              buffer.writeln('        <w:t xml:space="preserve">${_xmlEscape(text)}</w:t>');
              buffer.writeln('      </w:r>');
              buffer.writeln('    </w:p>');
            }
          }
        }
      }
    }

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

    // Build non-empty chapter XHTML files with 1-based numbering and CSS
    final chapters = <String>[];
    for (int pi = 0; pi < layout.pages.length; pi++) {
      final page = layout.pages[pi];
      final hasContent = page.elements.any(
        (e) =>
            (e is TextBlock && e.text.trim().isNotEmpty) ||
            (e is ImageBlock && e.imageBytes.isNotEmpty),
      );
      if (!hasContent && layout.pages.length > 1) continue;
      final pageNum = chapters.length + 1;
      final pageHtml = _buildPageXhtml(layout.title, page, pageNum);
      final pageBytes = utf8.encode(pageHtml);
      final fileName = 'chapter_$pageNum.xhtml';
      archive.add(ArchiveFile('OEBPS/$fileName', pageBytes.length, pageBytes));
      chapters.add(fileName);
    }

    // Ensure at least one chapter exists
    if (chapters.isEmpty) {
      final fallbackHtml = _buildPageXhtml(
        layout.title,
        PageLayout(pageNumber: 1, elements: []),
        1,
      );
      final bytes = utf8.encode(fallbackHtml);
      archive.add(ArchiveFile('OEBPS/chapter_1.xhtml', bytes.length, bytes));
      chapters.add('chapter_1.xhtml');
    }

    // OEBPS/nav.xhtml (required for valid EPUB 3 navigation document)
    final navContent = _buildNavXhtml(layout.title, chapters, isRtlBook);
    final navBytes = utf8.encode(navContent);
    archive.add(ArchiveFile('OEBPS/nav.xhtml', navBytes.length, navBytes));

    // OEBPS/content.opf
    final opfContent = _buildOpf(layout.title, layout.author, chapters, isRtlBook);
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
      ncxBuffer.writeln('    <navPoint id="navPoint-$num" playOrder="$num">');
      ncxBuffer.writeln('      <navLabel><text>Page $num</text></navLabel>');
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

  static String _buildNavXhtml(String title, List<String> chapters, bool isRtl) {
    final dirAttr = isRtl ? ' dir="rtl" lang="fa"' : ' lang="en"';
    final displayTitle = title.isNotEmpty ? title : 'Translation';
    final buffer = StringBuffer();
    buffer.writeln('<?xml version="1.0" encoding="UTF-8"?>');
    buffer.writeln('<!DOCTYPE html>');
    buffer.writeln('<html xmlns="http://www.w3.org/1999/xhtml" xmlns:epub="http://www.idpf.org/2007/ops"$dirAttr>');
    buffer.writeln('<head><title>${_xmlEscape(displayTitle)}</title></head>');
    buffer.writeln('<body>');
    buffer.writeln('  <nav epub:type="toc" id="toc">');
    buffer.writeln('    <h1>${_xmlEscape(displayTitle)}</h1>');
    buffer.writeln('    <ol>');
    for (int i = 0; i < chapters.length; i++) {
      buffer.writeln('      <li><a href="${chapters[i]}">Page ${i + 1}</a></li>');
    }
    buffer.writeln('    </ol>');
    buffer.writeln('  </nav>');
    buffer.writeln('</body>');
    buffer.writeln('</html>');
    return buffer.toString();
  }

  static String _buildPageXhtml(String title, PageLayout page, int pageNum) {
    final hasRtl = _containsRtl(page.elements.expand((e) => e is TextBlock ? [e.text] : []).join(' '));
    final dirAttr = hasRtl ? ' dir="rtl"' : '';
    final langAttr = hasRtl ? ' lang="fa"' : '';

    final buffer = StringBuffer();
    buffer.writeln('<?xml version="1.0" encoding="UTF-8"?>');
    buffer.writeln('<!DOCTYPE html>');
    buffer.writeln('<html xmlns="http://www.w3.org/1999/xhtml"$dirAttr$langAttr>');
    buffer.writeln('<head>');
    buffer.writeln('  <title>Page $pageNum</title>');
    buffer.writeln('  <style>');
    buffer.writeln('    body { font-family: "Vazirmatn", "Noto Sans Arabic", Tahoma, serif; margin: 1.2em; line-height: 1.85; }');
    buffer.writeln('    h1 { text-align: center; margin-bottom: 1.2em; }');
    if (hasRtl) {
      buffer.writeln('    p { direction: rtl; text-align: right; margin: 0.7em 0; }');
    }
    buffer.writeln('  </style>');
    buffer.writeln('</head>');
    buffer.writeln('<body>');
    if (pageNum == 1 && title.isNotEmpty) {
      buffer.writeln('  <h1>${_xmlEscape(title)}</h1>');
    }
    String? lastText;
    for (final element in page.elements) {
      if (element is TextBlock && element.text.trim().isNotEmpty) {
        final text = element.text.trim();
        if (_junkReleaseRegex.hasMatch(text) || _punctuationOnlyRegex.hasMatch(text)) {
          continue;
        }
        // Skip near-duplicate consecutive text blocks
        if (_isNearDuplicate(text, lastText)) {
          continue;
        }
        lastText = text;
        for (final para in text.split(RegExp(r'\n\s*\n+'))) {
          final cleanPara = para.trim();
          if (cleanPara.isEmpty) continue;
          final paraRtl = _containsRtl(cleanPara);
          final paraDir = paraRtl ? ' dir="rtl"' : ' dir="ltr"';
          buffer.writeln('  <p$paraDir>${_xmlEscape(cleanPara)}</p>');
        }
      } else if (element is ImageBlock && element.imageBytes.isNotEmpty) {
        final mime = _detectImageMimeType(element.imageBytes);
        final b64 = base64Encode(element.imageBytes);
        buffer.writeln('  <div style="text-align:center; margin:1em 0;"><img src="data:$mime;base64,$b64" alt="${_xmlEscape(element.altText.isNotEmpty ? element.altText : "Image")}" style="max-width:100%; height:auto;" /></div>');
      }
    }
    buffer.writeln('</body>');
    buffer.writeln('</html>');
    return buffer.toString();
  }

  static String _buildOpf(String title, String author, List<String> chapters, [bool isRtl = false]) {
    final buffer = StringBuffer();
    buffer.writeln('<?xml version="1.0" encoding="UTF-8"?>');
    buffer.writeln('<package xmlns="http://www.idpf.org/2007/opf" unique-identifier="id" version="3.0">');
    buffer.writeln('  <metadata xmlns:dc="http://purl.org/dc/elements/1.1/">');
    buffer.writeln('    <dc:title>${_xmlEscape(title.isNotEmpty ? title : "Translation")}</dc:title>');
    if (author.isNotEmpty) {
      buffer.writeln('    <dc:creator>${_xmlEscape(author)}</dc:creator>');
    }
    buffer.writeln('    <dc:language>${isRtl ? "fa" : "en"}</dc:language>');
    buffer.writeln('    <dc:identifier id="id">holkimanyus-${DateTime.now().millisecondsSinceEpoch}</dc:identifier>');
    buffer.writeln('  </metadata>');
    buffer.writeln('  <manifest>');
    buffer.writeln('    <item id="nav" href="nav.xhtml" media-type="application/xhtml+xml" properties="nav"/>');
    buffer.writeln('    <item id="ncx" href="toc.ncx" media-type="application/x-dtbncx+xml"/>');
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

  /// Extracts text from a DocumentLayout as Markdown.
  static String toMarkdown(DocumentLayout layout) {
    final buffer = StringBuffer();
    if (layout.title.isNotEmpty && !_junkReleaseRegex.hasMatch(layout.title)) {
      buffer.writeln('# ${layout.title}');
      buffer.writeln();
    }
    for (final page in layout.pages) {
      for (final element in page.elements) {
        if (element is TextBlock && element.text.isNotEmpty) {
          final t = element.text.trim();
          if (!_junkReleaseRegex.hasMatch(t) && !_punctuationOnlyRegex.hasMatch(t)) {
            buffer.writeln(element.text);
            buffer.writeln();
          }
        }
      }
    }
    return buffer.toString();
  }

  /// Extracts text and images from a DocumentLayout as a standalone printable RTL/LTR HTML web book.
  static String toHtml(DocumentLayout layout) {
    final allText = layout.allTextBlocks.map((b) => b.text).join(' ');
    final bool isRtlBook = layout.defaultDirection == 'rtl' || _containsRtl(allText);
    final rawTitle = layout.title.isNotEmpty && !_junkReleaseRegex.hasMatch(layout.title)
        ? layout.title
        : 'Translated Book';
    final dirAttr = isRtlBook ? ' dir="rtl" lang="fa"' : ' dir="ltr" lang="en"';

    final buffer = StringBuffer();
    buffer.writeln('<!DOCTYPE html>');
    buffer.writeln('<html$dirAttr>');
    buffer.writeln('<head>');
    buffer.writeln('  <meta charset="UTF-8">');
    buffer.writeln('  <meta name="viewport" content="width=device-width, initial-scale=1.0">');
    buffer.writeln('  <title>${_xmlEscape(rawTitle)}</title>');
    buffer.writeln('  <style>');
    buffer.writeln('    :root { color-scheme: light; }');
    buffer.writeln('    body { max-width: 740px; margin: 2rem auto; padding: 0 1.25rem; font-family: "Vazirmatn", "Noto Naskh Arabic", "Noto Sans Arabic", Tahoma, Georgia, serif; font-size: 1.08rem; line-height: 1.95; color: #1b1b1b; background: #fbfaf7; }');
    buffer.writeln('    header { text-align: center; border-bottom: 1px solid #d8d2c7; padding-bottom: 1.2rem; margin-bottom: 2rem; }');
    buffer.writeln('    h1 { margin: 0 0 0.4rem; font-size: 1.75rem; color: #111; }');
    buffer.writeln('    .author { color: #666; font-size: 0.95rem; margin: 0; }');
    buffer.writeln('    p { margin: 0 0 0.95rem; text-align: ${isRtlBook ? 'right' : 'left'}; }');
    buffer.writeln('    .img-wrap { text-align: center; margin: 1.5rem 0; }');
    buffer.writeln('    .img-wrap img { max-width: 100%; height: auto; border-radius: 6px; }');
    buffer.writeln('    .page-sep { border: 0; border-top: 1px dashed #e2ddd3; margin: 1.5rem 0; }');
    buffer.writeln('    @media print { body { background: #fff; margin: 0.5in auto; max-width: none; } .page-sep { border: none; margin: 0.8rem 0; } }');
    buffer.writeln('  </style>');
    buffer.writeln('</head>');
    buffer.writeln('<body>');
    buffer.writeln('  <header>');
    buffer.writeln('    <h1>${_xmlEscape(rawTitle)}</h1>');
    if (layout.author.trim().isNotEmpty && !_junkReleaseRegex.hasMatch(layout.author)) {
      buffer.writeln('    <p class="author">${_xmlEscape(layout.author.trim())}</p>');
    }
    buffer.writeln('  </header>');
    for (int pi = 0; pi < layout.pages.length; pi++) {
      final page = layout.pages[pi];
      if (pi > 0) {
        buffer.writeln('  <hr class="page-sep" />');
      }
      for (final element in page.elements) {
        if (element is TextBlock && element.text.trim().isNotEmpty) {
          final t = element.text.trim();
          if (!_junkReleaseRegex.hasMatch(t) && !_punctuationOnlyRegex.hasMatch(t)) {
            for (final para in t.split(RegExp(r'\n\s*\n+'))) {
              final cleanPara = para.trim();
              if (cleanPara.isEmpty) continue;
              final blockRtl = _containsRtl(cleanPara);
              buffer.writeln('  <p dir="${blockRtl ? 'rtl' : 'ltr'}" style="text-align:${blockRtl ? 'right' : 'left'}">${_xmlEscape(cleanPara)}</p>');
            }
          }
        } else if (element is ImageBlock && element.imageBytes.isNotEmpty) {
          final mime = _detectImageMimeType(element.imageBytes);
          final b64 = base64Encode(element.imageBytes);
          buffer.writeln('  <div class="img-wrap"><img src="data:$mime;base64,$b64" alt="${_xmlEscape(element.altText)}" /></div>');
        }
      }
    }
    buffer.writeln('</body>');
    buffer.writeln('</html>');
    return buffer.toString();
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

  static String _xmlEscape(String text) {
    return text
        .replaceAll('&', '&amp;')
        .replaceAll('<', '&lt;')
        .replaceAll('>', '&gt;')
        .replaceAll('"', '&quot;')
        .replaceAll("'", '&apos;');
  }
}

/// Helper class for grouped paragraph data.
class _ParaGroup {
  final String key;
  final String text;
  final int sourceBlockCount;
  const _ParaGroup(this.key, this.text, [this.sourceBlockCount = 1]);
}

abstract class _PdfContentItem {}

class _PdfTextItem extends _PdfContentItem {
  final _ParaGroup group;
  _PdfTextItem(this.group);
}

class _PdfImageItem extends _PdfContentItem {
  final ImageBlock block;
  _PdfImageItem(this.block);
}
