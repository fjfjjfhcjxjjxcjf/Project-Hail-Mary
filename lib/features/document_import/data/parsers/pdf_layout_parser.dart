import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart';

import '../../../../core/services/persian_typography_engine.dart'
    show dehyphenateText, sanitizePdfRenderText;
import '../../../manga_translation/data/manga_loader_service.dart';
import '../../domain/entities/document_element.dart';
import '../../domain/entities/layout_parser.dart';

/// Cleans common PDF kerning artifacts (e.g. "Y ou" -> "You", "T o" -> "To")
/// without touching standalone words "A " or "I ", plus joins hyphenated breaks
/// and strips exotic spaces / stray Greek Ά glyph artifacts.
String cleanPdfKerning(String text) {
  if (text.isEmpty) return text;
  var cleaned = sanitizePdfRenderText(dehyphenateText(text));
  cleaned = cleaned.replaceAllMapped(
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
  bool isTocOrIndex;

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
    this.isTocOrIndex = false,
  });
}

class _PdfParseResult {
  final DocumentLayout layout;
  final List<int> missingPlatePageIndices;

  const _PdfParseResult({
    required this.layout,
    required this.missingPlatePageIndices,
  });
}

/// PDF parser: extracts text with formatting, TOC/index structure preservation,
/// smart de-hyphenation, glyph cleanup, and cover/plate/inline image extraction.
/// Runs text & XObject extraction on a compute isolate; uses Android PdfRenderer
/// selectively ONLY for scanned plates/complex figures pure-Dart cannot decode.
class PdfLayoutParser implements LayoutParser {
  static const MethodChannel _pdfRendererChannel =
      MethodChannel('com.holkimanyus/pdf_renderer');

  static final RegExp _tocOrIndexEntryRegex = RegExp(
    r'(\.{3,}|…{2,}|'
    r'^(?:[ivxlcdmIVXLCDM]{1,7}|Chapter\s+\w+|Part\s+\w+|Plate\s+\w+|Fig(?:ure)?\.?\s*\d+|\d+(?:\.\d+)*)[.:\s]|'
    r'\s+(?:[ivxlcdm]{1,7}|[IVXLCDM]{1,7}|\d{1,4}(?:\s*[-–,]\s*\d{1,4})*)$)',
  );

  static final RegExp _shortPageNumberTokenRegex = RegExp(
    r'^(?:[ivxlcdm]{1,7}|[IVXLCDM]{1,7}|\d{1,4}(?:\s*[-–,]\s*\d{1,4})*)$',
  );

  static bool isTocOrIndexLine(String line) {
    final t = line.trim();
    if (t.isEmpty || t.length > 140) return false;
    return _tocOrIndexEntryRegex.hasMatch(t);
  }

  @override
  List<String> get supportedExtensions => ['.pdf'];

  @override
  Future<DocumentLayout> parseLayout(String filePath) async {
    final result = await compute(_parsePdfInBackground, filePath);
    var layout = result.layout;

    // Android selective fallback ONLY for missing scanned plates (e.g. CCITT/JBIG2/JP2 figures
    // or full-page plates such as Mandala of Hevajra) so text-only pages remain untouched.
    if (Platform.isAndroid &&
        result.missingPlatePageIndices.isNotEmpty &&
        layout.pages.isNotEmpty) {
      layout = await _rescueMissingAndroidPlates(
        filePath,
        layout,
        result.missingPlatePageIndices,
      );
    }
    return layout;
  }

