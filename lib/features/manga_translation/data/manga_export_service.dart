import 'dart:io';
import 'dart:typed_data';
import 'dart:ui';

import 'package:archive/archive.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart';

import '../../../core/services/export_storage_helper.dart';
import '../domain/models/manga_models.dart';

/// Stage 5: Manga & Comic export engine (PNG images, Full-Bleed Manga PDF, CBZ archive).
class MangaExportService {
  /// Saves all rendered pages as PNG files into the public Downloads directory
  /// (with custom directory override / SAF fallback via [ExportStorageHelper]).
  Future<List<ExportSaveResult>> savePagesAsPng({
    required List<MangaPageItem> pages,
    required String chapterTitle,
    String? customDirectory,
    void Function(int current, int total)? onProgress,
  }) async {
    final results = <ExportSaveResult>[];
    for (int i = 0; i < pages.length; i++) {
      onProgress?.call(i + 1, pages.length);
      final page = pages[i];
      final padded = (i + 1).toString().padLeft(3, '0');
      final saved = await ExportStorageHelper.saveExportedBytes(
        bytes: page.displayBytes,
        rawName: '${chapterTitle}_p$padded',
        ext: 'png',
        customDirectory: customDirectory,
      );
      results.add(saved);
    }
    return results;
  }

  /// Generates a full-bleed Manga PDF where each page exactly matches its image size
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

      final imgBytes = pages[i].displayBytes;
      final bitmap = PdfBitmap(imgBytes);
      final w = bitmap.width.toDouble();
      final h = bitmap.height.toDouble();

      final section = document.sections!.add();
      section.pageSettings.size = Size(w > 0 ? w : 600, h > 0 ? h : 900);
      section.pageSettings.margins.all = 0;
      final pdfPage = section.pages.add();
      pdfPage.graphics.drawImage(
        bitmap,
        Rect.fromLTWH(0, 0, section.pageSettings.size.width, section.pageSettings.size.height),
      );
    }

    final rawBytes = await document.save();
    document.dispose();

    return await ExportStorageHelper.saveExportedBytes(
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
    void Function(int current, int total)? onProgress,
  }) async {
    final archive = Archive();
    for (int i = 0; i < pages.length; i++) {
      onProgress?.call(i + 1, pages.length);
      if (i > 0) await Future<void>.delayed(Duration.zero);

      final bytes = pages[i].displayBytes;
      final padded = (i + 1).toString().padLeft(3, '0');
      archive.add(
        ArchiveFile('page_$padded.png', bytes.length, bytes),
      );
    }

    final encoded = ZipEncoder().encode(archive);
    if (encoded == null) {
      throw Exception('ساخت آرشیو CBZ ناموفق بود.');
    }

    return await ExportStorageHelper.saveExportedBytes(
      bytes: Uint8List.fromList(encoded),
      rawName: chapterTitle,
      ext: 'cbz',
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
    final outFile = File('${tempDir.path}/$safeName');
    await outFile.writeAsBytes(page.displayBytes, flush: true);
    await Share.shareXFiles([XFile(outFile.path)], subject: safeName);
  }
}
