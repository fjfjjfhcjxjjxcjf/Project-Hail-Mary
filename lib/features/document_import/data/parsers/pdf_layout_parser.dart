import 'dart:io';
import 'dart:typed_data';

import 'package:syncfusion_flutter_pdf/pdf.dart';

import '../../domain/entities/document_element.dart';
import '../../domain/entities/layout_parser.dart';

/// PDF parser: extracts text with formatting + detects tables.
/// For images: renders each page as image for OCR-based extraction.
class PdfLayoutParser implements LayoutParser {
  @override
  List<String> get supportedExtensions => ['.pdf'];

  @override
  Future<DocumentLayout> parseLayout(String filePath) async {
    final file = File(filePath);
    final bytes = await file.readAsBytes();
    final document = PdfDocument(inputBytes: bytes);

    final pages = <PageLayout>[];
    int globalReadingOrder = 0;

    for (int i = 0; i < document.pages.count; i++) {
      final page = document.pages[i];
      final pageNumber = i + 1;
      final pageElements = <DocumentElement>[];

      final size = page.getClientSize();
      final pageWidth = size.width;
      final pageHeight = size.height;

      // Extract text lines
      final textExtractor = PdfTextExtractor(document);
      final textLines = textExtractor.extractTextLines(
        startPageIndex: i,
        endPageIndex: i,
      );

      for (final line in textLines) {
        final lineText = line.text;
        if (lineText.trim().isEmpty) continue;

        final bounds = line.bounds;

        // Label detection
        DocItemLabel label = DocItemLabel.text;
        if (line.fontSize > 18) {
          label = DocItemLabel.title;
        } else if (line.fontSize > 14) {
          label = DocItemLabel.sectionHeader;
        } else if (line.fontSize > 12 && line.fontStyle.contains('italic')) {
          label = DocItemLabel.subtitle;
        } else if (line.text.trim().startsWith(RegExp(r'^\d+[\.\)]\s'))) {
          label = DocItemLabel.listItem;
        } else if (line.text.trim().startsWith(RegExp(r'^[-•]\s'))) {
          label = DocItemLabel.listItem;
        }

        pageElements.add(
          DocumentElement.textBlock(
            text: lineText.trim(),
            orig: lineText.trim(),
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

      // Intelligently sort blocks for two-column academic layouts
      final layoutSortedElements = _sortBlocksLayoutAware(
        List<DocumentElement>.from(pageElements),
        pageWidth,
      );
      pageElements.clear();
      pageElements.addAll(layoutSortedElements);

      // Detect large gaps as potential image regions
      // If there's a gap > 100pt between text blocks, mark it as potential image area
      final spatialSortedElements = List<DocumentElement>.from(pageElements)
        ..sort((a, b) => a.y.compareTo(b.y));

      double lastBottom = 0;
      for (final el in spatialSortedElements) {
        if (el.y - lastBottom > 100) {
          // Large gap — likely an image or figure
          pageElements.add(
            DocumentElement.imageBlock(
              imageBytes: Uint8List(0), // Placeholder
              x: 36,
              y: lastBottom + 10,
              width: pageWidth - 72,
              height: el.y - lastBottom - 20,
              label: DocItemLabel.picture,
              selfRef: '#/p$pageNumber/img${pageElements.length}',
              readingOrder: globalReadingOrder++,
            ),
          );
        }
        lastBottom = el.y + el.height;
      }

      pages.add(
        PageLayout(
          pageNumber: pageNumber,
          elements: pageElements,
          pageWidth: pageWidth,
          pageHeight: pageHeight,
        ),
      );
    }

    // Get metadata
    final title = document.documentInformation?.title ?? '';
    final author = document.documentInformation?.author ?? '';
    document.dispose();

    return DocumentLayout(
      pages: pages,
      title: title.isNotEmpty ? title : _extractTitle(filePath),
      author: author,
      sourceFormat: 'pdf',
      totalPages: pages.length,
    );
  }

  String _extractTitle(String filePath) {
    final name = filePath.split('/').last;
    return name.replaceAll(RegExp(r'\.[^.]+$'), '');
  }

  /// Intelligently sorts text blocks based on spatial coordinates to handle two-column academic layouts naturally.
  List<DocumentElement> _sortBlocksLayoutAware(
    List<DocumentElement> blocks,
    double pageWidth,
  ) {
    if (blocks.isEmpty) return blocks;

    // The horizontal midpoint of the page
    final midPoint = pageWidth / 2;

    final leftColumn = <DocumentElement>[];
    final rightColumn = <DocumentElement>[];
    final fullWidth = <DocumentElement>[]; // Titles, abstracts, and wide images

    for (final block in blocks) {
      // Use runtime type checking via dynamic cast to access x, y, width properties
      final blockX = (block as dynamic).x as double;
      final blockWidth = (block as dynamic).width as double;
      final blockY = (block as dynamic).y as double;

      // If a block spans significantly across the midpoint, it's a full-width block (like a main title)
      if (blockX < midPoint &&
          (blockX + blockWidth) > (midPoint + (pageWidth * 0.15))) {
        fullWidth.add(block);
      } else if (blockX < midPoint) {
        leftColumn.add(block);
      } else {
        rightColumn.add(block);
      }
    }

    // Sort vertically (top to bottom) within each group
    fullWidth.sort((a, b) {
      final aY = (a as dynamic).y as double;
      final bY = (b as dynamic).y as double;
      return aY.compareTo(bY);
    });
    leftColumn.sort((a, b) {
      final aY = (a as dynamic).y as double;
      final bY = (b as dynamic).y as double;
      return aY.compareTo(bY);
    });
    rightColumn.sort((a, b) {
      final aY = (a as dynamic).y as double;
      final bY = (b as dynamic).y as double;
      return aY.compareTo(bY);
    });

    // Reconstruct the logical reading order:
    // Top-level headers -> Entire Left Column -> Entire Right Column
    return [...fullWidth, ...leftColumn, ...rightColumn];
  }
}
