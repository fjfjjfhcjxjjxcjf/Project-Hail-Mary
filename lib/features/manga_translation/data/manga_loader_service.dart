import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:archive/archive.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:image/image.dart' as img;
import 'package:path_provider/path_provider.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart' as sfpdf;

import '../domain/models/manga_models.dart';

/// Thrown when a `.cbr` / `.rar` file uses proprietary RAR compression
/// instead of ZIP and cannot be decoded natively in pure Dart.
class UnsupportedComicArchiveException implements Exception {
  final String fileName;
  final String message;

  const UnsupportedComicArchiveException(this.fileName, this.message);

  @override
  String toString() => message;
}

/// Multi-format comic/manga page loader supporting:
/// - Single or multiple images: `.jpg`, `.jpeg`, `.png`, `.webp`, `.bmp`, `.gif`
/// - Comic archives: `.cbz`, `.zip`, and ZIP-backed `.cbr` (with clear Persian alert for RAR `.cbr`/`.rar`)
/// - Manga PDFs: `.pdf` (Android `PdfRenderer` page-to-image + pure-Dart embedded image extractor fallback)
/// Skips `__MACOSX` and hidden files, and sorts naturally (`page_2` before `page_10`).
class MangaLoaderService {
  static const List<String> supportedExtensions = [
    'jpg',
    'jpeg',
    'png',
    'webp',
    'bmp',
    'gif',
    'cbz',
    'zip',
    'cbr',
    'rar',
    'pdf',
  ];

  static const MethodChannel _pdfRendererChannel =
      MethodChannel('com.holkimanyus/pdf_renderer');

  static const int _maxArchiveImages = 250;
  static const int _maxTotalBytes = 150 * 1024 * 1024; // 150 MB safety guard

