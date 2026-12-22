import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;

import '../domain/models/manga_models.dart';

/// Multi-format comic/manga page loader supporting single/multiple images
/// (.jpg, .jpeg, .png, .webp) and comic archives (.cbz, .zip) with natural numeric sorting.
class MangaLoaderService {
  static const List<String> supportedExtensions = [
    'jpg',
    'jpeg',
    'png',
    'webp',
    'cbz',
    'zip',
  ];

  static const int _maxArchiveImages = 250;
  static const int _maxTotalBytes = 120 * 1024 * 1024; // 120 MB safety guard

  /// Opens the system file picker and loads selected images or CBZ/ZIP chapters.
  Future<({String chapterTitle, List<MangaPageItem> pages})?> pickAndLoad() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: supportedExtensions,
      allowMultiple: true,
    );
    if (result == null || result.files.isEmpty) return null;

    final entries = <({String name, Uint8List bytes})>[];
    String chapterTitle = 'manga_chapter';

    // If a single archive was picked, name the chapter after the archive.
    if (result.files.length == 1) {
      chapterTitle = _stripExtension(result.files.first.name);
    } else {
      chapterTitle = _stripExtension(result.files.first.name);
    }

    int totalBytes = 0;

    for (final pf in result.files) {
      final path = pf.path;
      if (path == null || path.isEmpty) continue;
      final file = File(path);
      if (!await file.exists()) continue;

      final ext = pf.name.toLowerCase().split('.').last;
      if (ext == 'cbz' || ext == 'zip') {
        final rawArchive = await file.readAsBytes();
        final extracted = await compute(_extractArchiveImages, rawArchive);
        for (final item in extracted) {
          totalBytes += item.bytes.length;
          if (totalBytes > _maxTotalBytes || entries.length >= _maxArchiveImages) {
            break;
          }
          entries.add(item);
        }
      } else if (_isImageName(pf.name)) {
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

  /// Extracts valid image entries from a CBZ/ZIP archive in a background isolate.
  static List<({String name, Uint8List bytes})> _extractArchiveImages(
    Uint8List archiveBytes,
  ) {
    final archive = ZipDecoder().decodeBytes(archiveBytes);
    final items = <({String name, Uint8List bytes})>[];
    int total = 0;

    for (final f in archive.files) {
      if (!f.isFile) continue;
      if (!_isImageName(f.name)) continue;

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

  static bool _isImageName(String name) {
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
        lower.endsWith('.webp');
  }

  static String _stripExtension(String name) {
    return name.replaceAll(RegExp(r'\.[^.]+$'), '').trim();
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