  static Future<DocumentLayout> _rescueMissingAndroidPlates(
    String filePath,
    DocumentLayout layout,
    List<int> candidates,
  ) async {
    final capped = candidates.take(25).toList();
    final renderedTempPaths = <String>[];
    try {
      final rawMap = await _pdfRendererChannel.invokeMapMethod<dynamic, dynamic>(
        'renderPdfPages',
        <String, dynamic>{
          'path': filePath,
          'pageIndices': capped,
          'maxEdgePx': 1450,
        },
      );
      if (rawMap == null || rawMap.isEmpty) return layout;

      final pages = List<PageLayout>.from(layout.pages, growable: true);
      final images = List<ExtractedImage>.from(
        layout.extractedImages,
        growable: true,
      );

      // Compute cumulative TextBlock end index per page
      final pageEndBlock = <int>[];
      int runningBlocks = 0;
      for (final p in pages) {
        runningBlocks += p.elements.whereType<TextBlock>().length;
        pageEndBlock.add(runningBlocks - 1);
      }

      final sortedPageKeys = rawMap.keys
          .map((k) => k is int ? k : int.tryParse(k.toString()))
          .whereType<int>()
          .where((idx) => idx >= 0 && idx < pages.length)
          .toList()
        ..sort();

      for (final pageIdx in sortedPageKeys) {
        final imgPath = rawMap[pageIdx]?.toString() ??
            rawMap['$pageIdx']?.toString() ??
            '';
        if (imgPath.isEmpty) continue;
        renderedTempPaths.add(imgPath);
        final imgFile = File(imgPath);
        if (!await imgFile.exists()) continue;
        final imgBytes = await imgFile.readAsBytes();
        if (imgBytes.isEmpty) continue;

        final dims = ExtractedImage.probeDimensions(imgBytes);
        if (ExtractedImage.isJunkImage(
          'pdf_plate_${pageIdx + 1}.jpg',
          imgBytes.length,
          width: dims.width,
          height: dims.height,
        )) {
          continue;
        }

        final pageTexts = pages[pageIdx].elements.whereType<TextBlock>().toList();
        final textChars = pageTexts.fold<int>(0, (s, b) => s + b.text.trim().length);
        final isCover =
            images.every((im) => !im.isCover) && pageIdx == 0 && textChars <= 45;
        final anchor = isCover ? -1 : pageEndBlock[pageIdx];

        images.add(
          ExtractedImage(
            bytes: imgBytes,
            isCover: isCover,
            afterBlockIndex: anchor,
            mimeType: 'image/jpeg',
            name: isCover ? 'pdf_cover.jpg' : 'pdf_plate_p${pageIdx + 1}.jpg',
            width: dims.width,
            height: dims.height,
          ),
        );
        pages[pageIdx] = pages[pageIdx].copyWith(
          elements: <DocumentElement>[
            if (isCover)
              DocumentElement.imageBlock(
                imageBytes: imgBytes,
                width: dims.width.toDouble(),
                height: dims.height.toDouble(),
                mimeType: 'image/jpeg',
                altText: 'Cover',
                selfRef: '#/cover',
                readingOrder: -1,
              ),
            ...pages[pageIdx].elements,
            if (!isCover)
              DocumentElement.imageBlock(
                imageBytes: imgBytes,
                width: dims.width.toDouble(),
                height: dims.height.toDouble(),
                mimeType: 'image/jpeg',
                altText: 'Plate p${pageIdx + 1}',
                selfRef: '#/p${pageIdx + 1}/plate',
              ),
          ],
        );
      }

      // Keep extractedImages ordered cleanly: cover first, then ascending afterBlockIndex
      images.sort((a, b) {
        if (a.isCover != b.isCover) return a.isCover ? -1 : 1;
        return a.afterBlockIndex.compareTo(b.afterBlockIndex);
      });

      return layout.copyWith(
        pages: pages,
        extractedImages: images,
      );
    } on MissingPluginException {
      return layout;
    } catch (e) {
      debugPrint('[PdfLayoutParser] Android plate rescue skipped: $e');
      return layout;
    } finally {
      for (final p in renderedTempPaths) {
        try {
          final f = File(p);
          if (await f.exists()) await f.delete();
        } catch (_) {}
      }
    }
  }