  /// Opens the system file picker and loads selected images, comic archives, or manga PDFs.
  Future<({String chapterTitle, List<MangaPageItem> pages})?> pickAndLoad() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: supportedExtensions,
      allowMultiple: true,
    );
    if (result == null || result.files.isEmpty) return null;

    final entries = <({String name, Uint8List bytes})>[];
    final chapterTitle = _stripExtension(result.files.first.name);
    int totalBytes = 0;

    for (final pf in result.files) {
      String? path = pf.path;
      File? tempMaterializedFile;
      try {
        if ((path == null || path.isEmpty) && pf.bytes != null) {
          final appTemp = await getTemporaryDirectory();
          tempMaterializedFile = File(
            '${appTemp.path}/hm_pick_${DateTime.now().microsecondsSinceEpoch}.dat',
          );
          await tempMaterializedFile.writeAsBytes(pf.bytes!, flush: true);
          path = tempMaterializedFile.path;
        }
        if (path == null || path.isEmpty) continue;
        final file = File(path);
        final isContentUri = path.startsWith('content://');
        if (!isContentUri && !await file.exists()) continue;

        final ext = pf.name.toLowerCase().split('.').last;

        if (ext == 'cbz' || ext == 'zip' || ext == 'cbr' || ext == 'rar') {
          final rawArchive = pf.bytes ?? await file.readAsBytes();
          if (isZipArchiveBytes(rawArchive)) {
            final extracted = await compute(_extractArchiveImages, rawArchive);
            for (final item in extracted) {
              totalBytes += item.bytes.length;
              if (totalBytes > _maxTotalBytes ||
                  entries.length >= _maxArchiveImages) {
                break;
              }
              entries.add(item);
            }
          } else if (ext == 'cbr' ||
              ext == 'rar' ||
              isRarArchiveBytes(rawArchive)) {
            throw UnsupportedComicArchiveException(
              pf.name,
              'فایل «${pf.name}» یک آرشیو فشرده RAR است و رمزگشایی مستقیم RAR روی دستگاه پشتیبانی نمی‌شود.\n\n'
              'راه‌حل سریع:\n'
              '۱. با برنامه ZArchiver فایل را استخراج کنید و تصاویر را مستقیماً انتخاب نمایید، یا با فرمت ZIP/CBZ ذخیره کنید.\n'
              '۲. یا فایل PDF / CBZ / تصاویر فصل را وارد کنید.',
            );
          } else {
            throw Exception('فایل آرشیو «${pf.name}» فرمت معتبری ندارد.');
          }
        } else if (ext == 'pdf') {
          final pdfPages = await _loadPdfAsImages(
            path,
            pf.name,
            rawBytesOverride: pf.bytes,
          );
          for (final item in pdfPages) {
            totalBytes += item.bytes.length;
            if (totalBytes > _maxTotalBytes ||
                entries.length >= _maxArchiveImages) {
              break;
            }
            entries.add(item);
          }
        } else if (isSupportedImageName(pf.name)) {
          final imgBytes = pf.bytes ?? await file.readAsBytes();
          if (imgBytes.isNotEmpty) {
            totalBytes += imgBytes.length;
            if (totalBytes > _maxTotalBytes ||
                entries.length >= _maxArchiveImages) {
              break;
            }
            entries.add((name: pf.name, bytes: imgBytes));
          }
        }
      } finally {
        if (tempMaterializedFile != null) {
          try {
            if (await tempMaterializedFile.exists()) {
              await tempMaterializedFile.delete();
            }
          } catch (_) {}
        }
      }
    }

    if (entries.isEmpty) {
      throw Exception('هیچ تصویر معتبری در فایل‌های انتخاب‌شده پیدا نشد.');
    }

    // Sort naturally across all picked images / archive entries.
    entries.sort((a, b) => naturalCompare(a.name, b.name));

    final pages = <MangaPageItem>[];
    for (int i = 0; i < entries.length; i++) {
      final e = entries[i];
      final dims = await compute(_readImageDimensions, e.bytes);
      pages.add(
        MangaPageItem(
          pageIndex: i,
          filename: e.name.split('/').last,
          originalBytes: e.bytes,
          width: dims.width,
          height: dims.height,
        ),
      );
    }

    return (chapterTitle: chapterTitle, pages: pages);
  }

  Future<List<({String name, Uint8List bytes})>> _renderPdfViaAndroidChannel(
    String targetPath,
    String stem,
  ) async {
    Directory? tempDir;
    try {
      final renderedPaths = await _pdfRendererChannel.invokeListMethod<String>(
        'renderPdfToImages',
        <String, dynamic>{
          'path': targetPath,
          'maxPages': _maxArchiveImages,
          'maxEdgePx': 1650,
        },
      );
      if (renderedPaths != null && renderedPaths.isNotEmpty) {
        tempDir = File(renderedPaths.first).parent;
        final out = <({String name, Uint8List bytes})>[];
        for (int i = 0; i < renderedPaths.length; i++) {
          final f = File(renderedPaths[i]);
          if (!await f.exists()) continue;
          final bytes = await f.readAsBytes();
          if (bytes.isEmpty) continue;
          final padded = (i + 1).toString().padLeft(3, '0');
          out.add((name: '${stem}_p$padded.jpg', bytes: bytes));
        }
        return out;
      }
      return const [];
    } finally {
      if (tempDir != null) {
        try {
          if (await tempDir.exists()) {
            await tempDir.delete(recursive: true);
          }
        } catch (_) {}
      }
    }
  }

  Future<List<({String name, Uint8List bytes})>> _loadPdfAsImages(
    String path,
    String fileName, {
    Uint8List? rawBytesOverride,
  }) async {
    final stem = _stripExtension(fileName);
    String? nativeError;

    Uint8List? rawBytes = rawBytesOverride;
    if (rawBytes == null && !path.startsWith('content://')) {
      try {
        final f = File(path);
        if (await f.exists()) {
          rawBytes = await f.readAsBytes();
        }
      } catch (e) {
        debugPrint('[MangaLoader] Direct file read failed: $e');
      }
    }

    // Tier 1: Render via Android PdfRenderer using a clean temporary .pdf path
    // in getTemporaryDirectory() (after stripping any stray leading bytes before %PDF-).
    if (Platform.isAndroid) {
      if (rawBytes != null && rawBytes.isNotEmpty) {
        File? tempPdfFile;
        try {
          final appTemp = await getTemporaryDirectory();
          final headerOffset = _indexOfAscii(
            rawBytes,
            '%PDF-',
            0,
            math.min(rawBytes.length, 4096),
          );
          final pdfSlice =
              headerOffset > 0 ? rawBytes.sublist(headerOffset) : rawBytes;
          tempPdfFile = File(
            '${appTemp.path}/hm_manga_pdf_${DateTime.now().microsecondsSinceEpoch}.pdf',
          );
          await tempPdfFile.writeAsBytes(pdfSlice, flush: true);

          final rendered =
              await _renderPdfViaAndroidChannel(tempPdfFile.path, stem);
          if (rendered.isNotEmpty) return rendered;
        } catch (e) {
          nativeError = e.toString();
          debugPrint('[MangaLoader] Tier 1 temp openFile PdfRenderer failed: $e');
        } finally {
          if (tempPdfFile != null) {
            try {
              if (await tempPdfFile.exists()) await tempPdfFile.delete();
            } catch (_) {}
          }
        }
      } else {
        try {
          final rendered = await _renderPdfViaAndroidChannel(path, stem);
          if (rendered.isNotEmpty) return rendered;
        } catch (e) {
          nativeError = e.toString();
          debugPrint('[MangaLoader] Tier 1 URI PdfRenderer failed: $e');
        }
      }

      // Tier 2: Normalize PDF xref/structure with syncfusion_flutter_pdf and re-render via openFile.
      if (rawBytes != null && rawBytes.isNotEmpty) {
        File? normPdfFile;
        sfpdf.PdfDocument? sfDoc;
        try {
          sfDoc = sfpdf.PdfDocument(inputBytes: rawBytes);
          if (sfDoc.pages.count > 0) {
            final normalizedBytes = await sfDoc.save();
            final appTemp = await getTemporaryDirectory();
            normPdfFile = File(
              '${appTemp.path}/hm_norm_pdf_${DateTime.now().microsecondsSinceEpoch}.pdf',
            );
            await normPdfFile.writeAsBytes(normalizedBytes, flush: true);
            final rendered =
                await _renderPdfViaAndroidChannel(normPdfFile.path, stem);
            if (rendered.isNotEmpty) return rendered;
          }
        } catch (e) {
          nativeError ??= e.toString();
          debugPrint('[MangaLoader] Tier 2 Syncfusion normalize PdfRenderer failed: $e');
        } finally {
          sfDoc?.dispose();
          if (normPdfFile != null) {
            try {
              if (await normPdfFile.exists()) await normPdfFile.delete();
            } catch (_) {}
          }
        }
      }
    }

    if (rawBytes == null || rawBytes.isEmpty) {
      throw Exception(
        'امکان خواندن بایت‌های PDF «$fileName» وجود نداشت.'
        '${nativeError != null ? ' ($nativeError)' : ''}',
      );
    }

    // Tier 3: Extract embedded XObject JPEG/PNG/FlateDecode streams or raw JPEG SOI/EOI frames directly.
    final extracted = await compute(extractEmbeddedImagesFromPdfBytes, rawBytes);
    if (extracted.isEmpty) {
      throw Exception(
        'امکان استخراج صفحه از PDF «$fileName» وجود نداشت. لطفاً از فایل CBZ/ZIP یا تصاویر استفاده کنید.'
        '${nativeError != null ? '\n(Native detail: $nativeError)' : ''}',
      );
    }
    return [
      for (int i = 0; i < extracted.length; i++)
        (
          name: '${stem}_p${(i + 1).toString().padLeft(3, '0')}.jpg',
          bytes: extracted[i],
        ),
    ];
  }

  /// Pure-Dart PDF embedded XObject image extractor:
  /// 1) Parses PDF `/Subtype /Image` `stream ... endstream` objects supporting
  ///    `/DCTDecode` (JPEG), raw PNG headers, and `/FlateDecode` RGB/RGBA/Grayscale/CMYK streams.
  /// 2) Falls back to marker-aware JPEG (`FF D8 FF ... FF D9`) scanning.
  /// 3) Final fallback scans raw JPEG SOI/EOI frames (`> 15KB` preferred, or `>= 512B` valid decoded frames).
  static List<Uint8List> extractEmbeddedImagesFromPdfBytes(Uint8List pdfBytes) {
    final xObjectImages = _extractXObjectImageStreams(pdfBytes);
    if (xObjectImages.isNotEmpty) return xObjectImages;
    final markerJpegs = _scanMarkerAwareJpegs(pdfBytes);
    if (markerJpegs.isNotEmpty) return markerJpegs;
    return _scanRawJpegFramesFallback(pdfBytes);
  }

  static List<Uint8List> _extractXObjectImageStreams(Uint8List pdfBytes) {
    final images = <Uint8List>[];
    final len = pdfBytes.length;
    int pos = 0;

    while (pos < len && images.length < _maxArchiveImages) {
      final streamKw = _indexOfAscii(pdfBytes, 'stream', pos, len);
      if (streamKw < 0) break;

      // Validate 'stream' keyword boundary and EOL
      final beforeOk = streamKw == 0 ||
          pdfBytes[streamKw - 1] <= 32 ||
          pdfBytes[streamKw - 1] == 0x3E /* > */;
      if (!beforeOk) {
        pos = streamKw + 6;
        continue;
      }

      int dataStart = streamKw + 6;
      if (dataStart < len && pdfBytes[dataStart] == 0x0D) {
        dataStart++;
        if (dataStart < len && pdfBytes[dataStart] == 0x0A) {
          dataStart++;
        }
      } else if (dataStart < len && pdfBytes[dataStart] == 0x0A) {
        dataStart++;
      } else {
        // Not a real PDF stream keyword (e.g. "endstream" or "/Length")
        pos = streamKw + 6;
        continue;
      }

      // Inspect preceding object dictionary window
      final dictWindowStart = math.max(0, streamKw - 2048);
      final dictStr = latin1.decode(
        pdfBytes.sublist(dictWindowStart, streamKw),
        allowInvalid: true,
      );
      final dictStart = dictStr.lastIndexOf('<<');
      final dict = dictStart >= 0 ? dictStr.substring(dictStart) : dictStr;

      final endStreamKw = _indexOfAscii(pdfBytes, 'endstream', dataStart, len);
      if (endStreamKw < 0) break;

      int dataEnd = endStreamKw;
      while (dataEnd > dataStart &&
          (pdfBytes[dataEnd - 1] == 0x0A || pdfBytes[dataEnd - 1] == 0x0D)) {
        // Only trim trailing EOL right before endstream (keep explicit /Length if valid)
        dataEnd--;
        break;
      }
      if (dataEnd > dataStart &&
          pdfBytes[dataEnd - 1] == 0x0D &&
          dataEnd == endStreamKw - 1) {
        dataEnd--;
      }

      // Prefer explicit direct numeric /Length (skip indirect refs like /Length 12 0 R)
      final lenMatch = RegExp(r'/Length\s+(\d+)(?!\s+\d+\s+R\b)').firstMatch(dict);
      if (lenMatch != null) {
        final declaredLen = int.tryParse(lenMatch.group(1)!);
        if (declaredLen != null &&
            declaredLen > 0 &&
            dataStart + declaredLen <= endStreamKw) {
          dataEnd = dataStart + declaredLen;
        }
      }

      pos = endStreamKw + 9;
      if (dataEnd - dataStart < 64) continue;

      final isImageObj = RegExp(r'/Subtype\s*/Image\b').hasMatch(dict);
      final streamSlice = Uint8List.fromList(pdfBytes.sublist(dataStart, dataEnd));
      final hasJpegMagic = streamSlice.length >= 3 &&
          streamSlice[0] == 0xFF &&
          streamSlice[1] == 0xD8 &&
          streamSlice[2] == 0xFF;
      final hasPngMagic = streamSlice.length >= 4 &&
          streamSlice[0] == 0x89 &&
          streamSlice[1] == 0x50 &&
          streamSlice[2] == 0x4E &&
          streamSlice[3] == 0x47;

      if (!isImageObj && !hasJpegMagic && !hasPngMagic) {
        continue;
      }

      final hasFlate = dict.contains('/FlateDecode');
      final hasDct = dict.contains('/DCTDecode');

      if (hasJpegMagic || (hasDct && !hasFlate)) {
        final decoded = img.decodeJpg(streamSlice);
        if (decoded != null && decoded.width >= 64 && decoded.height >= 64) {
          images.add(streamSlice);
        }
        continue;
      }

      if (hasPngMagic) {
        final decoded = img.decodePng(streamSlice);
        if (decoded != null && decoded.width >= 64 && decoded.height >= 64) {
          images.add(Uint8List.fromList(img.encodeJpg(decoded, quality: 92)));
        }
        continue;
      }

      if (hasFlate) {
        try {
          final inflated = Uint8List.fromList(ZLibDecoder().decodeBytes(streamSlice));
          if (hasDct ||
              (inflated.length >= 3 &&
                  inflated[0] == 0xFF &&
                  inflated[1] == 0xD8 &&
                  inflated[2] == 0xFF)) {
            final decoded = img.decodeJpg(inflated);
            if (decoded != null && decoded.width >= 64 && decoded.height >= 64) {
              images.add(inflated);
            }
            continue;
          }

          final width = _parseDictInt(dict, r'/Width\s+(\d+)');
          final height = _parseDictInt(dict, r'/Height\s+(\d+)');
          final bpc = _parseDictInt(dict, r'/BitsPerComponent\s+(\d+)') ?? 8;
          if (width == null || height == null || width < 64 || height < 64) {
            continue;
          }

          if (bpc == 1) {
            final rowBytes = (width + 7) ~/ 8;
            if (inflated.length >= rowBytes * height) {
              final outImg = img.Image(width: width, height: height);
              for (int y = 0; y < height; y++) {
                final rowStart = y * rowBytes;
                for (int x = 0; x < width; x++) {
                  final b = inflated[rowStart + (x >> 3)];
                  final bit = (b >> (7 - (x & 7))) & 1;
                  final v = bit == 1 ? 255 : 0;
                  outImg.setPixelRgb(x, y, v, v, v);
                }
              }
              images.add(Uint8List.fromList(img.encodeJpg(outImg, quality: 92)));
            }
            continue;
          }
          if (bpc != 8) continue;

          int channels = 3;
          final bool isCmyk = dict.contains('/DeviceCMYK');
          if (dict.contains('/DeviceGray')) {
            channels = 1;
          } else if (isCmyk) {
            channels = 4;
          } else {
            channels = _parseDictInt(dict, r'/Colors\s+(\d+)') ?? 3;
          }

          final predictor = _parseDictInt(dict, r'/Predictor\s+(\d+)') ?? 1;
          final pixels = predictor >= 10
              ? _unfilterPngPredictor(inflated, width, height, channels)
              : inflated;
          if (pixels == null || pixels.length < width * height * channels) {
            continue;
          }

          final outImg = img.Image(width: width, height: height);
          int p = 0;
          for (int y = 0; y < height; y++) {
            for (int x = 0; x < width; x++) {
              if (channels == 1) {
                final g = pixels[p++];
                outImg.setPixelRgb(x, y, g, g, g);
              } else if (channels == 3) {
                final r = pixels[p++];
                final g = pixels[p++];
                final b = pixels[p++];
                outImg.setPixelRgb(x, y, r, g, b);
              } else if (channels == 4) {
                if (isCmyk) {
                  final c = pixels[p++] / 255.0;
                  final m = pixels[p++] / 255.0;
                  final yk = pixels[p++] / 255.0;
                  final k = pixels[p++] / 255.0;
                  final r = (255.0 * (1.0 - c) * (1.0 - k)).round().clamp(0, 255);
                  final g = (255.0 * (1.0 - m) * (1.0 - k)).round().clamp(0, 255);
                  final b = (255.0 * (1.0 - yk) * (1.0 - k)).round().clamp(0, 255);
                  outImg.setPixelRgb(x, y, r, g, b);
                } else {
                  final r = pixels[p++];
                  final g = pixels[p++];
                  final b = pixels[p++];
                  final a = pixels[p++] / 255.0;
                  outImg.setPixelRgb(
                    x,
                    y,
                    (r * a + 255 * (1 - a)).round().clamp(0, 255),
                    (g * a + 255 * (1 - a)).round().clamp(0, 255),
                    (b * a + 255 * (1 - a)).round().clamp(0, 255),
                  );
                }
              }
            }
          }
          images.add(Uint8List.fromList(img.encodeJpg(outImg, quality: 92)));
        } catch (e) {
          debugPrint('[MangaLoader] Flate image XObject skip: $e');
        }
      }
    }
    return images;
  }

  /// Marker-aware JPEG scanner (`FF D8 FF ... FF D9`) that respects segment lengths
  /// (so EXIF thumbnails never truncate main JPEG streams).
  static List<Uint8List> _scanMarkerAwareJpegs(Uint8List pdfBytes) {
    final images = <Uint8List>[];
    int i = 0;
    final len = pdfBytes.length;

    while (i + 3 < len && images.length < _maxArchiveImages) {
      if (pdfBytes[i] == 0xFF &&
          pdfBytes[i + 1] == 0xD8 &&
          pdfBytes[i + 2] == 0xFF) {
        final endOffset = _findJpegEndOffset(pdfBytes, i);
        if (endOffset != null && endOffset - i >= 512) {
          final slice = Uint8List.fromList(pdfBytes.sublist(i, endOffset));
          final decoded = img.decodeJpg(slice);
          if (decoded != null && decoded.width >= 64 && decoded.height >= 64) {
            images.add(slice);
            i = endOffset;
            continue;
          }
        }
      }
      i++;
    }
    return images;
  }

  /// Final raw SOI (`FF D8 FF`) -> EOI (`FF D9`) JPEG frame scanner focusing on
  /// comic page frames (> 15 KB first, then >= 512 B) when marker-walking hits odd APP headers.
  static List<Uint8List> _scanRawJpegFramesFallback(Uint8List pdfBytes) {
    final images = <Uint8List>[];
    int i = 0;
    final len = pdfBytes.length;

    while (i + 3 < len && images.length < _maxArchiveImages) {
      if (pdfBytes[i] == 0xFF &&
          pdfBytes[i + 1] == 0xD8 &&
          pdfBytes[i + 2] == 0xFF) {
        int j = i + 3;
        int? matchedEnd;
        final maxEnd = math.min(len, i + 25 * 1024 * 1024);
        while (j + 1 < maxEnd) {
          if (pdfBytes[j] == 0xFF && pdfBytes[j + 1] == 0xD9) {
            final candidateEnd = j + 2;
            if (candidateEnd - i >= 15360) {
              final slice = Uint8List.fromList(pdfBytes.sublist(i, candidateEnd));
              final decoded = img.decodeJpg(slice);
              if (decoded != null && decoded.width >= 64 && decoded.height >= 64) {
                images.add(slice);
                matchedEnd = candidateEnd;
                break;
              }
            }
          }
          j++;
        }
        if (matchedEnd != null) {
          i = matchedEnd;
          continue;
        }
      }
      i++;
    }
    return images;
  }

  static int? _findJpegEndOffset(Uint8List data, int start) {
    final maxEnd = math.min(data.length, start + 25 * 1024 * 1024);
    int pos = start + 2;
    bool inScan = false;

    while (pos + 1 < maxEnd) {
      if (!inScan) {
        if (data[pos] != 0xFF) return null;
        while (pos < maxEnd && data[pos] == 0xFF) {
          pos++;
        }
        if (pos >= maxEnd) return null;
        final marker = data[pos++];
        if (marker == 0xD9) return pos; // EOI
        if (marker == 0xD8 || marker == 0x01 || (marker >= 0xD0 && marker <= 0xD7)) {
          continue;
        }
        if (pos + 1 >= maxEnd) return null;
        final segLen = (data[pos] << 8) | data[pos + 1];
        if (segLen < 2 || pos + segLen > maxEnd) return null;
        pos += segLen;
        if (marker == 0xDA) {
          inScan = true; // Enter entropy-coded scan data
        }
      } else {
        if (data[pos] == 0xFF) {
          if (pos + 1 >= maxEnd) return null;
          final next = data[pos + 1];
          if (next == 0x00 || (next >= 0xD0 && next <= 0xD7) || next == 0xFF) {
            pos += (next == 0xFF) ? 1 : 2;
            continue;
          }
          if (next == 0xD9) return pos + 2; // Real EOI after scan
          inScan = false;
          continue;
        }
        pos++;
      }
    }
    return null;
  }

  static Uint8List? _unfilterPngPredictor(
    Uint8List raw,
    int width,
    int height,
    int channels,
  ) {
    final rowBytes = width * channels;
    final stride = rowBytes + 1;
    if (raw.length < height * stride) return null;
    final out = Uint8List(height * rowBytes);

    for (int y = 0; y < height; y++) {
      final srcRow = y * stride;
      final dstRow = y * rowBytes;
      final filterType = raw[srcRow];
      for (int x = 0; x < rowBytes; x++) {
        final filt = raw[srcRow + 1 + x];
        final a = x >= channels ? out[dstRow + x - channels] : 0;
        final b = y > 0 ? out[(y - 1) * rowBytes + x] : 0;
        final c = (y > 0 && x >= channels) ? out[(y - 1) * rowBytes + x - channels] : 0;
        int val;
        switch (filterType) {
          case 0:
            val = filt;
            break;
          case 1:
            val = (filt + a) & 0xFF;
            break;
          case 2:
            val = (filt + b) & 0xFF;
            break;
          case 3:
            val = (filt + ((a + b) >> 1)) & 0xFF;
            break;
          case 4:
            final p = a + b - c;
            final pa = (p - a).abs();
            final pb = (p - b).abs();
            final pc = (p - c).abs();
            final pr = (pa <= pb && pa <= pc) ? a : (pb <= pc ? b : c);
            val = (filt + pr) & 0xFF;
            break;
          default:
            return null;
        }
        out[dstRow + x] = val;
      }
    }
    return out;
  }

  static int? _parseDictInt(String dict, String pattern) {
    final m = RegExp(pattern).firstMatch(dict);
    return m == null ? null : int.tryParse(m.group(1)!);
  }

  static int _indexOfAscii(Uint8List bytes, String needle, int start, int end) {
    final units = needle.codeUnits;
    final limit = math.min(end, bytes.length) - units.length;
    for (int i = start; i <= limit; i++) {
      bool match = true;
      for (int j = 0; j < units.length; j++) {
        if (bytes[i + j] != units[j]) {
          match = false;
          break;
        }
      }
      if (match) return i;
    }
    return -1;
  }

  static bool isZipArchiveBytes(Uint8List bytes) {
    if (bytes.length < 4) return false;
    return bytes[0] == 0x50 &&
        bytes[1] == 0x4B &&
        ((bytes[2] == 0x03 && bytes[3] == 0x04) ||
            (bytes[2] == 0x05 && bytes[3] == 0x06));
  }

  static bool isRarArchiveBytes(Uint8List bytes) {
    if (bytes.length < 4) return false;
    // "Rar!"
    return bytes[0] == 0x52 &&
        bytes[1] == 0x61 &&
        bytes[2] == 0x72 &&
        bytes[3] == 0x21;
  }

  /// Extracts valid image entries from a CBZ/ZIP archive in a background isolate.
  static List<({String name, Uint8List bytes})> _extractArchiveImages(
    Uint8List archiveBytes,
  ) {
    final archive = ZipDecoder().decodeBytes(archiveBytes);
    final items = <({String name, Uint8List bytes})>[];
    int total = 0;

    for (final f in archive.files) {
      if (!f.isFile) continue;
      if (!isSupportedImageName(f.name)) continue;

      final raw = f.content;
      if (raw is! List<int> || raw.isEmpty) continue;
      final bytes = raw is Uint8List ? raw : Uint8List.fromList(raw);
      if (bytes.length > 25 * 1024 * 1024) continue;

      total += bytes.length;
      if (total > _maxTotalBytes || items.length >= _maxArchiveImages) break;

      items.add((name: f.name, bytes: bytes));
    }

    items.sort((a, b) => naturalCompare(a.name, b.name));
    return items;
  }

  static ({int width, int height}) _readImageDimensions(Uint8List bytes) {
    try {
      final decoded = img.decodeImage(bytes);
      if (decoded != null) {
        return (width: decoded.width, height: decoded.height);
      }
    } catch (e) {
      debugPrint('[MangaLoader] Dimension decode failed: $e');
    }
    return (width: 0, height: 0);
  }

  static bool isSupportedImageName(String name) {
    final lower = name.toLowerCase();
    if (lower.startsWith('__macosx/') || lower.contains('/__macosx/')) {
      return false;
    }
    final base = lower.split('/').last;
    if (base.startsWith('.') || base.startsWith('._') || base == '.ds_store') {
      return false;
    }
    return lower.endsWith('.jpg') ||
        lower.endsWith('.jpeg') ||
        lower.endsWith('.png') ||
        lower.endsWith('.webp') ||
        lower.endsWith('.bmp') ||
        lower.endsWith('.gif');
  }

  static String _stripExtension(String name) {
    final clean = name.replaceAll(RegExp(r'\.[^.]+$'), '').trim();
    return clean.isEmpty ? 'manga_chapter' : clean;
  }

  /// Natural alphanumeric sort so `page_2.jpg` comes before `page_10.jpg`.
  static int naturalCompare(String a, String b) {
    final aParts = _splitNatural(a.toLowerCase());
    final bParts = _splitNatural(b.toLowerCase());
    final maxLen = math.min(aParts.length, bParts.length);

    for (int i = 0; i < maxLen; i++) {
      final aNum = int.tryParse(aParts[i]);
      final bNum = int.tryParse(bParts[i]);
      if (aNum != null && bNum != null) {
        final cmp = aNum.compareTo(bNum);
        if (cmp != 0) return cmp;
      } else {
        final cmp = aParts[i].compareTo(bParts[i]);
        if (cmp != 0) return cmp;
      }
    }
    return aParts.length.compareTo(bParts.length);
  }

  static List<String> _splitNatural(String s) {
    final parts = <String>[];
    final buf = StringBuffer();
    bool? prevDigit;
    for (int i = 0; i < s.length; i++) {
      final ch = s[i];
      final isDigit = ch.codeUnitAt(0) >= 48 && ch.codeUnitAt(0) <= 57;
      if (prevDigit != null && prevDigit != isDigit) {
        parts.add(buf.toString());
        buf.clear();
      }
      buf.write(ch);
      prevDigit = isDigit;
    }
    if (buf.isNotEmpty) parts.add(buf.toString());
    return parts;
  }
}
