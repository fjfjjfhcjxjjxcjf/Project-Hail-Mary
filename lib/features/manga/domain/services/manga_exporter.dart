import 'dart:io';
import 'dart:typed_data';
import 'package:archive/archive.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/widgets.dart' as pw;

enum MangaExportFormat { cbz, pdf, images }

class MangaExporter {
  /// Exports a list of processed manga pages to the desired format.
  Future<String> exportManga({
    required List<Uint8List> pages,
    required String fileName,
    required MangaExportFormat format,
  }) async {
    final dir = await getApplicationDocumentsDirectory();
    final outputPath = '${dir.path}/$fileName';

    switch (format) {
      case MangaExportFormat.cbz:
        return await _exportToCbz(pages, '$outputPath.cbz');
      case MangaExportFormat.pdf:
        return await _exportToPdf(pages, '$outputPath.pdf');
      case MangaExportFormat.images:
        return await _exportToImageFolder(pages, outputPath);
    }
  }

  Future<String> _exportToCbz(List<Uint8List> pages, String path) async {
    final archive = Archive();
    for (int i = 0; i < pages.length; i++) {
      final pageName = 'page_${(i + 1).toString().padLeft(3, '0')}.png';
      archive.add(ArchiveFile(pageName, pages[i].length, pages[i]));
    }
    final zipBytes = ZipEncoder().encode(archive);
    final file = File(path);
    await file.writeAsBytes(zipBytes!);
    return path;
  }

  Future<String> _exportToPdf(List<Uint8List> pages, String path) async {
    final pdf = pw.Document();
    
    for (final pageBytes in pages) {
      final image = pw.MemoryImage(pageBytes);
      pdf.addPage(
        pw.Page(
          build: (pw.Context context) {
            return pw.Center(
              child: pw.Image(image, fit: pw.BoxFit.contain),
            );
          },
        ),
      );
    }

    final file = File(path);
    await file.writeAsBytes(await pdf.save());
    return path;
  }

  Future<String> _exportToImageFolder(List<Uint8List> pages, String folderPath) async {
    final directory = Directory(folderPath);
    if (!await directory.exists()) {
      await directory.create(recursive: true);
    }

    for (int i = 0; i < pages.length; i++) {
      final pageName = 'page_${(i + 1).toString().padLeft(3, '0')}.png';
      final file = File('${directory.path}/$pageName');
      await file.writeAsBytes(pages[i]);
    }
    return directory.path;
  }
}
