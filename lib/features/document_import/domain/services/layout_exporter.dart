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
    show polishPersianTypography, sanitizePdfRenderText;

class LayoutExporter {
  static final RegExp _footnoteRegex = RegExp(
    r'\[FOOTNOTE:\s*(.*?)\s*-\s*(.*?)\]',
  );
  static final RegExp _imagePlaceholderRegex = RegExp(
    r'\[\[\s*IMAGE[_\-\s]*([0-9۰-۹٠-٩]+)\s*\]\]',
    caseSensitive: false,
  );
  static final RegExp _romanNumeralHeadingRegex = RegExp(
    r'^(?=[IVXLCDM]{1,6}$)M{0,2}(CM|CD|D?C{0,3})(XC|XL|L?X{0,3})(IX|IV|V?I{0,3})$',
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

  static String formatPdfPageNumber(int pageNumber) => '$pageNumber';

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

    // Load literary Naskh (Persian body), Sans Bold (Persian chapter headings),
    // Lora (Latin body/page numbers), and PlayfairDisplay Bold (Roman numerals/Latin titles).
    final naskhBodyData = await _loadFontBytesWithFallback(
      'assets/fonts/NotoNaskhArabic-Regular.ttf',
      'assets/fonts/NotoSansArabic-Regular.ttf',
    );
    final sansRegularData =
        await _loadFontBytes('assets/fonts/NotoSansArabic-Regular.ttf');
    final sansBoldData = await _loadFontBytesWithFallback(
      'assets/fonts/NotoSansArabic-Bold.ttf',
      'assets/fonts/NotoSansArabic-Regular.ttf',
    );
    final loraFontData = await _loadFontBytes('assets/fonts/Lora-Regular.ttf');
    final playfairBoldData = await _loadFontBytesWithFallback(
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
    final chapterHeadingBoldPureRtl = PdfTrueTypeFont(sansBoldData, 14.0);
    final chapterHeadingBoldMixedRtl =
        PdfTrueTypeFont(sansRegularData, 14.0, style: PdfFontStyle.bold);
    final page1TitleFont =
        PdfTrueTypeFont(sansRegularData, 16.0, style: PdfFontStyle.bold);
    final authorSubFont = PdfTrueTypeFont(naskhBodyData, 9.5);
    final headerFont = PdfTrueTypeFont(naskhBodyData, 8.0);
    final captionFontRtl =
        PdfTrueTypeFont(naskhBodyData, 8.5, style: PdfFontStyle.italic);
    final footnoteFontRtl = PdfTrueTypeFont(naskhBodyData, 8.0);

    final latinBodyFont = PdfTrueTypeFont(loraFontData, 10.2);
    final latinChapterHeadingFont = PdfTrueTypeFont(playfairBoldData, 14.0);
    final romanHeadingFont = PdfTrueTypeFont(playfairBoldData, 16.0);
    final latinPage1TitleFont = PdfTrueTypeFont(playfairBoldData, 16.0);
    final latinAuthorSubFont = PdfTrueTypeFont(loraFontData, 9.5);
    final latinHeaderFont = PdfTrueTypeFont(loraFontData, 8.0);
    final captionFontLtr =
        PdfTrueTypeFont(loraFontData, 8.5, style: PdfFontStyle.italic);
    final footnoteFontLtr = PdfTrueTypeFont(loraFontData, 8.0);
    final footerFont = PdfTrueTypeFont(loraFontData, 9.0);

    PdfFont selectRtlHeadingFont(String text) {
      return RegExp(r'[A-Za-z0-9]').hasMatch(text)
          ? chapterHeadingBoldMixedRtl
          : chapterHeadingBoldPureRtl;
    }

    // Clean book title for Page 1 title block and subtle pages 2+ running header
    String cleanBookTitle = cleanPdfText(
      layout.title
          .replaceAll(
            RegExp(r'\.(pdf|epub|docx?|txt|md|srt|vtt|cbz|cbr)$', caseSensitive: false),
            '',
          )
          .replaceAll(RegExp(r'\s*\(.*?\)\s*'), ' '),
    ).trim();
    if (_junkReleaseRegex.hasMatch(cleanBookTitle)) {
      cleanBookTitle = '';
    }
    // If Page 1 starts with a translated short doc Title (e.g. "تخم‌مرغ") while metadata title is still English,
    // use the translated title when RTL is active so running header matches the book language.
    if (effectiveRtl && !_containsRtl(cleanBookTitle) && layout.pages.isNotEmpty) {
      final firstBlocks = layout.pages.first.elements.whereType<TextBlock>();
      if (firstBlocks.isNotEmpty) {
        final b = firstBlocks.first;
        final t = b.text.trim();
        final words = t.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).length;
        if (b.label == DocItemLabel.title &&
            t.isNotEmpty &&
            t.length <= 40 &&
            words <= 6 &&
            _containsRtl(t) &&
            !RegExp(r'[.!?؟،؛]').hasMatch(t)) {
          cleanBookTitle = t;
        }
      }
    }
    if (cleanBookTitle.isEmpty) {
      cleanBookTitle = effectiveRtl ? 'ترجمه کتاب' : 'Translation';
    }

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

    final pageFootnotes = <PdfPage, List<String>>{};

    double calcFootnotesReserve(PdfPage page) {
      final list = pageFootnotes[page];
      if (list == null || list.isEmpty) return 0.0;
      double total = 10.0; // separator gap + 0.5pt line
      for (final fn in list) {
        final fnRtl = _containsRtl(fn);
        final fnFont = fnRtl ? footnoteFontRtl : footnoteFontLtr;
        final m = fnFont.measureString(
          fn,
          layoutArea: Size(contentWidth, 240),
          format: PdfStringFormat(
            alignment: fnRtl ? PdfTextAlignment.right : PdfTextAlignment.left,
            textDirection: fnRtl
                ? PdfTextDirection.rightToLeft
                : PdfTextDirection.leftToRight,
            lineSpacing: 3.0,
            wordWrap: PdfWordWrapType.word,
          ),
        );
        total += m.height + 2.5;
      }
      return total + 4.0;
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
        forewordRtl ? selectRtlHeadingFont(fTitle) : latinChapterHeadingFont,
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

    // 3. Minimalist Book Title + Author + ONE thin divider ONLY on the title page (Page 1 or Page 2 after Cover)
    final titleRtl = _containsRtl(cleanBookTitle);
    final tFont = titleRtl ? page1TitleFont : latinPage1TitleFont;
    final tFormat = PdfStringFormat(
      alignment: PdfTextAlignment.center,
      textDirection: titleRtl ? PdfTextDirection.rightToLeft : PdfTextDirection.leftToRight,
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

    final cleanAuthor = cleanPdfText(layout.author).trim();
    if (cleanAuthor.isNotEmpty && !_junkReleaseRegex.hasMatch(cleanAuthor)) {
      final aRtl = _containsRtl(cleanAuthor);
      graphics.drawString(
        cleanAuthor,
        aRtl ? authorSubFont : latinAuthorSubFont,
        brush: footerBrush,
        bounds: Rect.fromLTWH(leftMargin, yOffset, contentWidth, 16),
        format: PdfStringFormat(
          alignment: PdfTextAlignment.center,
          textDirection: aRtl ? PdfTextDirection.rightToLeft : PdfTextDirection.leftToRight,
        ),
      );
      yOffset += 18.0;
    }

    yOffset += 4.0;
    graphics.drawLine(
      PdfPen(PdfColor(209, 213, 219), width: 0.7),
      Offset(leftMargin, yOffset),
      Offset(pageWidth - rightMargin, yOffset),
    );
    yOffset += 18.0;

    int totalInputBlocks = 0;
    int totalRenderedBlocks = 0;
    int globalBlockIndex = 0;
    final placedMarkerKeys = <int>{};
    final recentRenderedParagraphs = <String>[
      cleanBookTitle.replaceAll(RegExp(r'\s+'), ' ').trim(),
    ];

    final Rect pageContentBounds = Rect.fromLTWH(
      leftMargin,
      topMargin,
      contentWidth,
      pageHeight - topMargin - bottomMargin,
    );

    bool drawProseOrHeadingSegment(
      String segmentRaw, {
      required DocItemLabel elLabel,
    }) {
      String displayText = segmentRaw
          .replaceAll(_footnoteRegex, '')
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
      displayText = polishPersianTypography(displayText);
      displayText = cleanPdfText(displayText);

      if (displayText.isEmpty ||
          _junkReleaseRegex.hasMatch(displayText) ||
          _punctuationOnlyRegex.hasMatch(displayText)) {
        return false;
      }

      final subParagraphs = splitDialogueParagraphs(displayText);
      if (subParagraphs.isEmpty) return false;

      final bool isSingleLineRoman =
          subParagraphs.length == 1 && isRomanNumeralHeading(subParagraphs.first);
      final bool isExplicitChap =
          subParagraphs.length == 1 && isExplicitChapterHeading(subParagraphs.first);
      final bool isMarkedSection = subParagraphs.length == 1 &&
          elLabel == DocItemLabel.sectionHeader &&
          subParagraphs.first.length <= 80 &&
          !subParagraphs.first.contains('\n');
      final bool useChapterHeadingStyle =
          isSingleLineRoman || isExplicitChap || isMarkedSection;

      bool drewAnyForSegment = false;
      for (final rawSubPara in subParagraphs) {
        final subPara = cleanPdfText(rawSubPara).trim();
        if (subPara.isEmpty) continue;
        if (!useChapterHeadingStyle &&
            _isRecentDuplicate(subPara, recentRenderedParagraphs)) {
          continue;
        }

        final bool blockIsRtl = _containsRtl(subPara);
        final PdfFont blockFont = isSingleLineRoman
            ? romanHeadingFont
            : (blockIsRtl
                ? (useChapterHeadingStyle
                    ? selectRtlHeadingFont(subPara)
                    : bodyFontRegular)
                : (useChapterHeadingStyle
                    ? latinChapterHeadingFont
                    : latinBodyFont));

        if (useChapterHeadingStyle) {
          if (currentEffectiveBottom() - yOffset < 95.0) {
            currentPage = document.pages.add();
            graphics = currentPage.graphics;
            yOffset = topMargin;
          } else if (yOffset > topMargin + 14.0) {
            yOffset += 12.0;
          }
          final hFmt = PdfStringFormat(
            alignment: PdfTextAlignment.center,
            textDirection: blockIsRtl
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
          final drawH = math.max(20.0, hSize.height + 4.0);
          graphics.drawString(
            subPara,
            blockFont,
            brush: darkInkBrush,
            bounds: Rect.fromLTWH(leftMargin, yOffset, contentWidth, drawH),
            format: hFmt,
          );
          yOffset += drawH + 5.0;
          final sepW = isSingleLineRoman
              ? math.min(96.0, contentWidth * 0.30)
              : math.min(136.0, contentWidth * 0.44);
          final sepStart = leftMargin + (contentWidth - sepW) / 2.0;
          graphics.drawLine(
            warmDividerPen,
            Offset(sepStart, yOffset),
            Offset(sepStart + sepW, yOffset),
          );
          yOffset += 14.0;
          drewAnyForSegment = true;
          continue;
        }

        final bool useJustify = subPara.length >= 42 || subPara.contains('\n');
        final PdfTextAlignment proseAlign = useJustify
            ? PdfTextAlignment.justify
            : (blockIsRtl ? PdfTextAlignment.right : PdfTextAlignment.left);

        final textFormat = PdfStringFormat(
          alignment: proseAlign,
          textDirection: blockIsRtl
              ? PdfTextDirection.rightToLeft
              : PdfTextDirection.leftToRight,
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
            _stripImagePlaceholders(rawText.replaceAll(_footnoteRegex, '')),
          ).trim();
          final hasMarkers = _imagePlaceholderRegex.hasMatch(rawText);
          if (cleanedCheck.isNotEmpty || hasMarkers) {
            if (cleanedCheck.isNotEmpty &&
                !_junkReleaseRegex.hasMatch(cleanedCheck) &&
                !_punctuationOnlyRegex.hasMatch(cleanedCheck)) {
              totalInputBlocks++;
            }

            bool blockDrew = false;
            if (!hasMarkers) {
              blockDrew = drawProseOrHeadingSegment(rawText, elLabel: el.label);
            } else {
              int cursor = 0;
              for (final m in _imagePlaceholderRegex.allMatches(rawText)) {
                final before = rawText.substring(cursor, m.start);
                if (before.trim().isNotEmpty) {
                  if (drawProseOrHeadingSegment(before, elLabel: el.label)) {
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
                if (drawProseOrHeadingSegment(tail, elLabel: el.label)) {
                  blockDrew = true;
                }
              }
            }

            if (blockDrew) {
              totalRenderedBlocks++;
            }

            // Collect footnotes for bottom-of-page rendering (never inline mid-page)
            for (final match in _footnoteRegex.allMatches(rawText)) {
              var fnText = cleanPdfText('${match.group(1)}. ${match.group(2)}');
              if (_containsRtl(fnText)) {
                fnText = cleanPdfText(polishPersianTypography(fnText));
              }
              if (fnText.trim().isEmpty) continue;
              pageFootnotes.putIfAbsent(currentPage, () => []).add(fnText);
              // If reserved bottom footnote area would collide with drawn body text, move note cleanly to next page
              if (yOffset > currentEffectiveBottom() - 2.0) {
                pageFootnotes[currentPage]!.removeLast();
                currentPage = document.pages.add();
                graphics = currentPage.graphics;
                yOffset = topMargin;
                pageFootnotes.putIfAbsent(currentPage, () => []).add(fnText);
              }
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

    // Post-processing: subtle centered Endymion running header, bottom-of-page footnotes
    // under a thin 0.5pt divider rule, and crisp centered page numbers.
    final int totalPages = document.pages.count;
    final int titlePageIdx = (hasCoverPage ? 1 : 0) + (hasForeword ? 1 : 0);
    String headerDisplayText = cleanPdfText(cleanBookTitle);
    if (headerDisplayText.length > 48) {
      headerDisplayText = '${headerDisplayText.substring(0, 48)}...';
    }
    final bool headerIsRtl = _containsRtl(headerDisplayText);

    for (int i = 0; i < totalPages; i++) {
      if (i > 0 && i % 10 == 0) {
        await Future<void>.delayed(Duration.zero);
      }
      if (hasCoverPage && i == 0) continue; // Keep Cover spotless

      final page = document.pages[i];
      final pg = page.graphics;

      if (i > titlePageIdx) {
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
        final firstIsRtl = _containsRtl(notes.first);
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
          final fnRtl = _containsRtl(fn);
          final fnFont = fnRtl ? footnoteFontRtl : footnoteFontLtr;
          final fnFmt = PdfStringFormat(
            alignment:
                fnRtl ? PdfTextAlignment.right : PdfTextAlignment.left,
            textDirection: fnRtl
                ? PdfTextDirection.rightToLeft
                : PdfTextDirection.leftToRight,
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

      final String pageNumText = formatPdfPageNumber(hasCoverPage ? i : (i + 1));
      pg.drawString(
        pageNumText,
        footerFont,
        brush: footerBrush,
        bounds: Rect.fromLTWH(leftMargin, footerNumY, contentWidth, 16),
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

  static Future<Uint8List> _loadFontBytesWithFallback(
    String primaryAssetPath,
    String fallbackAssetPath,
  ) async {
    try {
      return await _loadFontBytes(primaryAssetPath);
    } catch (_) {
      return _loadFontBytes(fallbackAssetPath);
    }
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
          final lines = _stripImagePlaceholders(element.text).split('\n');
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

    // Group non-cover extractedImages by anchor if pages don't already contain inline ImageBlocks
    final hasAnyPageImageBlock = layout.pages.any(
      (p) => p.elements.any((e) => e is ImageBlock && e.imageBytes.isNotEmpty),
    );
    final epubInlineByAnchor = <int, List<ExtractedImage>>{};
    if (!hasAnyPageImageBlock && layout.extractedImages.isNotEmpty) {
      for (final img in layout.extractedImages) {
        if (img.isCover ||
            ExtractedImage.isJunkImage(
              img.name,
              img.bytes.length,
              width: img.width,
              height: img.height,
            )) {
          continue;
        }
        epubInlineByAnchor.putIfAbsent(img.afterBlockIndex, () => []).add(img);
      }
    }

    // Build non-empty chapter XHTML files with 1-based numbering and CSS
    int globalEpubTextIdx = 0;
    for (int pi = 0; pi < layout.pages.length; pi++) {
      final page = layout.pages[pi];
      final hasContent = page.elements.any(
        (e) =>
            (e is TextBlock && e.text.trim().isNotEmpty) ||
            (e is ImageBlock && e.imageBytes.isNotEmpty),
      );
      if (!hasContent && layout.pages.length > 1) continue;

      final List<DocumentElement> effectiveElems;
      if (epubInlineByAnchor.isEmpty) {
        effectiveElems = page.elements;
      } else {
        effectiveElems = <DocumentElement>[];
        if (pi == 0 && epubInlineByAnchor[-1] != null) {
          for (final preImg in epubInlineByAnchor[-1]!) {
            effectiveElems.add(
              DocumentElement.imageBlock(
                imageBytes: preImg.bytes,
                mimeType: preImg.mimeType,
                altText: preImg.name,
              ),
            );
          }
        }
        for (final el in page.elements) {
          effectiveElems.add(el);
          if (el is TextBlock) {
            final imgs = epubInlineByAnchor[globalEpubTextIdx];
            if (imgs != null) {
              for (final im in imgs) {
                effectiveElems.add(
                  DocumentElement.imageBlock(
                    imageBytes: im.bytes,
                    mimeType: im.mimeType,
                    altText: im.name,
                  ),
                );
              }
            }
            globalEpubTextIdx++;
          }
        }
      }

      final pageNum = chapters.length + 1;
      final pageHtml = _buildPageXhtml(
        layout.title,
        page.copyWith(elements: effectiveElems),
        pageNum,
      );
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
        final text = _stripImagePlaceholders(element.text);
        if (text.isEmpty ||
            _junkReleaseRegex.hasMatch(text) ||
            _punctuationOnlyRegex.hasMatch(text)) {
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
          final t = _stripImagePlaceholders(element.text);
          if (t.isNotEmpty &&
              !_junkReleaseRegex.hasMatch(t) &&
              !_punctuationOnlyRegex.hasMatch(t)) {
            buffer.writeln(t);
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
          final t = _stripImagePlaceholders(element.text);
          if (t.isNotEmpty &&
              !_junkReleaseRegex.hasMatch(t) &&
              !_punctuationOnlyRegex.hasMatch(t)) {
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
