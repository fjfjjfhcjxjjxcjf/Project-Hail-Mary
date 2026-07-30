import 'dart:io';
import 'dart:typed_data';
import 'package:syncfusion_flutter_pdf/pdf.dart';
import '../../domain/entities/document_element.dart';
import '../../domain/entities/layout_parser.dart';

/// PDF parser that extracts text with formatting.
/// Uses syncfusion_flutter_pdf for text extraction.
/// Images are extracted as placeholders (full image extraction needs pdfrx_viewer).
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

      // Get page size
      final size = page.getClientSize();
      final pageWidth = size.width;
      final pageHeight = size.height;

      // Extract text using Syncfusion's text extraction
      final textExtractor = PdfTextExtractor(document);
      final textLines = textExtractor.extractTextLines(startPageIndex: i, endPageIndex: i);

      for (final line in textLines) {
        final lineText = line.text;
        if (lineText.trim().isEmpty) continue;

        // Get text bounds
        final bounds = line.bounds;

        // Basic heuristic for labels
        DocItemLabel label = DocItemLabel.text;
        if (line.fontSize > 16) label = DocItemLabel.sectionHeader;
        else if (line.fontSize > 14 && line.fontStyle.contains('bold')) label = DocItemLabel.sectionHeader;
        else if (line.fontSize > 12 && line.fontStyle.contains('italic')) label = DocItemLabel.subtitle;

        pageElements.add(DocumentElement.textBlock(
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
        ));
      }

      pages.add(PageLayout(
        pageNumber: pageNumber,
        elements: pageElements,
        pageWidth: pageWidth,
        pageHeight: pageHeight,
      ));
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
}
