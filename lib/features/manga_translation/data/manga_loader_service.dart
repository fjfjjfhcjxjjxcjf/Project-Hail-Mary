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
  ///    `/DCTDecode` (JPEG), raw PNG headers, and `/FlateDecode` RGB/RGBA/Grayscale/CMYK/Indexed streams.
  /// 2) Resolves indirect `/ColorSpace` (`/Indexed`, `/ICCBased`) and skips `/SMask` & `/Type /Mask` objects.
  /// 3) Falls back to marker-aware JPEG (`FF D8 FF ... FF D9`) scanning excluding mask ranges.
  /// 4) Final fallback scans raw JPEG SOI/EOI frames excluding mask ranges.
  static List<Uint8List> extractEmbeddedImagesFromPdfBytes(
    Uint8List pdfBytes, {
    Uint8List? fullPdfBytes,
    int? targetObjectId,
    bool excludeMasks = true,
  }) {
    if (pdfBytes.length < 32 &&
        (fullPdfBytes == null || fullPdfBytes.length < 32)) {
      return const <Uint8List>[];
    }
    final contextBytes = fullPdfBytes ?? pdfBytes;
    final pdfIndex = _PdfObjectResolver.parse(
      contextBytes,
      excludeMasks: excludeMasks,
    );

    if (targetObjectId != null) {
      if (excludeMasks && pdfIndex.excludedMaskIds.contains(targetObjectId)) {
        return const <Uint8List>[];
      }
      final obj = pdfIndex.objects[targetObjectId];
      if (obj != null && obj.streamStart != null && obj.streamEnd != null) {
        final single = _decodeSingleImageXObject(
          sourceBytes: contextBytes,
          dict: obj.dict,
          dataStart: obj.streamStart!,
          dataEnd: obj.streamEnd!,
          resolver: pdfIndex,
          excludeMasks: excludeMasks,
          objectId: targetObjectId,
        );
        return single != null ? <Uint8List>[single] : const <Uint8List>[];
      }
    }

    final xObjectImages = _extractXObjectImageStreams(
      pdfBytes,
      resolver: pdfIndex,
      excludeMasks: excludeMasks,
    );
    if (xObjectImages.isNotEmpty) return xObjectImages;
    if (targetObjectId != null) return const <Uint8List>[];

    final excludedRanges =
        excludeMasks ? pdfIndex.excludedByteRanges : const <(int, int)>[];
    final markerJpegs = _scanMarkerAwareJpegs(
      pdfBytes,
      excludedRanges: excludedRanges,
    );
    if (markerJpegs.isNotEmpty) return markerJpegs;
    return _scanRawJpegFramesFallback(
      pdfBytes,
      excludedRanges: excludedRanges,
    );
  }

  static bool _isOffsetInExcludedRanges(
    int offset,
    List<(int, int)> excludedRanges,
  ) {
    for (final r in excludedRanges) {
      if (offset >= r.$1 && offset < r.$2) return true;
    }
    return false;
  }

  static bool _isAllPureWhite(img.Image decoded) {
    final w = decoded.width;
    final h = decoded.height;
    if (w <= 0 || h <= 0) return true;
    final stepX = math.max(1, w ~/ 16);
    final stepY = math.max(1, h ~/ 16);
    for (int y = 0; y < h; y += stepY) {
      for (int x = 0; x < w; x += stepX) {
        final p = decoded.getPixel(x, y);
        if (p.r < 252 || p.g < 252 || p.b < 252) {
          return false;
        }
      }
    }
    return true;
  }

  static Uint8List? _decodeSingleImageXObject({
    required Uint8List sourceBytes,
    required String dict,
    required int dataStart,
    required int dataEnd,
    required _PdfObjectResolver resolver,
    required bool excludeMasks,
    int? objectId,
  }) {
    if (dataEnd - dataStart < 32) return null;
    if (excludeMasks) {
      if (objectId != null && resolver.excludedMaskIds.contains(objectId)) {
        return null;
      }
      if (RegExp(r'/ImageMask\s+true\b').hasMatch(dict)) {
        return null;
      }
    }

    final isImageObj = RegExp(r'/Subtype\s*/Image\b').hasMatch(dict);
    final streamSlice = Uint8List.fromList(sourceBytes.sublist(dataStart, dataEnd));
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
      return null;
    }

    final hasFlate = dict.contains('/FlateDecode');
    final hasDct = dict.contains('/DCTDecode');

    if (hasJpegMagic || (hasDct && !hasFlate)) {
      final decoded = img.decodeJpg(streamSlice);
      if (decoded != null &&
          decoded.width >= 64 &&
          decoded.height >= 64 &&
          (!excludeMasks || !_isAllPureWhite(decoded))) {
        return streamSlice;
      }
      return null;
    }

    if (hasPngMagic) {
      final decoded = img.decodePng(streamSlice);
      if (decoded != null &&
          decoded.width >= 64 &&
          decoded.height >= 64 &&
          (!excludeMasks || !_isAllPureWhite(decoded))) {
        return Uint8List.fromList(img.encodeJpg(decoded, quality: 92));
      }
      return null;
    }

    if (hasFlate) {
      try {
        final inflated =
            Uint8List.fromList(ZLibDecoder().decodeBytes(streamSlice));
        if (hasDct ||
            (inflated.length >= 3 &&
                inflated[0] == 0xFF &&
                inflated[1] == 0xD8 &&
                inflated[2] == 0xFF)) {
          final decoded = img.decodeJpg(inflated);
          if (decoded != null &&
              decoded.width >= 64 &&
              decoded.height >= 64 &&
              (!excludeMasks || !_isAllPureWhite(decoded))) {
            return inflated;
          }
          return null;
        }

        final width = _parseDictInt(dict, r'/Width\s+(\d+)');
        final height = _parseDictInt(dict, r'/Height\s+(\d+)');
        final bpc = _parseDictInt(dict, r'/BitsPerComponent\s+(\d+)') ?? 8;
        if (width == null || height == null || width < 64 || height < 64) {
          return null;
        }

        final csInfo = resolver.resolveColorSpace(dict);
        if (csInfo.indexedPalette != null &&
            (bpc == 1 || bpc == 2 || bpc == 4 || bpc == 8)) {
          final packedRowBytes = (width * bpc + 7) ~/ 8;
          final predictor = _parseDictInt(dict, r'/Predictor\s+(\d+)') ?? 1;
          Uint8List? unpacked = inflated;
          if (predictor >= 10) {
            unpacked =
                _unfilterPngPredictor(inflated, packedRowBytes, height, 1);
          }
          if (unpacked == null || unpacked.length < packedRowBytes * height) {
            return null;
          }
          final pal = csInfo.indexedPalette!;
          final baseCh = csInfo.indexedBaseChannels;
          final maxPalIdx = math.max(0, (pal.length ~/ baseCh) - 1);
          final outImg = img.Image(width: width, height: height);
          final maskBits = (1 << bpc) - 1;
          final perByte = 8 ~/ bpc;

          for (int y = 0; y < height; y++) {
            final rowStart = y * packedRowBytes;
            for (int x = 0; x < width; x++) {
              final int rawIdx;
              if (bpc == 8) {
                rawIdx = unpacked[rowStart + x];
              } else {
                final b = unpacked[rowStart + (x ~/ perByte)];
                final shift = 8 - bpc * ((x % perByte) + 1);
                rawIdx = (b >> shift) & maskBits;
              }
              final pi = rawIdx.clamp(0, maxPalIdx);
              if (baseCh == 1) {
                final g = pal[pi];
                outImg.setPixelRgb(x, y, g, g, g);
              } else if (baseCh == 4) {
                final pOff = pi * 4;
                final c = pal[pOff] / 255.0;
                final m = pal[pOff + 1] / 255.0;
                final yk = pal[pOff + 2] / 255.0;
                final k = pal[pOff + 3] / 255.0;
                outImg.setPixelRgb(
                  x,
                  y,
                  (255.0 * (1.0 - c) * (1.0 - k)).round().clamp(0, 255),
                  (255.0 * (1.0 - m) * (1.0 - k)).round().clamp(0, 255),
                  (255.0 * (1.0 - yk) * (1.0 - k)).round().clamp(0, 255),
                );
              } else {
                final pOff = pi * 3;
                outImg.setPixelRgb(
                  x,
                  y,
                  pal[pOff],
                  pal[pOff + 1],
                  pal[pOff + 2],
                );
              }
            }
          }
          if (excludeMasks && _isAllPureWhite(outImg)) return null;
          return Uint8List.fromList(img.encodeJpg(outImg, quality: 92));
        }

        if (bpc == 1) {
          final rowBytes = (width + 7) ~/ 8;
          if (inflated.length >= rowBytes * height) {
            final invertBits =
                RegExp(r'/Decode\s*\[\s*1(?:\.0+)?\s+0(?:\.0+)?\s*\]')
                    .hasMatch(dict);
            final outImg = img.Image(width: width, height: height);
            for (int y = 0; y < height; y++) {
              final rowStart = y * rowBytes;
              for (int x = 0; x < width; x++) {
                final b = inflated[rowStart + (x >> 3)];
                var bit = (b >> (7 - (x & 7))) & 1;
                if (invertBits) bit = 1 - bit;
                final v = bit == 1 ? 255 : 0;
                outImg.setPixelRgb(x, y, v, v, v);
              }
            }
            if (excludeMasks && _isAllPureWhite(outImg)) return null;
            return Uint8List.fromList(img.encodeJpg(outImg, quality: 92));
          }
          return null;
        }
        if (bpc != 8) return null;

        int channels = csInfo.channels;
        final bool isCmyk = csInfo.isCmyk;
        final explicitColors = _parseDictInt(dict, r'/Colors\s+(\d+)');
        if (explicitColors != null &&
            (explicitColors == 1 ||
                explicitColors == 3 ||
                explicitColors == 4)) {
          channels = explicitColors;
        }

        final predictor = _parseDictInt(dict, r'/Predictor\s+(\d+)') ?? 1;
        final pixels = predictor >= 10
            ? _unfilterPngPredictor(inflated, width, height, channels)
            : inflated;
        if (pixels == null || pixels.length < width * height * channels) {
          return null;
        }

        final invertGray = channels == 1 &&
            RegExp(r'/Decode\s*\[\s*1(?:\.0+)?\s+0(?:\.0+)?\s*\]')
                .hasMatch(dict);
        final outImg = img.Image(width: width, height: height);
        int p = 0;
        for (int y = 0; y < height; y++) {
          for (int x = 0; x < width; x++) {
            if (channels == 1) {
              var g = pixels[p++];
              if (invertGray) g = 255 - g;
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
                final r =
                    (255.0 * (1.0 - c) * (1.0 - k)).round().clamp(0, 255);
                final g =
                    (255.0 * (1.0 - m) * (1.0 - k)).round().clamp(0, 255);
                final b =
                    (255.0 * (1.0 - yk) * (1.0 - k)).round().clamp(0, 255);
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
        if (excludeMasks && _isAllPureWhite(outImg)) return null;
        return Uint8List.fromList(img.encodeJpg(outImg, quality: 92));
      } catch (e) {
        debugPrint('[MangaLoader] Flate image XObject skip: $e');
      }
    }
    return null;
  }

  static List<Uint8List> _extractXObjectImageStreams(
    Uint8List pdfBytes, {
    required _PdfObjectResolver resolver,
    required bool excludeMasks,
  }) {
    final images = <Uint8List>[];
    final len = pdfBytes.length;
    int pos = 0;

    while (pos < len && images.length < _maxArchiveImages) {
      final streamKw = _indexOfAscii(pdfBytes, 'stream', pos, len);
      if (streamKw < 0) break;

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
        pos = streamKw + 6;
        continue;
      }

      final dictWindowStart = math.max(0, streamKw - 2048);
      final dictStr = latin1.decode(
        pdfBytes.sublist(dictWindowStart, streamKw),
        allowInvalid: true,
      );
      final objMatch =
          RegExp(r'(\d+)\s+\d+\s+obj\b').allMatches(dictStr).toList();
      final int? enclosingObjId = objMatch.isNotEmpty
          ? int.tryParse(objMatch.last.group(1)!)
          : null;
      final dictStart = dictStr.lastIndexOf('<<');
      final dict = dictStart >= 0 ? dictStr.substring(dictStart) : dictStr;

      final endStreamKw = _indexOfAscii(pdfBytes, 'endstream', dataStart, len);
      if (endStreamKw < 0) break;

      int dataEnd = endStreamKw;
      while (dataEnd > dataStart &&
          (pdfBytes[dataEnd - 1] == 0x0A || pdfBytes[dataEnd - 1] == 0x0D)) {
        dataEnd--;
        break;
      }
      if (dataEnd > dataStart &&
          pdfBytes[dataEnd - 1] == 0x0D &&
          dataEnd == endStreamKw - 1) {
        dataEnd--;
      }

      final lenMatch =
          RegExp(r'/Length\s+(\d+)(?!\s+\d+\s+R\b)').firstMatch(dict);
      if (lenMatch != null) {
        final declaredLen = int.tryParse(lenMatch.group(1)!);
        if (declaredLen != null &&
            declaredLen > 0 &&
            dataStart + declaredLen <= endStreamKw) {
          dataEnd = dataStart + declaredLen;
        }
      }

      pos = endStreamKw + 9;
      final decoded = _decodeSingleImageXObject(
        sourceBytes: pdfBytes,
        dict: dict,
        dataStart: dataStart,
        dataEnd: dataEnd,
        resolver: resolver,
        excludeMasks: excludeMasks,
        objectId: enclosingObjId,
      );
      if (decoded != null) {
        images.add(decoded);
      }
    }
    return images;
  }

  /// Marker-aware JPEG scanner (`FF D8 FF ... FF D9`) that respects segment lengths
  /// (so EXIF thumbnails never truncate main JPEG streams).
  static List<Uint8List> _scanMarkerAwareJpegs(
    Uint8List pdfBytes, {
    List<(int, int)> excludedRanges = const <(int, int)>[],
  }) {
    final images = <Uint8List>[];
    int i = 0;
    final len = pdfBytes.length;

    while (i + 3 < len && images.length < _maxArchiveImages) {
      if (pdfBytes[i] == 0xFF &&
          pdfBytes[i + 1] == 0xD8 &&
          pdfBytes[i + 2] == 0xFF) {
        if (excludedRanges.isNotEmpty &&
            _isOffsetInExcludedRanges(i, excludedRanges)) {
          i += 3;
          continue;
        }
        final endOffset = _findJpegEndOffset(pdfBytes, i);
        if (endOffset != null && endOffset - i >= 512) {
          final slice = Uint8List.fromList(pdfBytes.sublist(i, endOffset));
          final decoded = img.decodeJpg(slice);
          if (decoded != null &&
              decoded.width >= 64 &&
              decoded.height >= 64 &&
              !_isAllPureWhite(decoded)) {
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
  static List<Uint8List> _scanRawJpegFramesFallback(
    Uint8List pdfBytes, {
    List<(int, int)> excludedRanges = const <(int, int)>[],
  }) {
    final images = <Uint8List>[];
    int i = 0;
    final len = pdfBytes.length;

    while (i + 3 < len && images.length < _maxArchiveImages) {
      if (pdfBytes[i] == 0xFF &&
          pdfBytes[i + 1] == 0xD8 &&
          pdfBytes[i + 2] == 0xFF) {
        if (excludedRanges.isNotEmpty &&
            _isOffsetInExcludedRanges(i, excludedRanges)) {
          i += 3;
          continue;
        }
        int j = i + 3;
        int? matchedEnd;
        final maxEnd = math.min(len, i + 25 * 1024 * 1024);
        while (j + 1 < maxEnd) {
          if (pdfBytes[j] == 0xFF && pdfBytes[j + 1] == 0xD9) {
            final candidateEnd = j + 2;
            if (candidateEnd - i >= 15360) {
              final slice = Uint8List.fromList(pdfBytes.sublist(i, candidateEnd));
              final decoded = img.decodeJpg(slice);
              if (decoded != null &&
                  decoded.width >= 64 &&
                  decoded.height >= 64 &&
                  !_isAllPureWhite(decoded)) {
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

class _PdfObjEntry {
  final int id;
  final int start;
  final int end;
  final String dict;
  final int? streamStart;
  final int? streamEnd;

  const _PdfObjEntry({
    required this.id,
    required this.start,
    required this.end,
    required this.dict,
    this.streamStart,
    this.streamEnd,
  });
}

class _PdfColorSpaceInfo {
  final int channels;
  final bool isCmyk;
  final Uint8List? indexedPalette;
  final int indexedBaseChannels;

  const _PdfColorSpaceInfo({
    required this.channels,
    this.isCmyk = false,
    this.indexedPalette,
    this.indexedBaseChannels = 3,
  });
}

/// Indexes PDF indirect objects, `/SMask` / `/Type /Mask` exclusion trees,
/// and indirect `/ColorSpace` (`/Indexed` palettes & `/ICCBased` profiles).
class _PdfObjectResolver {
  final Uint8List pdfBytes;
  final Map<int, _PdfObjEntry> objects;
  final Set<int> excludedMaskIds;
  final List<(int, int)> excludedByteRanges;

  _PdfObjectResolver._({
    required this.pdfBytes,
    required this.objects,
    required this.excludedMaskIds,
    required this.excludedByteRanges,
  });

  static _PdfObjectResolver parse(
    Uint8List pdfBytes, {
    required bool excludeMasks,
  }) {
    final raw = latin1.decode(pdfBytes, allowInvalid: true);
    final matches = RegExp(r'(\d+)\s+\d+\s+obj\b').allMatches(raw).toList();
    final objects = <int, _PdfObjEntry>{};

    for (int i = 0; i < matches.length; i++) {
      final m = matches[i];
      final id = int.tryParse(m.group(1)!);
      if (id == null) continue;
      final start = m.start;
      final end = i + 1 < matches.length ? matches[i + 1].start : pdfBytes.length;
      final sliceEnd = math.min(end, start + 4096);
      final head = raw.substring(start, sliceEnd);
      final streamIdx = head.indexOf('stream');
      int? streamStart;
      int? streamEnd;
      final dict = streamIdx >= 0 ? head.substring(0, streamIdx) : head;
      if (streamIdx >= 0) {
        int ds = start + streamIdx + 6;
        if (ds < end && pdfBytes[ds] == 0x0D) {
          ds++;
          if (ds < end && pdfBytes[ds] == 0x0A) ds++;
        } else if (ds < end && pdfBytes[ds] == 0x0A) {
          ds++;
        }
        final es = raw.indexOf('endstream', ds);
        if (es > ds && es <= end) {
          int de = es;
          if (de > ds && pdfBytes[de - 1] == 0x0A) de--;
          if (de > ds && pdfBytes[de - 1] == 0x0D) de--;
          final lenM =
              RegExp(r'/Length\s+(\d+)(?!\s+\d+\s+R\b)').firstMatch(dict);
          if (lenM != null) {
            final dl = int.tryParse(lenM.group(1)!);
            if (dl != null && dl > 0 && ds + dl <= es) {
              de = ds + dl;
            }
          }
          streamStart = ds;
          streamEnd = de;
        }
      }
      objects[id] = _PdfObjEntry(
        id: id,
        start: start,
        end: end,
        dict: dict,
        streamStart: streamStart,
        streamEnd: streamEnd,
      );
    }

    final excludedIds = <int>{};
    if (excludeMasks) {
      for (final m
          in RegExp(r'/(?:SMask|Mask)\s+(\d+)\s+\d+\s+R').allMatches(raw)) {
        final mid = int.tryParse(m.group(1)!);
        if (mid != null) excludedIds.add(mid);
      }
      final maskForms = <int>{};
      void traceMaskObject(int oid, Set<int> visited) {
        if (!visited.add(oid)) return;
        excludedIds.add(oid);
        final entry = objects[oid];
        if (entry == null) return;
        for (final gm in RegExp(r'/G\s+(\d+)\s+\d+\s+R').allMatches(entry.dict)) {
          final gid = int.tryParse(gm.group(1)!);
          if (gid != null) maskForms.add(gid);
        }
      }

      for (final entry in objects.values) {
        if (RegExp(r'/Type\s*/Mask\b').hasMatch(entry.dict) ||
            RegExp(r'/S\s*/Luminosity\b').hasMatch(entry.dict)) {
          traceMaskObject(entry.id, <int>{});
        }
      }
      for (final id in excludedIds.toList()) {
        traceMaskObject(id, <int>{});
      }

      final visitedForms = <int>{};
      void traceFormXObjects(int formId) {
        if (!visitedForms.add(formId)) return;
        excludedIds.add(formId);
        final entry = objects[formId];
        if (entry == null) return;
        var resText = entry.dict;
        final resRef =
            RegExp(r'/Resources\s+(\d+)\s+\d+\s+R').firstMatch(resText);
        if (resRef != null) {
          final rid = int.tryParse(resRef.group(1)!);
          if (rid != null && objects[rid] != null) {
            resText = '$resText\n${objects[rid]!.dict}';
          }
        }
        final xObjSec =
            RegExp(r'/XObject\s*<<([\s\S]*?)>>').firstMatch(resText)?.group(1) ??
                '';
        for (final xr in RegExp(r'/\S+\s+(\d+)\s+\d+\s+R').allMatches(xObjSec)) {
          final cid = int.tryParse(xr.group(1)!);
          if (cid == null) continue;
          final child = objects[cid];
          if (child != null &&
              RegExp(r'/Subtype\s*/Form\b').hasMatch(child.dict)) {
            traceFormXObjects(cid);
          } else {
            excludedIds.add(cid);
          }
        }
      }

      for (final fid in maskForms) {
        traceFormXObjects(fid);
      }
    }

    final excludedRanges = <(int, int)>[];
    for (final eid in excludedIds) {
      final obj = objects[eid];
      if (obj != null) {
        excludedRanges.add((obj.start, obj.end));
      }
    }

    return _PdfObjectResolver._(
      pdfBytes: pdfBytes,
      objects: objects,
      excludedMaskIds: excludedIds,
      excludedByteRanges: excludedRanges,
    );
  }

  String _resolveDictExpr(String expr, {int depth = 0}) {
    if (depth > 3) return expr;
    final ref = RegExp(r'^(\d+)\s+\d+\s+R$').firstMatch(expr.trim());
    if (ref != null) {
      final target = objects[int.tryParse(ref.group(1)!)];
      if (target != null) {
        return _resolveDictExpr(target.dict, depth: depth + 1);
      }
    }
    return expr;
  }

  _PdfColorSpaceInfo resolveColorSpace(String imgDict) {
    final csDirect = RegExp(
      r'/ColorSpace\s*(\[[\s\S]*?\]|/[A-Za-z0-9]+|\d+\s+\d+\s+R)',
    ).firstMatch(imgDict);
    if (csDirect == null) {
      return const _PdfColorSpaceInfo(channels: 3);
    }
    final resolvedCs = _resolveDictExpr(csDirect.group(1)!);

    // Indexed ColorSpace: [/Indexed/DeviceRGB 201 424 0 R] or [/Indexed /DeviceRGB ...]
    final idxMatch = RegExp(
      r'\[\s*/Indexed\s*(/DeviceRGB|/DeviceGray|/DeviceCMYK|\[\s*/ICCBased\s+\d+\s+\d+\s+R\s*\]|\d+\s+\d+\s+R)\s+(\d+)\s+([^\]]+?)\s*\]',
    ).firstMatch(resolvedCs);
    if (idxMatch != null) {
      final baseInfo = _resolveBaseChannels(idxMatch.group(1)!);
      final palBytes = _decodeLookupTable(idxMatch.group(3)!.trim());
      if (palBytes != null && palBytes.isNotEmpty) {
        return _PdfColorSpaceInfo(
          channels: 1,
          indexedPalette: palBytes,
          indexedBaseChannels: baseInfo.channels,
        );
      }
    }

    return _resolveBaseChannels(resolvedCs);
  }

  _PdfColorSpaceInfo _resolveBaseChannels(String expr) {
    final resolved = _resolveDictExpr(expr);
    if (resolved.contains('/DeviceGray') || resolved.contains('/CalGray')) {
      return const _PdfColorSpaceInfo(channels: 1);
    }
    if (resolved.contains('/DeviceCMYK')) {
      return const _PdfColorSpaceInfo(channels: 4, isCmyk: true);
    }
    final iccMatch = RegExp(r'/ICCBased\s+(\d+)\s+\d+\s+R').firstMatch(resolved);
    if (iccMatch != null) {
      final iccObj = objects[int.tryParse(iccMatch.group(1)!)];
      if (iccObj != null) {
        final nM = RegExp(r'/N\s+(\d+)').firstMatch(iccObj.dict);
        final n = nM != null ? int.tryParse(nM.group(1)!) : null;
        final cmyk = iccObj.dict.contains('/DeviceCMYK');
        if (n == 1) return const _PdfColorSpaceInfo(channels: 1);
        if (n == 4) return _PdfColorSpaceInfo(channels: 4, isCmyk: cmyk);
        if (n == 3) return const _PdfColorSpaceInfo(channels: 3);
      }
    }
    return const _PdfColorSpaceInfo(channels: 3);
  }

  Uint8List? _decodeLookupTable(String lookupToken) {
    final ref = RegExp(r'^(\d+)\s+\d+\s+R$').firstMatch(lookupToken);
    if (ref != null) {
      final entry = objects[int.tryParse(ref.group(1)!)];
      if (entry != null &&
          entry.streamStart != null &&
          entry.streamEnd != null &&
          entry.streamEnd! > entry.streamStart!) {
        final raw = Uint8List.fromList(
          pdfBytes.sublist(entry.streamStart!, entry.streamEnd!),
        );
        if (entry.dict.contains('/FlateDecode')) {
          try {
            return Uint8List.fromList(ZLibDecoder().decodeBytes(raw));
          } catch (_) {
            return null;
          }
        }
        return raw;
      }
    }
    if (lookupToken.startsWith('<') && lookupToken.endsWith('>')) {
      final hex = lookupToken
          .substring(1, lookupToken.length - 1)
          .replaceAll(RegExp(r'\s+'), '');
      final out = <int>[];
      for (int i = 0; i + 1 < hex.length; i += 2) {
        final b = int.tryParse(hex.substring(i, i + 2), radix: 16);
        if (b != null) out.add(b);
      }
      return Uint8List.fromList(out);
    }
    if (lookupToken.startsWith('(') && lookupToken.endsWith(')')) {
      return Uint8List.fromList(
        latin1.encode(lookupToken.substring(1, lookupToken.length - 1)),
      );
    }
    return null;
  }
}
