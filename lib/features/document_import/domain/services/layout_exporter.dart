import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart';
import 'package:flutter/services.dart';

import '../entities/document_element.dart';
import '../entities/document_content.dart';
import '../../../translation/domain/entities/translation_job.dart';

class LayoutExporter {
  static final Map<double, PdfFont> _cachedPersianFonts = {};
  static final Map<double, PdfFont> _cachedBoldFonts = {};
  static final RegExp _footnoteRegex = RegExp(
    r'\[FOOTNOTE:\s*(.*?)\s*-\s*(.*?)\]',
  );
  static final RegExp _markdownBoldRegex = RegExp(r'\*\*(.*?)\*\*');
  static final RegExp _markdownItalicRegex = RegExp(r'\*(.*?)\*');
  static final RegExp _markdownHeaderRegex = RegExp(r'^#{1,6}\s+(.*)');

  /// Checks if text contains RTL characters (Arabic, Persian, Hebrew, etc.)
  static bool _containsRtl(String text) {
    return RegExp(
      r'[\u0600-\u06FF\u0750-\u077F\u08A0-\u08FF\uFB50-\uFDFF\uFE70-\uFEFF]',
    ).hasMatch(text);
  }

  /// Selects appropriate font based on actual text content, not direction flag.
  /// Returns Helvetica for Latin-only text, Noto Sans Arabic for RTL/CJK text.
  static Future<PdfFont> _getFontForText(
    String text,
    double size, {
    bool isBold = false,
  }) async {
    final hasRtl = _containsRtl(text);
    if (!hasRtl) {
      return PdfStandardFont(
        PdfFontFamily.helvetica,
        size,
        style: isBold ? PdfFontStyle.bold : PdfFontStyle.regular,
      );
    }

    final cacheKey = size + (isBold ? 10000 : 0);
    if (_cachedPersianFonts.containsKey(cacheKey)) {
      return _cachedPersianFonts[cacheKey]!;
    }

    ByteData fontData;
    try {
      // Prioritize Arabic/Persian font for RTL glyphs
      fontData = await rootBundle.load('assets/fonts/NotoSansArabic-Regular.ttf');
    } catch (_) {
      try {
        fontData = await rootBundle.load('assets/fonts/Vazirmatn-Regular.ttf');
      } catch (_) {
        return PdfStandardFont(PdfFontFamily.helvetica, size);
      }
    }

    final font = PdfTrueTypeFont(fontData.buffer.asUint8List(), size);
    _cachedPersianFonts[cacheKey] = font;
    return font;
  }

