import 'dart:io';
import 'dart:math' as math;

import 'package:archive/archive.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:image/image.dart' as img;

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
      final path = pf.path;
      if (path == null || path.isEmpty) continue;
      final file = File(path);
      if (!await file.exists()) continue;

      final ext = pf.name.toLowerCase().split('.').last;

      if (ext == 'cbz' || ext == 'zip' || ext == 'cbr' || ext == 'rar') {
        final rawArchive = await file.readAsBytes();
        if (isZipArchiveBytes(rawArchive)) {
          final extracted = await compute(_extractArchiveImages, rawArchive);
          for (final item in extracted) {
            totalBytes += item.bytes.length;
            if (totalBytes > _maxTotalBytes || entries.length >= _maxArchiveImages) {
              break;
            }
            entries.add(item);
          }
        } else if (ext == 'cbr' || ext == 'rar' || isRarArchiveBytes(rawArchive)) {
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
        final pdfPages = await _loadPdfAsImages(path, pf.name);
        for (final item in pdfPages) {
          totalBytes += item.bytes.length;
          if (totalBytes > _maxTotalBytes || entries.length >= _maxArchiveImages) {
            break;
          }
          entries.add(item);
        }
      } else if (isSupportedImageName(pf.name)) {
        final imgBytes = await file.readAsBytes();
        if (imgBytes.isNotEmpty) {
          totalBytes += imgBytes.length;
          if (totalBytes > _maxTotalBytes || entries.length >= _maxArchiveImages) {
            break;
          }
          entries.add((name: pf.name, bytes: imgBytes));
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

  Future<List<({String name, Uint8List bytes})>> _loadPdfAsImages(
    String path,
    String fileName,
  ) async {
    final stem = _stripExtension(fileName);
    if (Platform.isAndroid) {
      Directory? tempDir;
      try {
        final renderedPaths = await _pdfRendererChannel.invokeListMethod<String>(
          'renderPdfToImages',
          <String, dynamic>{
            'path': path,
            'maxPages': _maxArchiveImages,
            'maxEdgePx': 1800,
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
          if (out.isNotEmpty) return out;
        }
      } catch (e) {
        debugPrint('[MangaLoader] Android PdfRenderer fallback to Dart extractor: $e');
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

    final rawBytes = await File(path).readAsBytes();
    final extracted = await compute(extractEmbeddedImagesFromPdfBytes, rawBytes);
    if (extracted.isEmpty) {
      throw Exception(
        'امکان استخراج صفحه از PDF «$fileName» وجود نداشت. لطفاً از فایل CBZ/ZIP یا تصاویر استفاده کنید.',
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

  /// Pure-Dart fallback that extracts embedded JPEG streams (`FF D8 FF ... FF D9`)
  /// from image-based PDF files when platform PdfRenderer is unavailable.
  static List<Uint8List> extractEmbeddedImagesFromPdfBytes(Uint8List pdfBytes) {
    final images = <Uint8List>[];
    int i = 0;
    final len = pdfBytes.length;

    while (i + 3 < len && images.length < _maxArchiveImages) {
      // JPEG SOI marker: FF D8 FF
      if (pdfBytes[i] == 0xFF &&
          pdfBytes[i + 1] == 0xD8 &&
          pdfBytes[i + 2] == 0xFF) {
        int j = i + 3;
        int? matchedEnd;
        final maxEnd = math.min(len, i + 25 * 1024 * 1024);
        while (j + 1 < maxEnd) {
          if (pdfBytes[j] == 0xFF && pdfBytes[j + 1] == 0xD9) {
            final candidateEnd = j + 2;
            if (candidateEnd - i >= 512) {
              final slice =
                  Uint8List.fromList(pdfBytes.sublist(i, candidateEnd));
              final decoded = img.decodeJpg(slice);
              if (decoded != null &&
                  decoded.width >= 64 &&
                  decoded.height >= 64) {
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
