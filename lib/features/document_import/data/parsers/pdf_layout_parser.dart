import 'dart:io';
import 'dart:typed_data';
import 'package:syncfusion_flutter_pdf/pdf.dart' as sf;
import 'package:pdfrx/pdfrx.dart' as prx;
import '../../domain/entities/document_element.dart';
import '../../domain/entities/layout_parser.dart';
import '../../../translation/domain/entities/translation_job.dart'; // For TextBlock properties

/// PDF parser that extracts text, images, and layout preserving details.
/// Uses pdfrx for robust PDF parsing.
class PdfLayoutParser implements LayoutParser {
  @override
  List<String> get supportedExtensions => ['.pdf'];

  @override
  Future<DocumentLayout> parseLayout(String filePath) async {
    final pdfDocument = await prx.PdfDocument.openFile(filePath);
    final pages = <PageLayout>[];
    int globalReadingOrder = 0;

    for (int i = 0; i < pdfDocument.pages.length; i++) {
      final page = pdfDocument.pages[i];
      final pageNumber = i + 1;
      final pageElements = <DocumentElement>[];

      final pageText = await page.text;
      final pageImage = await page.image;

      // Extract text blocks
      for (final textBlock in pageText.blocks) {
        for (final line in textBlock.lines) {
          final lineText = line.text;
          final rect = line.rect;

          if (lineText.trim().isEmpty) continue;

          // Basic heuristic for labels based on font size/style
          DocItemLabel label = DocItemLabel.text;
          if (line.fontSize > 16) label = DocItemLabel.sectionHeader;
          else if (line.fontSize > 14 && line.fontWeight == 'bold') label = DocItemLabel.sectionHeader;
          else if (line.fontSize > 12 && line.fontStyle == 'italic') label = DocItemLabel.subtitle;

          pageElements.add(DocumentElement.textBlock(
            text: lineText.trim(),
            orig: lineText.trim(), // Store original text
            x: rect.left.toDouble(),
            y: rect.top.toDouble(),
            width: rect.width.toDouble(),
            height: rect.height.toDouble(),
            fontSize: line.fontSize.toDouble(),
            fontWeight: line.fontWeight,
            fontStyle: line.fontStyle,
            fontFamily: line.fontName,
            label: label,
            contentLayer: ContentLayer.body,
            selfRef: '#/p$pageNumber/t${pageElements.length}',
            readingOrder: globalReadingOrder++,
          ));
        }
      }

      // Extract images
      if (pageImage != null) {
        final bytes = await pageImage.readBytes();
        if (bytes != null) {
          pageElements.add(DocumentElement.imageBlock(
            imageBytes: bytes.buffer.asUint8List(),
            x: pageImage.rect.left.toDouble(),
            y: pageImage.rect.top.toDouble(),
            width: pageImage.rect.width.toDouble(),
            height: pageImage.rect.height.toDouble(),
            mimeType: 'image/jpeg', // Assume JPEG for simplicity
            altText: 'Image $pageNumber',
            label: DocItemLabel.picture,
            contentLayer: ContentLayer.body,
            selfRef: '#/p$pageNumber/img${pageElements.whereType<ImageBlock>().length}',
            readingOrder: globalReadingOrder++,
          ));
        }
      }

      pages.add(PageLayout(
        pageNumber: pageNumber,
        elements: pageElements,
        pageWidth: pageImage?.rect.width.toDouble() ?? 600, // Default width if no image
        pageHeight: pageImage?.rect.height.toDouble() ?? 800, // Default height
      ));
    }

    await pdfDocument.close();

    return DocumentLayout(
      pages: pages,
      title: pdfDocument.docInfo.title ?? 'Untitled Document',
      author: pdfDocument.docInfo.author ?? '',
      sourceFormat: 'pdf',
      totalPages: pages.length,
    );
  }
}
