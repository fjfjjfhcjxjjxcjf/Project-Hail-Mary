import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart';

import '../../../manga_translation/data/manga_loader_service.dart';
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
      final extractedImages = _extractRasterImagesWithAnchors(bytes, pages);

      return DocumentLayout(
        pages: pages,
        title: title.isNotEmpty ? title : _extractTitleFromPath(filePath),
        author: author,
        sourceFormat: 'pdf',
        totalPages: pages.length,
        extractedImages: extractedImages,
      );
    } catch (e) {
      throw Exception('PDF extraction failed: $e');
    } finally {
      document?.dispose();
    }
  }

  /// Extracts embedded raster images from PDF bytes (>= 5 KB), anchoring each image
  /// to the PDF page/block index where it appears without sending image bytes to AI.
  static List<ExtractedImage> _extractRasterImagesWithAnchors(
    Uint8List pdfBytes,
    List<PageLayout> pages,
  ) {
    final anchored = <ExtractedImage>[];
    try {
      // Precompute cumulative TextBlock end index per page
      final pageEndBlock = <int>[];
      int runningBlocks = 0;
      for (final p in pages) {
        runningBlocks += p.elements.whereType<TextBlock>().length;
        pageEndBlock.add(runningBlocks - 1);
      }

      // Map top-level PDF objects (id -> byte range + ascii header) for page XObject linking
      final rawText = latin1.decode(pdfBytes, allowInvalid: true);
      final objRegex = RegExp(r'(\d+)\s+\d+\s+obj\b');
      final objMatches = objRegex.allMatches(rawText).toList();
      final objRanges = <int, (int start, int end, String header)>{};
      final pageObjectIds = <int>[];

      for (int idx = 0; idx < objMatches.length; idx++) {
        final m = objMatches[idx];
        final id = int.tryParse(m.group(1)!);
        if (id == null) continue;
        final start = m.start;
        final end = idx + 1 < objMatches.length
            ? objMatches[idx + 1].start
            : pdfBytes.length;
        final headerEnd = math.min(end, start + 2048);
        final header = rawText.substring(start, headerEnd);
        objRanges[id] = (start, end, header);
        if (RegExp(r'/Type\s*/Page\b(?!s)').hasMatch(header)) {
          pageObjectIds.add(id);
        }
      }

      bool mappedViaPages = false;
      if (pageObjectIds.length == pages.length && pages.isNotEmpty) {
        final usedImageObjIds = <int>{};
        for (int pIdx = 0; pIdx < pageObjectIds.length; pIdx++) {
          final pageInfo = objRanges[pageObjectIds[pIdx]];
          if (pageInfo == null) continue;
          var pageDict = pageInfo.$3;

          // Resolve optional indirect /Resources dict
          final resRef = RegExp(r'/Resources\s+(\d+)\s+\d+\s+R').firstMatch(pageDict);
          if (resRef != null) {
            final resId = int.tryParse(resRef.group(1)!);
            if (resId != null && objRanges.containsKey(resId)) {
              pageDict = '$pageDict\n${objRanges[resId]!.$3}';
            }
          }
          // Resolve optional indirect /XObject dict
          final xObjDictRef = RegExp(r'/XObject\s+(\d+)\s+\d+\s+R').firstMatch(pageDict);
          String xObjSource = pageDict;
          if (xObjDictRef != null) {
            final xObjId = int.tryParse(xObjDictRef.group(1)!);
            if (xObjId != null && objRanges.containsKey(xObjId)) {
              xObjSource = objRanges[xObjId]!.$3;
            }
          }
          final xObjSection =
              RegExp(r'/XObject\s*<<([\s\S]*?)>>').firstMatch(xObjSource)?.group(1) ??
                  xObjSource;

          for (final ref in RegExp(r'/\S+\s+(\d+)\s+\d+\s+R').allMatches(xObjSection)) {
            final imgObjId = int.tryParse(ref.group(1)!);
            if (imgObjId == null || usedImageObjIds.contains(imgObjId)) continue;
            final imgRange = objRanges[imgObjId];
            if (imgRange == null || !RegExp(r'/Subtype\s*/Image\b').hasMatch(imgRange.$3)) {
              continue;
            }
            usedImageObjIds.add(imgObjId);

            final objSlice = Uint8List.fromList(pdfBytes.sublist(imgRange.$1, imgRange.$2));
            final imgs = MangaLoaderService.extractEmbeddedImagesFromPdfBytes(objSlice);
            for (final imgBytes in imgs) {
              if (ExtractedImage.isJunkImage('', imgBytes.length)) continue;
              final textCountOnPage = pages[pIdx].elements.whereType<TextBlock>().length;
              final isCover = anchored.isEmpty && pIdx == 0 && textCountOnPage <= 2;
              final anchor = isCover ? -1 : pageEndBlock[pIdx];
              anchored.add(
                ExtractedImage(
                  bytes: imgBytes,
                  isCover: isCover,
                  afterBlockIndex: anchor,
                  mimeType: 'image/jpeg',
                  name: isCover ? 'pdf_cover.jpg' : 'pdf_page_${pIdx + 1}.jpg',
                ),
              );
              pages[pIdx] = pages[pIdx].copyWith(
                elements: <DocumentElement>[
                  if (isCover)
                    DocumentElement.imageBlock(
                      imageBytes: imgBytes,
                      mimeType: 'image/jpeg',
                      altText: 'Cover',
                      selfRef: '#/cover',
                      readingOrder: -1,
                    ),
                  ...pages[pIdx].elements,
                  if (!isCover)
                    DocumentElement.imageBlock(
                      imageBytes: imgBytes,
                      mimeType: 'image/jpeg',
                      altText: 'Image p${pIdx + 1}',
                      selfRef: '#/p${pIdx + 1}/img${anchored.length}',
                    ),
                ],
              );
              mappedViaPages = true;
            }
          }
        }
      }

      // Fallback when PDF uses compressed /ObjStm pages: scan embedded images >= 5 KB directly
      if (!mappedViaPages && pages.isNotEmpty) {
        final rawImages = MangaLoaderService.extractEmbeddedImagesFromPdfBytes(pdfBytes);
        for (int idx = 0; idx < rawImages.length; idx++) {
          final imgBytes = rawImages[idx];
          if (ExtractedImage.isJunkImage('', imgBytes.length)) continue;
          final pageZeroTexts = pages.first.elements.whereType<TextBlock>().length;
          final isCover = anchored.isEmpty && pageZeroTexts <= 2;
          final targetPageIdx = isCover
              ? 0
              : (idx * pages.length ~/ math.max(1, rawImages.length))
                  .clamp(0, pages.length - 1);
          final anchor = isCover ? -1 : pageEndBlock[targetPageIdx];
          anchored.add(
            ExtractedImage(
              bytes: imgBytes,
              isCover: isCover,
              afterBlockIndex: anchor,
              mimeType: 'image/jpeg',
              name: isCover ? 'pdf_cover.jpg' : 'pdf_img_${idx + 1}.jpg',
            ),
          );
          pages[targetPageIdx] = pages[targetPageIdx].copyWith(
            elements: <DocumentElement>[
              if (isCover)
                DocumentElement.imageBlock(
                  imageBytes: imgBytes,
                  mimeType: 'image/jpeg',
                  altText: 'Cover',
                  selfRef: '#/cover',
                  readingOrder: -1,
                ),
              ...pages[targetPageIdx].elements,
              if (!isCover)
                DocumentElement.imageBlock(
                  imageBytes: imgBytes,
                  mimeType: 'image/jpeg',
                  altText: 'Image ${idx + 1}',
                  selfRef: '#/p${targetPageIdx + 1}/img${idx + 1}',
                ),
            ],
          );
        }
      }
    } catch (e) {
      debugPrint('[PdfLayoutParser] Non-fatal raster image extraction skip: $e');
    }
    return anchored;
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
