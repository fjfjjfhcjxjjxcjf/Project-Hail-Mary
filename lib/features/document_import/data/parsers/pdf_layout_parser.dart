import 'dart:io';
import 'dart:typed_data';
import 'package:syncfusion_flutter_pdf/pdf.dart';
import '../../domain/entities/document_element.dart';
import '../../domain/entities/layout_parser.dart';

/// PDF parser that extracts text blocks with positions using Syncfusion's
/// extractTextLines() API. Sets label, readingOrder, and contentLayer
/// per element for Docling-compatible architecture.
class PdfLayoutParser implements LayoutParser {
  @override
  List<String> get supportedExtensions => ['.pdf'];

  @override
  Future<DocumentLayout> parseLayout(String filePath) async {
    final file = File(filePath);
    final bytes = await file.readAsBytes();
    final document = PdfDocument(inputBytes: bytes);

    final extractor = PdfTextExtractor(document);
    final pages = <PageLayout>[];
    int globalReadingOrder = 0;

    for (int i = 0; i < document.pages.count; i++) {
      final page = document.pages[i];
      final pageSize = page.getClientSize();
      final elements = <DocumentElement>[];

      // Extract text with positions using the correct API
      try {
        final textLines = extractor.extractTextLines(
          startPageIndex: i,
          endPageIndex: i,
        );

        for (final line in textLines) {
          if (line.text.trim().isNotEmpty) {
            final bounds = line.bounds;
            final text = line.text.trim();
            final label = _detectLabel(text, line.fontSize, i, document.pages.count);

            elements.add(DocumentElement.textBlock(
              text: text,
              x: bounds.left,
              y: bounds.top,
              width: bounds.width,
              height: bounds.height,
              fontSize: line.fontSize > 0 ? line.fontSize : 12.0,
              fontWeight: line.fontStyle.contains(PdfFontStyle.bold)
                  ? 'bold'
                  : 'normal',
              fontStyle: line.fontStyle.contains(PdfFontStyle.italic)
                  ? 'italic'
                  : 'normal',
              fontFamily: line.fontName.isNotEmpty ? line.fontName : 'serif',
              label: label,
              contentLayer: _detectLayer(label),
              selfRef: '#/pages/$i/texts/${elements.length}',
              readingOrder: globalReadingOrder++,
            ));
          }
        }
      } catch (_) {
        // Fallback: extract text without positions
        try {
          final text = extractor.extractText(
            startPageIndex: i,
            endPageIndex: i,
            layoutText: true,
          );
          if (text.trim().isNotEmpty) {
            elements.add(DocumentElement.textBlock(
              text: text.trim(),
              x: 0,
              y: 0,
              width: pageSize.width,
              height: pageSize.height,
              selfRef: '#/pages/$i/texts/0',
              readingOrder: globalReadingOrder++,
            ));
          }
        } catch (_) {}
      }

      // NOTE: Syncfusion has no public API for extracting images from PDFs.
      // Images are preserved by the export strategy: we render original page
      // as background and overlay translated text on top.

      pages.add(PageLayout(
        pageNumber: i + 1,
        elements: elements,
        pageWidth: pageSize.width,
        pageHeight: pageSize.height,
      ));
    }

    document.dispose();

    return DocumentLayout(
      pages: pages,
      title: _extractTitle(filePath),
      totalPages: pages.length,
      sourceFormat: 'pdf',
    );
  }

  /// Detect element label from text content and font size.
  DocItemLabel _detectLabel(String text, double fontSize, int pageIndex, int totalPages) {
    final trimmed = text.trim();

    // Title detection: first page, large font, short text
    if (pageIndex == 0 && fontSize >= 18 && trimmed.length < 100) {
      return DocItemLabel.title;
    }

    // Section header: large font
    if (fontSize >= 14) {
      return DocItemLabel.sectionHeader;
    }

    // Page header/footer
    if (pageIndex == 0 || pageIndex == totalPages - 1) {
      if (trimmed.length < 50 && fontSize <= 10) {
        return pageIndex == 0 ? DocItemLabel.pageHeader : DocItemLabel.pageFooter;
      }
    }

    // List items start with numbers, bullets, dashes
    if (RegExp(r'^[\-\•\*\d+\.]').hasMatch(trimmed)) {
      return DocItemLabel.listItem;
    }

    // Code detection: monospace font or contains code-like patterns
    if (trimmed.contains('{') && trimmed.contains('}') ||
        trimmed.contains('def ') || trimmed.contains('class ') ||
        trimmed.contains('import ') || trimmed.contains('function ')) {
      return DocItemLabel.code;
    }

    return DocItemLabel.text;
  }

  /// Detect content layer from label.
  ContentLayer _detectLayer(DocItemLabel label) {
    switch (label) {
      case DocItemLabel.pageHeader:
      case DocItemLabel.pageFooter:
        return ContentLayer.furniture;
      case DocItemLabel.footnote:
        return ContentLayer.notes;
      default:
        return ContentLayer.body;
    }
  }

  String _extractTitle(String filePath) {
    final name = filePath.split('/').last;
    return name.replaceAll(RegExp(r'\.[^.]+$'), '');
  }
}
