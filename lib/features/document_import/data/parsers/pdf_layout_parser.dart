import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart';

import '../../domain/entities/document_element.dart';
import '../../domain/entities/layout_parser.dart';

/// Cleans common PDF kerning artifacts (e.g. "Y ou" -> "You", "T o" -> "To")
/// without touching standalone words "A " or "I ".
String cleanPdfKerning(String text) {
  if (text.isEmpty) return text;
  var cleaned = text.replaceAllMapped(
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
  });
}

/// PDF parser: extracts text with formatting + detects tables.
/// Runs on a compute isolate to prevent UI freezing.
class PdfLayoutParser implements LayoutParser {
  @override
  List<String> get supportedExtensions => ['.pdf'];

  @override
  Future<DocumentLayout> parseLayout(String filePath) async {
    return await compute(_parsePdfInBackground, filePath);
  }

  static DocumentLayout _parsePdfInBackground(String filePath) {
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

      for (int i = 0; i < document.pages.count; i++) {
        final page = document.pages[i];
        final pageNumber = i + 1;
        final pageElements = <DocumentElement>[];

        final size = page.getClientSize();
        final pageWidth = size.width;
        final pageHeight = size.height;

        final textLines = textExtractor.extractTextLines(
          startPageIndex: i,
          endPageIndex: i,
        );

        final extractedLines = <_ExtractedPdfLine>[];

        for (final line in textLines) {
          final rawLineText = cleanPdfKerning(line.text.trim());
          if (rawLineText.isEmpty) continue;

          final bounds = line.bounds;

          DocItemLabel label = DocItemLabel.text;
          final styleStr = line.fontStyle.toString();
          final looksLikeSentence = rawLineText.length > 100 || terminalPunct.hasMatch(rawLineText);
          if (line.fontSize > 22 && !looksLikeSentence) {
            label = DocItemLabel.title;
          } else if (line.fontSize > 17 && !looksLikeSentence) {
            label = DocItemLabel.sectionHeader;
          } else if (line.fontSize > 13 && styleStr.contains('italic') && !looksLikeSentence) {
            label = DocItemLabel.subtitle;
          } else if (rawLineText.startsWith(RegExp(r'^\d+[\.\)]\s')) ||
              rawLineText.startsWith(RegExp(r'^[-•]\s'))) {
            label = DocItemLabel.listItem;
          }

          // Merge visually wrapped PDF lines that belong to the same sentence/paragraph
          if (extractedLines.isNotEmpty) {
            final prev = extractedLines.last;
            final isPrevHeader = prev.label == DocItemLabel.title || prev.label == DocItemLabel.sectionHeader;
            final isCurHeader = label == DocItemLabel.title || label == DocItemLabel.sectionHeader;
            final isCurListItem = label == DocItemLabel.listItem;
            final lineGap = bounds.top - (prev.top + prev.height);
            final sameColumn = (bounds.left - prev.left).abs() < 50;

            final canMerge = !isPrevHeader &&
                !isCurHeader &&
                !isCurListItem &&
                !terminalPunct.hasMatch(prev.text) &&
                sameColumn &&
                lineGap >= -prev.height * 0.5 &&
                lineGap <= prev.height * 2.5 &&
                (line.fontSize - prev.fontSize).abs() < 2.5;

            if (canMerge) {
              prev.text = '${prev.text} $rawLineText';
              final right = (bounds.left + bounds.width) > (prev.left + prev.width)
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
            ),
          );
        }

        for (final el in extractedLines) {
          pageElements.add(
            DocumentElement.textBlock(
              text: el.text,
              orig: el.text,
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

        final sortedElements = _safeSortBlocks(pageElements, pageWidth);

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

      return DocumentLayout(
        pages: pages,
        title: title.isNotEmpty ? title : _extractTitleFromPath(filePath),
        author: author,
        sourceFormat: 'pdf',
        totalPages: pages.length,
      );
    } catch (e) {
      throw Exception('PDF extraction failed: $e');
    } finally {
      document?.dispose();
    }
  }

  static String _extractTitleFromPath(String filePath) {
    final name = filePath.split(Platform.pathSeparator).last;
    return name.replaceAll(RegExp(r'\.[^.]+$'), '');
  }

  /// Preserves strict top-to-bottom reading order and only separates into columns
  /// when genuine parallel columns exist (preventing short opening lines from sorting after paragraphs).
  static List<DocumentElement> _safeSortBlocks(
    List<DocumentElement> blocks,
    double pageWidth,
  ) {
    if (blocks.length <= 1) return blocks;

    final sortedByY = List<DocumentElement>.from(blocks, growable: true)
      ..sort((a, b) => a.y.compareTo(b.y));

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

    // Only apply two-column split when both left & right columns actually exist and overlap vertically
    if (leftColumn.length >= 2 && rightColumn.length >= 2) {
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

    return sortedByY;
  }
}