  static Future<String> exportToPdf({
    required DocumentLayout layout,
    required String fileName,
    String direction = 'ltr',
    String? aiForeword,
  }) async {
    final document = PdfDocument();
    document.pageSettings.margins.all = 36;

    // Detect RTL from foreword content, not just the direction flag
    final effectiveDirection = (aiForeword != null && _containsRtl(aiForeword))
        ? 'rtl'
        : direction;
    final isRtl = effectiveDirection == 'rtl';

    if (aiForeword != null && aiForeword.trim().isNotEmpty) {
      await _renderForewordPage(document, aiForeword, isRtl);
    }

    for (final page in layout.pages) {
      final pdfPage = document.pages.add();
      final graphics = pdfPage.graphics;
      final pageWidth = pdfPage.getClientSize().width;
      final pageHeight = pdfPage.getClientSize().height;
      final margin = 36.0;

      final pageFootnotes = <String>[];
      for (final element in page.elements) {
        if (element is TextBlock && element.text.isNotEmpty) {
          final matches = _footnoteRegex.allMatches(element.text);
          for (final match in matches) {
            pageFootnotes.add('${match.group(1)}: ${match.group(2)}');
          }
        }
      }

      // Footnote font selected based on footnote content
      String combinedFootnotes = pageFootnotes.join('\n');
      final footnoteFont = await _getFontForText(combinedFootnotes.isEmpty ? '1. Note' : combinedFootnotes, 9.0);
      double footnoteAreaHeight = pageFootnotes.isEmpty
          ? 0
          : (pageFootnotes.length * 15.0) + 15.0;
      double maxMainTextY = pageHeight - margin - footnoteAreaHeight;
      double currentY = margin;

      for (final element in page.elements) {
        if (element is TextBlock && element.text.trim().isNotEmpty) {
          final isHeader = _markdownHeaderRegex.hasMatch(element.text);
          final isBold = _markdownBoldRegex.hasMatch(element.text);

          double renderSize = isHeader
              ? element.fontSize * 1.5
              : element.fontSize;
          
          // Strip markdown for display text
          String displayText = element.text
              .replaceAll(_markdownBoldRegex, r'$1')
              .replaceAll(_markdownItalicRegex, r'$1')
              .replaceAll(_markdownHeaderRegex, r'$1')
              .trim();

          // Font selected based on ACTUAL text content, not direction flag
          final font = await _getFontForText(
            displayText,
            renderSize,
            isBold: isBold,
          );
          final availableWidth = pageWidth - (margin * 2);

          final lines = _wrapText(
            displayText,
            font,
            renderSize,
            availableWidth,
          );
          final lineHeight = renderSize * 1.4;

          for (final line in lines) {
            if (currentY + lineHeight > maxMainTextY) break;

            double x = isRtl
                ? (pageWidth - margin - font.measureString(line).width)
                : margin;
            if (!isRtl && element.x > margin) x = element.x;
            x = x.clamp(margin, pageWidth - margin);

            try {
              graphics.drawString(
                line,
                font,
                bounds: Rect.fromLTWH(x, currentY, availableWidth, lineHeight),
                format: PdfStringFormat(
                  alignment: isRtl
                      ? PdfTextAlignment.right
                      : PdfTextAlignment.left,
                  textDirection: isRtl
                      ? PdfTextDirection.rightToLeft
                      : PdfTextDirection.leftToRight,
                ),
              );
            } catch (_) {}
            currentY += lineHeight;
          }
          currentY += 4;
        } else if (element is ImageBlock) {
          try {
            final image = PdfBitmap(element.imageBytes);
            final imgWidth = element.width
                .clamp(50.0, pageWidth - margin * 2)
                .toDouble();
            final imgHeight = element.height
                .clamp(50.0, maxMainTextY - currentY)
                .toDouble();

            if (currentY + imgHeight <= maxMainTextY) {
              graphics.drawImage(
                image,
                Rect.fromLTWH(margin, currentY, imgWidth, imgHeight),
              );
              currentY += imgHeight + 8;
            }
          } catch (_) {}
        }
      }

      if (pageFootnotes.isNotEmpty) {
        double fnY = pageHeight - margin - footnoteAreaHeight + 5;

        graphics.drawLine(
          PdfPen(PdfColor(150, 150, 150), width: 1),
          Offset(isRtl ? pageWidth - margin - 150 : margin, fnY),
          Offset(isRtl ? pageWidth - margin : margin + 150, fnY),
        );
        fnY += 10;

        for (int i = 0; i < pageFootnotes.length; i++) {
          try {
            graphics.drawString(
              '${i + 1}. ${pageFootnotes[i]}',
              footnoteFont,
              bounds: Rect.fromLTWH(margin, fnY, pageWidth - (margin * 2), 15),
              format: PdfStringFormat(
                alignment: isRtl
                    ? PdfTextAlignment.right
                    : PdfTextAlignment.left,
                textDirection: isRtl
                    ? PdfTextDirection.rightToLeft
                    : PdfTextDirection.leftToRight,
              ),
            );
          } catch (_) {}
          fnY += 15;
        }
      }
    }

    final dir = await getApplicationDocumentsDirectory();
    final file = File('${dir.path}/$fileName');
    await file.writeAsBytes(document.saveSync());
    document.dispose();
    return file.path;
  }

