import 'dart:io';
import 'dart:typed_data';

import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

import '../entities/document_element.dart';
import 'pipeline_stages.dart';

/// OCR Pipeline Stage — extracts text from scanned images/pages.
/// Uses google_mlkit_text_recognition for OCR.
/// Equivalent to Docling's OCRModel stage.
class OcrStage extends PipelineStage {
  final TextRecognizer _recognizer;

  OcrStage({TextRecognitionScript script = TextRecognitionScript.latin})
    : _recognizer = TextRecognizer(script: script);

  @override
  String get name => 'OCR';

  @override
  Future<PageLayout> process(PageLayout page, PipelineContext context) async {
    // Check if page has any text already
    final hasText = page.textBlocks.any((b) => b.text.trim().isNotEmpty);
    if (hasText) return page; // Already has text, skip OCR

    // Check if page has images to OCR
    final images = page.imageBlocks;
    if (images.isEmpty) return page; // No images to OCR

    final ocrElements = <DocumentElement>[];

    for (final image in images) {
      try {
        // Write image bytes to temp file for ML Kit
        final tempDir = Directory.systemTemp;
        final tempFile = File(
          '${tempDir.path}/ocr_${page.pageNumber}_${image.selfRef}.png',
        );
        await tempFile.writeAsBytes(image.imageBytes);

        final inputImage = InputImage.fromFilePath(tempFile.path);
        final recognized = await _recognizer.processImage(inputImage);

        // Add recognized text blocks
        for (final block in recognized.blocks) {
          final rect = block.boundingBox;
          if (rect != null && block.text.trim().isNotEmpty) {
            ocrElements.add(
              DocumentElement.textBlock(
                text: block.text.trim(),
                x: rect.left.toDouble(),
                y: rect.top.toDouble(),
                width: rect.width.toDouble(),
                height: rect.height.toDouble(),
                fontSize: 12.0, // Default for OCR text
                label: DocItemLabel.text,
                contentLayer: ContentLayer.body,
                selfRef: '#/ocr/${page.pageNumber}/${ocrElements.length}',
              ),
            );
          }
        }

        // Clean up temp file
        await tempFile.delete();
      } catch (e) {
        context.addWarning(
          'OCR failed for image in page ${page.pageNumber}: $e',
        );
      }
    }

    if (ocrElements.isEmpty) return page;

    // Combine original elements with OCR results
    final allElements = <DocumentElement>[...page.elements, ...ocrElements];

    return PageLayout(
      pageNumber: page.pageNumber,
      elements: allElements,
      pageWidth: page.pageWidth,
      pageHeight: page.pageHeight,
    );
  }

  void dispose() {
    _recognizer.close();
  }
}

/// Image Classification Pipeline Stage.
/// Classifies images as chart/figure/photo/diagram using heuristics.
/// Equivalent to Docling's DocumentPictureClassifier.
class ImageClassificationStage extends PipelineStage {
  @override
  String get name => 'ImageClassification';

  @override
  Future<PageLayout> process(PageLayout page, PipelineContext context) async {
    final classified = <DocumentElement>[];

    for (final element in page.elements) {
      if (element is ImageBlock) {
        final classification = _classifyImage(element);
        classified.add(
          DocumentElement.imageBlock(
            imageBytes: element.imageBytes,
            x: element.x,
            y: element.y,
            width: element.width,
            height: element.height,
            mimeType: element.mimeType,
            altText: classification.description,
            label: classification.label,
            contentLayer: element.contentLayer,
            selfRef: element.selfRef,
            readingOrder: element.readingOrder,
          ),
        );
      } else {
        classified.add(element);
      }
    }

    return PageLayout(
      pageNumber: page.pageNumber,
      elements: classified,
      pageWidth: page.pageWidth,
      pageHeight: page.pageHeight,
    );
  }

  /// Simple heuristic-based image classification.
  _ImageClassification _classifyImage(ImageBlock image) {
    final bytes = image.imageBytes;
    final size = bytes.length;
    final ratio = image.width / (image.height > 0 ? image.height : 1);

    // Very small images are likely icons/bullets
    if (size < 5000) {
      return _ImageClassification(DocItemLabel.picture, 'icon');
    }

    // Very wide images are likely banners/headers
    if (ratio > 3.0) {
      return _ImageClassification(DocItemLabel.picture, 'banner');
    }

    // Very tall images are likely sidebars
    if (ratio < 0.3) {
      return _ImageClassification(DocItemLabel.picture, 'sidebar');
    }

    // Square-ish images are likely charts/diagrams
    if (ratio > 0.8 && ratio < 1.2 && size > 50000) {
      return _ImageClassification(DocItemLabel.picture, 'chart or diagram');
    }

    // Default: figure/photo
    return _ImageClassification(DocItemLabel.picture, 'figure');
  }
}

class _ImageClassification {
  final DocItemLabel label;
  final String description;
  _ImageClassification(this.label, this.description);
}
