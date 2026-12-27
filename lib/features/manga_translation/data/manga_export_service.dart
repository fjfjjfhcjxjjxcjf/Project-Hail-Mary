import 'dart:io';
import 'dart:ui';

import 'package:archive/archive.dart';
import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../core/services/export_storage_helper.dart';
import '../domain/models/manga_models.dart';

/// Stage 5: Universal Manga & Comic export engine:
/// - Full-Bleed Manga PDF (`.pdf`)
/// - Comic Book Archive (`.cbz`)
/// - Standard ZIP Archive (`.zip`)
/// - PNG / JPG Image Sequences saved into a dedicated subfolder
/// - Single Page Share
class MangaExportService {
  /// Saves all pages as a PNG or JPG image sequence inside a dedicated subfolder
  /// under `/storage/emulated/0/Download/HailMary_Translations/<chapter>_fa/`
  /// (with custom directory override and Android SAF fallback).
  Future<List<ExportSaveResult>> savePagesAsSequence({
    required List<MangaPageItem> pages,
    required String chapterTitle,
    String format = 'png',
    String? customDirectory,
    void Function(int current, int total)? onProgress,
  }) async {
    final cleanFmt = format.toLowerCase() == 'jpg' ? 'jpg' : 'png';
    final results = <ExportSaveResult>[];

    for (int i = 0; i < pages.length; i++) {
      onProgress?.call(i + 1, pages.length);
      if (i > 0) await Future<void>.delayed(Duration.zero);

      final page = pages[i];
      final encodedBytes = await compute(
        _encodeImageForFormatIsolate,
        _EncodeTask(bytes: page.displayBytes, format: cleanFmt),
      );
      final padded = (i + 1).toString().padLeft(3, '0');
      final saved = await ExportStorageHelper.saveExportedBytesInSubfolder(
        bytes: encodedBytes,
        subfolderRawName: chapterTitle,
        fileName: 'page_$padded.$cleanFmt',
        ext: cleanFmt,
        customDirectory: customDirectory,
      );
      results.add(saved);
    }
    return results;
  }

  /// Convenience wrapper for PNG sequence export.
  Future<List<ExportSaveResult>> savePagesAsPng({
    required List<MangaPageItem> pages,
    required String chapterTitle,
    String? customDirectory,
    void Function(int current, int total)? onProgress,
  }) {
    return savePagesAsSequence(
      pages: pages,
      chapterTitle: chapterTitle,
      format: 'png',
      customDirectory: customDirectory,
      onProgress: onProgress,
    );
  }

  /// Generates a full-bleed Manga PDF where each page matches its image aspect ratio
  /// with zero white margins, then saves via [ExportStorageHelper].
  Future<ExportSaveResult> exportFullBleedPdf({
    required List<MangaPageItem> pages,
    required String chapterTitle,
    String? customDirectory,
    void Function(int current, int total)? onProgress,
  }) async {
    final document = PdfDocument();
    document.pageSettings.margins.all = 0;

    for (int i = 0; i < pages.length; i++) {
      onProgress?.call(i + 1, pages.length);
      if (i > 0) await Future<void>.delayed(Duration.zero);

      // Syncfusion PdfBitmap only accepts PNG or JPEG bytes
      final safeBytes = await compute(
        _ensurePdfCompatibleBytesIsolate,
        pages[i].displayBytes,
      );
      final bitmap = PdfBitmap(safeBytes);
      final w = bitmap.width.toDouble();
      final h = bitmap.height.toDouble();

      final section = document.sections!.add();
      section.pageSettings.size = Size(w > 0 ? w : 600, h > 0 ? h : 900);
      section.pageSettings.margins.all = 0;
      final pdfPage = section.pages.add();
      pdfPage.graphics.drawImage(
        bitmap,
        Rect.fromLTWH(
          0,
          0,
          section.pageSettings.size.width,
          section.pageSettings.size.height,
        ),
      );
    }

    final rawBytes = await document.save();
    document.dispose();

    return ExportStorageHelper.saveExportedBytes(
      bytes: Uint8List.fromList(rawBytes),
      rawName: chapterTitle,
      ext: 'pdf',
      customDirectory: customDirectory,
    );
  }

