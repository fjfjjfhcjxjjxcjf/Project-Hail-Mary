import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart';

import '../../domain/entities/document_element.dart';
import '../../domain/entities/layout_parser.dart';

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

        for (final line in textLines) {
          final lineText = line.text.trim();
          if (lineText.isEmpty) continue;

          final bounds = line.bounds;

          DocItemLabel label = DocItemLabel.text;
          if (line.fontSize > 18) {
            label = DocItemLabel.title;
          } else if (line.fontSize > 14) {
            label = DocItemLabel.sectionHeader;
          } else if (line.fontSize > 12 && line.fontStyle.contains('italic')) {
            label = DocItemLabel.subtitle;
          } else if (lineText.startsWith(RegExp(r'^\d+[\.\)]\s')) ||
              lineText.startsWith(RegExp(r'^[-•]\s'))) {
            label = DocItemLabel.listItem;
          }

          pageElements.add(
            DocumentElement.textBlock(
              text: lineText,
              orig: lineText,
              x: bounds.left,
              y: bounds.top,
              width: bounds.width,
              height: bounds.height,
              fontSize: line.fontSize,
              fontWeight: line.fontStyle.contains('bold') ? 'bold' : 'normal',
              fontStyle: line.fontStyle.contains('italic') ? 'italic' : 'normal',
              fontFamily: line.fontName,
              label: label,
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

  /// Sorts text blocks for two-column academic layouts without unsafe dynamic casts.
  static List<DocumentElement> _safeSortBlocks(
    List<DocumentElement> blocks,
    double pageWidth,
  ) {
    if (blocks.isEmpty) return blocks;

    final midPoint = pageWidth / 2;
    final leftColumn = <DocumentElement>[];
    final rightColumn = <DocumentElement>[];
    final fullWidth = <DocumentElement>[];

    for (final block in blocks) {
      final bx = block.x;
      final bw = block.width;

      if (bx < midPoint && (bx + bw) > (midPoint + (pageWidth * 0.15))) {
        fullWidth.add(block);
      } else if (bx < midPoint) {
        leftColumn.add(block);
      } else {
        rightColumn.add(block);
      }
    }

    fullWidth.sort((a, b) => a.y.compareTo(b.y));
    leftColumn.sort((a, b) => a.y.compareTo(b.y));
    rightColumn.sort((a, b) => a.y.compareTo(b.y));

    return [...fullWidth, ...leftColumn, ...rightColumn];
  }
}