  static _PdfParseResult _parsePdfInBackground(String filePath) {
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

        final rawTextLines = textExtractor.extractTextLines(
          startPageIndex: i,
          endPageIndex: i,
        );

        // Sort into visual top-to-bottom / left-to-right reading lines first so
        // TOC titles & right-aligned page numbers share exact row ordering cleanly.
        final sortedRawLines = List<TextLine>.from(rawTextLines, growable: true)
          ..sort((a, b) {
            final rowTol =
                math.max(a.bounds.height, b.bounds.height).clamp(6.0, 24.0) * 0.55;
            if ((a.bounds.top - b.bounds.top).abs() <= rowTol) {
              return a.bounds.left.compareTo(b.bounds.left);
            }
            return a.bounds.top.compareTo(b.bounds.top);
          });

        // Detect TOC / Index / List-of-Plates pages before merging wrapped prose
        int tocHintCount = 0;
        for (int li = 0; li < sortedRawLines.length; li++) {
          final txt = cleanPdfKerning(sortedRawLines[li].text.trim());
          if (isTocOrIndexLine(txt)) tocHintCount++;
          if (li > 0) {
            final prevLine = sortedRawLines[li - 1];
            final curLine = sortedRawLines[li];
            final rowTol = math.max(prevLine.bounds.height, curLine.bounds.height) * 0.55;
            if ((prevLine.bounds.top - curLine.bounds.top).abs() <= rowTol &&
                _shortPageNumberTokenRegex.hasMatch(txt)) {
              tocHintCount++;
            }
          }
        }
        final firstHeading = sortedRawLines.isNotEmpty
            ? cleanPdfKerning(sortedRawLines.first.text.trim()).toLowerCase()
            : '';
        final isTocOrIndexPage = tocHintCount >= 3 ||
            RegExp(r'^(?:contents|table of contents|index|list of (?:plates|illustrations|figures)|فهرست)')
                .hasMatch(firstHeading);

        final extractedLines = <_ExtractedPdfLine>[];

        for (final line in sortedRawLines) {
          final rawLineText = cleanPdfKerning(line.text.trim());
          if (rawLineText.isEmpty) continue;

          final bounds = line.bounds;
          final bool lineLooksToc = isTocOrIndexPage || isTocOrIndexLine(rawLineText);

          // Combine left TOC/index title + right-hand page number/Roman numeral on the SAME Y row
          if (extractedLines.isNotEmpty) {
            final prev = extractedLines.last;
            final sameRowTol = math.max(prev.height, bounds.height) * 0.55;
            final isSameRow = (bounds.top - prev.top).abs() <= sameRowTol &&
                bounds.left > prev.left + prev.width * 0.6;
            if (isSameRow &&
                (isTocOrIndexPage ||
                    _shortPageNumberTokenRegex.hasMatch(rawLineText))) {
              prev.text = '${prev.text}   $rawLineText';
              prev.width = math.max(prev.width, (bounds.left + bounds.width) - prev.left);
              prev.isTocOrIndex = true;
              continue;
            }
          }

          DocItemLabel label = DocItemLabel.text;
          final styleStr = line.fontStyle.toString();
          final looksLikeSentence =
              rawLineText.length > 100 || terminalPunct.hasMatch(rawLineText);
          if (line.fontSize > 22 && !looksLikeSentence) {
            label = DocItemLabel.title;
          } else if (line.fontSize > 17 && !looksLikeSentence) {
            label = DocItemLabel.sectionHeader;
          } else if (line.fontSize > 13 &&
              styleStr.contains('italic') &&
              !looksLikeSentence) {
            label = DocItemLabel.subtitle;
          } else if (rawLineText.startsWith(RegExp(r'^\d+[\.\)]\s')) ||
              rawLineText.startsWith(RegExp(r'^[-•]\s'))) {
            label = DocItemLabel.listItem;
          }

          // Merge visually wrapped PDF prose lines (NEVER collapse TOC/index lines!)
          if (extractedLines.isNotEmpty) {
            final prev = extractedLines.last;
            final isPrevHeader = prev.label == DocItemLabel.title ||
                prev.label == DocItemLabel.sectionHeader;
            final isCurHeader = label == DocItemLabel.title ||
                label == DocItemLabel.sectionHeader;
            final isCurListItem = label == DocItemLabel.listItem;
            final lineGap = bounds.top - (prev.top + prev.height);
            final sameColumn = (bounds.left - prev.left).abs() < 50;
            final isHyphenBreak = RegExp(r'[A-Za-zÀ-ÿ]-$').hasMatch(prev.text) &&
                RegExp(r'^[a-zà-ÿ]').hasMatch(rawLineText);

            final canMerge = !isTocOrIndexPage &&
                !prev.isTocOrIndex &&
                !lineLooksToc &&
                !isPrevHeader &&
                !isCurHeader &&
                !isCurListItem &&
                (!terminalPunct.hasMatch(prev.text) || isHyphenBreak) &&
                sameColumn &&
                lineGap >= -prev.height * 0.5 &&
                lineGap <= prev.height * 2.5 &&
                (line.fontSize - prev.fontSize).abs() < 2.5;

            if (canMerge) {
              if (isHyphenBreak) {
                prev.text =
                    '${prev.text.substring(0, prev.text.length - 1)}$rawLineText';
              } else {
                prev.text = '${prev.text} $rawLineText';
              }
              final right =
                  (bounds.left + bounds.width) > (prev.left + prev.width)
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
              isTocOrIndex: lineLooksToc,
            ),
          );
        }

        for (final el in extractedLines) {
          final finalText = cleanPdfKerning(el.text);
          pageElements.add(
            DocumentElement.textBlock(
              text: finalText,
              orig: finalText,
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

        final sortedElements = _safeSortBlocks(
          pageElements,
          pageWidth,
          allowTwoColumnSplit: !isTocOrIndexPage,
        );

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
      final imageResult = _extractRasterImagesWithAnchors(bytes, pages);

      return _PdfParseResult(
        layout: DocumentLayout(
          pages: pages,
          title: title.isNotEmpty ? cleanPdfKerning(title) : _extractTitleFromPath(filePath),
          author: cleanPdfKerning(author),
          sourceFormat: 'pdf',
          totalPages: pages.length,
          extractedImages: imageResult.images,
        ),
        missingPlatePageIndices: imageResult.missingPlatePageIndices,
      );
    } catch (e) {
      throw Exception('PDF extraction failed: $e');
    } finally {
      document?.dispose();
    }
  }

  /// Extracts embedded raster images & full-page plates (`width > 300 && height > 300`
  /// OR `bytes >= 5120`), skipping icons/logos, and tracks any pages whose scanned plates
  /// require Android PdfRenderer rescue (e.g. CCITT/JBIG2/JP2 or empty-text plate pages).
  static ({List<ExtractedImage> images, List<int> missingPlatePageIndices})
      _extractRasterImagesWithAnchors(
    Uint8List pdfBytes,
    List<PageLayout> pages,
  ) {
    final anchored = <ExtractedImage>[];
    final pagesWithImage = <int>{};
    final pagesWithUnextractedImageObj = <int>{};

    try {
      final pageEndBlock = <int>[];
      int runningBlocks = 0;
      for (final p in pages) {
        runningBlocks += p.elements.whereType<TextBlock>().length;
        pageEndBlock.add(runningBlocks - 1);
      }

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

      void collectXObjImageRefs(
        String xObjText,
        Set<int> outImgIds,
        Set<int> visitedFormIds,
      ) {
        final section =
            RegExp(r'/XObject\s*<<([\s\S]*?)>>').firstMatch(xObjText)?.group(1) ??
                xObjText;
        for (final ref in RegExp(r'/\S+\s+(\d+)\s+\d+\s+R').allMatches(section)) {
          final objId = int.tryParse(ref.group(1)!);
          if (objId == null) continue;
          final target = objRanges[objId];
          if (target == null) continue;
          if (RegExp(r'/Subtype\s*/Image\b').hasMatch(target.$3)) {
            outImgIds.add(objId);
          } else if (RegExp(r'/Subtype\s*/Form\b').hasMatch(target.$3) &&
              visitedFormIds.add(objId)) {
            var formHdr = target.$3;
            final formResRef = RegExp(r'/Resources\s+(\d+)\s+\d+\s+R').firstMatch(formHdr);
            if (formResRef != null) {
              final rid = int.tryParse(formResRef.group(1)!);
              if (rid != null && objRanges.containsKey(rid)) {
                formHdr = '$formHdr\n${objRanges[rid]!.$3}';
              }
            }
            collectXObjImageRefs(formHdr, outImgIds, visitedFormIds);
          }
        }
      }

      bool mappedViaPages = false;
      if (pageObjectIds.length == pages.length && pages.isNotEmpty) {
        final usedImageObjIds = <int>{};
        for (int pIdx = 0; pIdx < pageObjectIds.length; pIdx++) {
          final pageInfo = objRanges[pageObjectIds[pIdx]];
          if (pageInfo == null) continue;
          var pageDict = pageInfo.$3;

          final resRef = RegExp(r'/Resources\s+(\d+)\s+\d+\s+R').firstMatch(pageDict);
          if (resRef != null) {
            final resId = int.tryParse(resRef.group(1)!);
            if (resId != null && objRanges.containsKey(resId)) {
              pageDict = '$pageDict\n${objRanges[resId]!.$3}';
            }
          }
          final xObjDictRef = RegExp(r'/XObject\s+(\d+)\s+\d+\s+R').firstMatch(pageDict);
          var xObjSource = pageDict;
          if (xObjDictRef != null) {
            final xObjId = int.tryParse(xObjDictRef.group(1)!);
            if (xObjId != null && objRanges.containsKey(xObjId)) {
              xObjSource = objRanges[xObjId]!.$3;
            }
          }

          final pageImageIds = <int>{};
          collectXObjImageRefs(xObjSource, pageImageIds, <int>{});

          for (final imgObjId in pageImageIds) {
            if (usedImageObjIds.contains(imgObjId)) continue;
            final imgRange = objRanges[imgObjId];
            if (imgRange == null) continue;
            usedImageObjIds.add(imgObjId);

            final objSlice =
                Uint8List.fromList(pdfBytes.sublist(imgRange.$1, imgRange.$2));
            final imgs =
                MangaLoaderService.extractEmbeddedImagesFromPdfBytes(objSlice);
            if (imgs.isEmpty) {
              pagesWithUnextractedImageObj.add(pIdx);
              continue;
            }
            for (final imgBytes in imgs) {
              final dims = ExtractedImage.probeDimensions(imgBytes);
              if (ExtractedImage.isJunkImage(
                '',
                imgBytes.length,
                width: dims.width,
                height: dims.height,
              )) {
                continue;
              }
              final textCountOnPage =
                  pages[pIdx].elements.whereType<TextBlock>().length;
              final isCover = anchored.isEmpty && pIdx == 0 && textCountOnPage <= 2;
              final anchor = isCover ? -1 : pageEndBlock[pIdx];
              anchored.add(
                ExtractedImage(
                  bytes: imgBytes,
                  isCover: isCover,
                  afterBlockIndex: anchor,
                  mimeType: 'image/jpeg',
                  name: isCover ? 'pdf_cover.jpg' : 'pdf_page_${pIdx + 1}.jpg',
                  width: dims.width,
                  height: dims.height,
                ),
              );
              pages[pIdx] = pages[pIdx].copyWith(
                elements: <DocumentElement>[
                  if (isCover)
                    DocumentElement.imageBlock(
                      imageBytes: imgBytes,
                      width: dims.width.toDouble(),
                      height: dims.height.toDouble(),
                      mimeType: 'image/jpeg',
                      altText: 'Cover',
                      selfRef: '#/cover',
                      readingOrder: -1,
                    ),
                  ...pages[pIdx].elements,
                  if (!isCover)
                    DocumentElement.imageBlock(
                      imageBytes: imgBytes,
                      width: dims.width.toDouble(),
                      height: dims.height.toDouble(),
                      mimeType: 'image/jpeg',
                      altText: 'Image p${pIdx + 1}',
                      selfRef: '#/p${pIdx + 1}/img${anchored.length}',
                    ),
                ],
              );
              pagesWithImage.add(pIdx);
              mappedViaPages = true;
            }
          }
        }
      }

      // Fallback when PDF uses compressed /ObjStm pages: scan embedded images directly
      if (!mappedViaPages && pages.isNotEmpty) {
        final rawImages =
            MangaLoaderService.extractEmbeddedImagesFromPdfBytes(pdfBytes);
        for (int idx = 0; idx < rawImages.length; idx++) {
          final imgBytes = rawImages[idx];
          final dims = ExtractedImage.probeDimensions(imgBytes);
          if (ExtractedImage.isJunkImage(
            '',
            imgBytes.length,
            width: dims.width,
            height: dims.height,
          )) {
            continue;
          }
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
              width: dims.width,
              height: dims.height,
            ),
          );
          pages[targetPageIdx] = pages[targetPageIdx].copyWith(
            elements: <DocumentElement>[
              if (isCover)
                DocumentElement.imageBlock(
                  imageBytes: imgBytes,
                  width: dims.width.toDouble(),
                  height: dims.height.toDouble(),
                  mimeType: 'image/jpeg',
                  altText: 'Cover',
                  selfRef: '#/cover',
                  readingOrder: -1,
                ),
              ...pages[targetPageIdx].elements,
              if (!isCover)
                DocumentElement.imageBlock(
                  imageBytes: imgBytes,
                  width: dims.width.toDouble(),
                  height: dims.height.toDouble(),
                  mimeType: 'image/jpeg',
                  altText: 'Image ${idx + 1}',
                  selfRef: '#/p${targetPageIdx + 1}/img${idx + 1}',
                ),
            ],
          );
          pagesWithImage.add(targetPageIdx);
        }
      }
    } catch (e) {
      debugPrint('[PdfLayoutParser] Non-fatal raster image extraction skip: $e');
    }

    // Identify pages whose plates/illustrations couldn't be extracted via pure Dart
    final missingPlates = <int>[];
    for (int pIdx = 0; pIdx < pages.length; pIdx++) {
      if (pagesWithImage.contains(pIdx)) continue;
      final pageTexts = pages[pIdx].elements.whereType<TextBlock>().toList();
      final totalChars = pageTexts.fold<int>(0, (s, b) => s + b.text.trim().length);
      if (pagesWithUnextractedImageObj.contains(pIdx) ||
          (pageTexts.length <= 2 && totalChars < 60)) {
        missingPlates.add(pIdx);
      }
    }

    return (images: anchored, missingPlatePageIndices: missingPlates);
  }

  static String _extractTitleFromPath(String filePath) {
    final name = filePath.split(Platform.pathSeparator).last;
    return name.replaceAll(RegExp(r'\.[^.]+$'), '');
  }

  /// Preserves strict top-to-bottom reading order and only separates into columns
  /// when genuine parallel columns exist (never splitting TOC/index pages).
  static List<DocumentElement> _safeSortBlocks(
    List<DocumentElement> blocks,
    double pageWidth, {
    bool allowTwoColumnSplit = true,
  }) {
    if (blocks.length <= 1) return blocks;

    final sortedByY = List<DocumentElement>.from(blocks, growable: true)
      ..sort((a, b) {
        if ((a.y - b.y).abs() <= 6.0) {
          return a.x.compareTo(b.x);
        }
        return a.y.compareTo(b.y);
      });

    if (!allowTwoColumnSplit) return sortedByY;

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

    // Only apply two-column split when both left & right prose columns genuinely overlap vertically
    if (leftColumn.length >= 3 && rightColumn.length >= 3) {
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
