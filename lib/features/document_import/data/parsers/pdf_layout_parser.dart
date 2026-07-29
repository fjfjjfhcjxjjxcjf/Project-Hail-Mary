import 'dart:io';
import 'dart:typed_data';
import 'package:syncfusion_flutter_pdf/pdf.dart';
import '../entities/document_element.dart';
import '../entities/layout_parser.dart';

/// PDF parser that extracts text blocks with positions using Syncfusion's
/// extractTextLines() API. Image extraction is not available in Syncfusion;
/// for image-rich PDFs we render text-only layout.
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
            elements.add(DocumentElement.textBlock(
              text: line.text.trim(),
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
              pageNumber: i + 1,
            ));
          }
        } catch (_) {}
      }

      // NOTE: Syncfusion has no public API for extracting images from PDFs.
      // Images are preserved by the export strategy: we render original page
      // as background and overlay translated text on top.
      // For now, we only extract text blocks.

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
    );
  }

  String _extractTitle(String filePath) {
    final name = filePath.split('/').last;
    return name.replaceAll(RegExp(r'\.[^.]+$'), '');
  }
}
