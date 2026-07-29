import 'dart:io';
import 'dart:typed_data';
import 'package:syncfusion_flutter_pdf/pdf.dart';
import '../entities/document_element.dart';
import '../entities/layout_parser.dart';

/// PDF parser that extracts text blocks with positions and images.
/// Enables "replace in place" translation.
class PdfLayoutParser implements LayoutParser {
  @override
  List<String> get supportedExtensions => ['.pdf'];

  @override
  Future<DocumentLayout> parseLayout(String filePath) async {
    final file = File(filePath);
    final bytes = await file.readAsBytes();
    final document = PdfDocument(inputBytes: bytes);

    final pages = <PageLayout>[];

    for (int i = 0; i < document.pages.count; i++) {
      final page = document.pages[i];
      final pageSize = page.getClientSize();
      final elements = <DocumentElement>[];

      // Extract text with positions
      try {
        final extractor = PdfTextExtractor(document);
        final textBounds = extractor.extractTextBounds(
          bounds: PdfTextBounds(pageIndex: i),
        );

        for (final bound in textBounds) {
          if (bound.text.trim().isNotEmpty) {
            elements.add(DocumentElement.textBlock(
              text: bound.text.trim(),
              x: bound.bounds.left,
              y: bound.bounds.top,
              width: bound.bounds.width,
              height: bound.bounds.height,
              fontSize: 12.0, // Default, will be refined
              fontWeight: 'normal',
              fontStyle: 'normal',
              fontFamily: 'serif',
            ));
          }
        }
      } catch (_) {
        // Fallback: extract text without positions
        try {
          final extractor = PdfTextExtractor(document);
          final text = extractor.extractText();
          if (text.trim().isNotEmpty) {
            elements.add(DocumentElement.textBlock(
              text: text.trim(),
              x: 0,
              y: 0,
              width: pageSize.width,
              height: pageSize.height,
            ));
          }
        } catch (_) {}
      }

      // Extract images with positions
      try {
        final images = document.pages[i].images;
        for (final image in images) {
          final imageBytes = image.imageBytes;
          if (imageBytes != null && imageBytes.isNotEmpty) {
            elements.add(DocumentElement.imageBlock(
              imageBytes: Uint8List.fromList(imageBytes),
              x: image.bounds.left,
              y: image.bounds.top,
              width: image.bounds.width,
              height: image.bounds.height,
              mimeType: 'image/png',
            ));
          }
        }
      } catch (_) {}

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
