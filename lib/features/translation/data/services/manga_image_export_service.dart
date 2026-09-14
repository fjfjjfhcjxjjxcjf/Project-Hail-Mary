import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' show Rect, Offset;

import 'package:archive/archive.dart';
import 'package:path_provider/path_provider.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart';

/// Image-based manga export (production pipeline).
///
/// Exports the TRANSLATED PAGE IMAGES — never text.
/// - CBZ: bundle translated page images into a comic ZIP.
/// - PDF: place the translated page images onto PDF pages (identical to the
///   original manga except for the replaced translated text).
/// This is a real rendering output, not a text exporter.
class MangaImageExportService {
  MangaImageExportService._();

  /// Export translated page images as a CBZ (comic book zip).
  static Future<String> exportAsCbz({
    required String name,
    required List<String> translatedPagePaths,
  }) async {
    if (translatedPagePaths.isEmpty) {
      throw Exception('No translated pages to export.');
    }

    final dir = await getApplicationDocumentsDirectory();
    final path = '${dir.path}/${name}_translated.cbz';

    final archive = Archive();
    for (int i = 0; i < translatedPagePaths.length; i++) {
      final bytes = await File(translatedPagePaths[i]).readAsBytes();
      final ext = _extOf(translatedPagePaths[i]);
      archive.addFile(
        ArchiveFile(
          'page_${(i + 1).toString().padLeft(3, '0')}.$ext',
          bytes.length,
          bytes,
        ),
      );
    }

    final encoded = ZipEncoder().encode(archive);
    await File(path).writeAsBytes(Uint8List.fromList(encoded));
    return path;
  }

  /// Export translated page images as a PDF where EVERY page is a page image —
  /// never text generated from OCR.
  static Future<String> exportAsPdfImage({
    required String name,
    required List<String> translatedPagePaths,
  }) async {
    if (translatedPagePaths.isEmpty) {
      throw Exception('No translated pages to export.');
    }

    final dir = await getApplicationDocumentsDirectory();
    final path = '${dir.path}/${name}_translated.pdf';

    final doc = PdfDocument();
    for (final pagePath in translatedPagePaths) {
      final imgBytes = await File(pagePath).readAsBytes();
      final image = PdfBitmap(imgBytes);

      // Page size matches the image aspect ratio.
      final ratio = image.height / image.width;
      final page = doc.pages.add();
      final pageW = page.getClientSize().width;
      final pageH = page.getClientSize().height;

      // Keep aspect: draw the image to fit the printable area.
      var drawW = pageW;
      var drawH = pageW * ratio;
      if (drawH > pageH) {
        drawH = pageH;
        drawW = pageH / ratio;
      }
      final x = (pageW - drawW) / 2;
      final y = (pageH - drawH) / 2;

      page.graphics.drawImage(image, Rect.fromLTWH(x, y, drawW, drawH));
    }

    final bytes = doc.saveSync();
    doc.dispose();
    await File(path).writeAsBytes(bytes);
    return path;
  }

  static String _extOf(String path) {
    final ext = path.split('.').last.toLowerCase();
    return (ext == 'jpg' || ext == 'jpeg')
        ? 'jpg'
        : (ext == 'webp' ? 'png' : ext);
  }
}