  static Future<void> _renderForewordPage(
    PdfDocument document,
    String foreword,
    bool isRtl,
  ) async {
    final pdfPage = document.pages.add();
    final graphics = pdfPage.graphics;
    final pageWidth = pdfPage.getClientSize().width;
    final margin = 36.0;

    // Font selection based on actual content, not assumed direction
    final titleText = isRtl ? "پیشگفتار" : "Foreword";
    final titleFont = await _getFontForText(titleText, 20.0);
    final bodyFont = await _getFontForText(foreword, 12.0);

    graphics.drawString(
      titleText,
      titleFont,
      bounds: Rect.fromLTWH(margin, margin, pageWidth - (margin * 2), 30),
      format: PdfStringFormat(alignment: PdfTextAlignment.center),
    );

    graphics.drawString(
      foreword,
      bodyFont,
      bounds: Rect.fromLTWH(
        margin,
        margin + 40,
        pageWidth - (margin * 2),
        pdfPage.getClientSize().height - margin - 40,
      ),
      format: PdfStringFormat(
        alignment: isRtl ? PdfTextAlignment.right : PdfTextAlignment.left,
        textDirection: isRtl
            ? PdfTextDirection.rightToLeft
            : PdfTextDirection.leftToRight,
      ),
    );
  }

  static List<String> _wrapText(
    String text,
    PdfFont font,
    double fontSize,
    double maxWidth,
  ) {
    final words = text.split(' ');
    final lines = <String>[];
    var currentLine = '';

    for (final word in words) {
      final testLine = currentLine.isEmpty ? word : '$currentLine $word';
      if (font.measureString(testLine).width > maxWidth &&
          currentLine.isNotEmpty) {
        lines.add(currentLine);
        currentLine = word;
      } else {
        currentLine = testLine;
      }
    }
    if (currentLine.isNotEmpty) lines.add(currentLine);
    return lines.isEmpty ? [''] : lines;
  }

  /// Extracts text from a DocumentLayout as Markdown.
  static String toMarkdown(DocumentLayout layout) {
    final buffer = StringBuffer();
    if (layout.title.isNotEmpty) {
      buffer.writeln('# ${layout.title}');
      buffer.writeln();
    }
    for (final page in layout.pages) {
      for (final element in page.elements) {
        if (element is TextBlock && element.text.isNotEmpty) {
          buffer.writeln(element.text);
          buffer.writeln();
        }
      }
    }
    return buffer.toString();
  }

  /// Extracts text from a DocumentLayout as HTML.
  static String toHtml(DocumentLayout layout) {
    final buffer = StringBuffer();
    buffer.writeln('<!DOCTYPE html>');
    buffer.writeln(
      '<html><head><meta charset="UTF-8"><title>${layout.title}</title></head><body>',
    );
    if (layout.title.isNotEmpty) {
      buffer.writeln('<h1>${layout.title}</h1>');
    }
    for (final page in layout.pages) {
      for (final element in page.elements) {
        if (element is TextBlock && element.text.isNotEmpty) {
          buffer.writeln('<p>${element.text}</p>');
        }
      }
    }
    buffer.writeln('</body></html>');
    return buffer.toString();
  }

  /// Shares a file using the share_plus package.
  static Future<void> shareFile(String filePath, String fileName) async {
    await Share.shareXFiles([XFile(filePath)], subject: fileName);
  }

  /// Exports to Docx format (placeholder - requires additional dependencies).
  static Future<String> exportToDocx({
    required DocumentLayout layout,
    required String fileName,
    String direction = 'ltr',
  }) async {
    // Placeholder: return HTML as fallback
    final html = toHtml(layout);
    final dir = await getApplicationDocumentsDirectory();
    final file = File('${dir.path}/$fileName');
    await file.writeAsString(html);
    return file.path;
  }

  /// Exports to Epub format (placeholder).
  static Future<String> exportToEpub({
    required DocumentLayout layout,
    required String fileName,
  }) async {
    final html = toHtml(layout);
    final dir = await getApplicationDocumentsDirectory();
    final file = File('${dir.path}/$fileName');
    await file.writeAsString(html);
    return file.path;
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
    final dir = await getApplicationDocumentsDirectory();
    final file = File('${dir.path}/$fileName.json');
    await file.writeAsString(jsonEncode(data));
    return file.path;
  }
}