  /// Generates a standard `.cbz` comic archive readable in Mihon, Tachiyomi, and CDisplayEx.
  Future<ExportSaveResult> exportCbz({
    required List<MangaPageItem> pages,
    required String chapterTitle,
    String? customDirectory,
    AppStrings strings = const AppStrings('en'),
    void Function(int current, int total)? onProgress,
  }) {
    return _exportArchive(
      pages: pages,
      chapterTitle: chapterTitle,
      ext: 'cbz',
      customDirectory: customDirectory,
      strings: strings,
      onProgress: onProgress,
    );
  }

  /// Generates a standard `.zip` archive of all high-resolution pages.
  Future<ExportSaveResult> exportZip({
    required List<MangaPageItem> pages,
    required String chapterTitle,
    String? customDirectory,
    AppStrings strings = const AppStrings('en'),
    void Function(int current, int total)? onProgress,
  }) {
    return _exportArchive(
      pages: pages,
      chapterTitle: chapterTitle,
      ext: 'zip',
      customDirectory: customDirectory,
      strings: strings,
      onProgress: onProgress,
    );
  }

  Future<ExportSaveResult> _exportArchive({
    required List<MangaPageItem> pages,
    required String chapterTitle,
    required String ext,
    String? customDirectory,
    AppStrings strings = const AppStrings('en'),
    void Function(int current, int total)? onProgress,
  }) async {
    final archive = Archive();
    for (int i = 0; i < pages.length; i++) {
      onProgress?.call(i + 1, pages.length);
      if (i > 0) await Future<void>.delayed(Duration.zero);

      final bytes = await compute(
        _ensurePdfCompatibleBytesIsolate,
        pages[i].displayBytes,
      );
      final isJpg = _isJpegBytes(bytes);
      final imgExt = isJpg ? 'jpg' : 'png';
      final padded = (i + 1).toString().padLeft(3, '0');
      archive.add(
        ArchiveFile('page_$padded.$imgExt', bytes.length, bytes),
      );
    }

    final encoded = ZipEncoder().encode(archive);
    if (encoded == null) {
      throw Exception(strings.mangaExportArchiveFailed(ext));
    }

    return ExportStorageHelper.saveExportedBytes(
      bytes: Uint8List.fromList(encoded),
      rawName: chapterTitle,
      ext: ext,
      customDirectory: customDirectory,
    );
  }

  /// Shares the currently viewed rendered page as a PNG via the system share sheet.
  Future<void> shareSinglePage(MangaPageItem page, String chapterTitle) async {
    final tempDir = await getTemporaryDirectory();
    final safeName = ExportStorageHelper.sanitizeExportFilename(
      '${chapterTitle}_p${(page.pageIndex + 1).toString().padLeft(3, '0')}',
      'png',
    );
    final pngBytes = await compute(
      _encodeImageForFormatIsolate,
      _EncodeTask(bytes: page.displayBytes, format: 'png'),
    );
    final outFile = File('${tempDir.path}/$safeName');
    await outFile.writeAsBytes(pngBytes, flush: true);
    await Share.shareXFiles([XFile(outFile.path)], subject: safeName);
  }

  static bool _isPngBytes(Uint8List b) =>
      b.length >= 4 &&
      b[0] == 0x89 &&
      b[1] == 0x50 &&
      b[2] == 0x4E &&
      b[3] == 0x47;

  static bool _isJpegBytes(Uint8List b) =>
      b.length >= 3 && b[0] == 0xFF && b[1] == 0xD8 && b[2] == 0xFF;

  static Uint8List _ensurePdfCompatibleBytesIsolate(Uint8List bytes) {
    if (_isPngBytes(bytes) || _isJpegBytes(bytes)) return bytes;
    final decoded = img.decodeImage(bytes);
    if (decoded == null) return bytes;
    return Uint8List.fromList(img.encodePng(decoded));
  }

  static Uint8List _encodeImageForFormatIsolate(_EncodeTask task) {
    if (task.format == 'jpg') {
      if (_isJpegBytes(task.bytes)) return task.bytes;
      final decoded = img.decodeImage(task.bytes);
      if (decoded == null) return task.bytes;
      return Uint8List.fromList(img.encodeJpg(decoded, quality: 92));
    }
    if (_isPngBytes(task.bytes)) return task.bytes;
    final decoded = img.decodeImage(task.bytes);
    if (decoded == null) return task.bytes;
    return Uint8List.fromList(img.encodePng(decoded));
  }
}

class _EncodeTask {
  final Uint8List bytes;
  final String format;

  const _EncodeTask({required this.bytes, required this.format});
}
