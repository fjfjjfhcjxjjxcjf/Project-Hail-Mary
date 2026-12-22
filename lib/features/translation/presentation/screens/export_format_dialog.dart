import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart';
import 'dart:io';
import 'dart:convert';
import 'dart:typed_data';
import 'package:archive/archive.dart';
import '../../../../core/services/export_storage_helper.dart';

/// Format options for document export
enum ExportFormat { pdf, epub, txt }

/// Format metadata for UI display
class ExportFormatOption {
  final ExportFormat format;
  final String label;
  final String description;
  final IconData icon;
  final String extension;

  const ExportFormatOption({
    required this.format,
    required this.label,
    required this.description,
    required this.icon,
    required this.extension,
  });
}

/// All available export formats
const List<ExportFormatOption> kExportFormats = [
  ExportFormatOption(
    format: ExportFormat.pdf,
    label: 'PDF Document',
    description: 'Portable Document Format with preserved layout',
    icon: Icons.picture_as_pdf,
    extension: 'pdf',
  ),
  ExportFormatOption(
    format: ExportFormat.epub,
    label: 'EPUB Book',
    description: 'E-reader compatible eBook format',
    icon: Icons.menu_book,
    extension: 'epub',
  ),
  ExportFormatOption(
    format: ExportFormat.txt,
    label: 'Plain Text',
    description: 'Simple text file without formatting',
    icon: Icons.text_fields,
    extension: 'txt',
  ),
];

/// Shows a format selection bottom sheet and exports the translated document
Future<String?> showExportFormatDialog({
  required BuildContext context,
  required String documentName,
  required String sourceLanguage,
  required String targetLanguage,
  required Map<String, String> chunks,
  required VoidCallback onClose,
}) async {
  if (!context.mounted) return null;

  final selected = await showModalBottomSheet<ExportFormat>(
    context: context,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (sheetCtx) {
      return SafeArea(
        child: Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.of(sheetCtx).viewInsets.bottom),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Handle bar
                Container(
                  margin: const EdgeInsets.symmetric(vertical: 12),
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Theme.of(sheetCtx).colorScheme.onSurfaceVariant,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const Padding(
                  padding: EdgeInsets.all(16),
                  child: Text(
                    'Choose Export Format',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                ),
                ...kExportFormats.map((format) => _FormatTile(format: format)),
                const SizedBox(height: 16),
              ],
            ),
          ),
        ),
      );
    },
  );

  if (selected == null || !context.mounted) {
    onClose();
    return null;
  }

  // Perform the export
  try {
    final format = selected;
    final ext = kExportFormats.firstWhere((f) => f.format == format).extension;
    final direction = _getDirection(targetLanguage);

    // Build the chunks into a single text string
    final text = chunks.entries
        .map((e) => e.value)
        .join('\n\n');

    if (text.isEmpty) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No translated content to export')),
        );
      }
      onClose();
      return null;
    }

    // Show loading state
    if (context.mounted) {
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => const Center(child: CircularProgressIndicator()),
      );
    }

    // Export the file bytes / temp file, then save via 3-step public storage helper
    final tempFilePath = await _exportDocument(
      documentName: documentName,
      format: format,
      text: text,
      direction: direction,
    );
    final exportBytes = await File(tempFilePath).readAsBytes();
    final saveRes = await ExportStorageHelper.saveExportedBytes(
      bytes: exportBytes,
      rawName: documentName,
      ext: ext,
    );

    // Dismiss loading
    if (context.mounted && Navigator.canPop(context)) {
      Navigator.pop(context);
    }

    // Show success with Open / Share action buttons
    if (context.mounted) {
      await _showExportSuccess(
        context,
        saveRes.fileName,
        saveRes.savedPath,
        saveRes.displayPath,
        ext,
        saveRes.sizeBytes,
        exportBytes,
      );
    }

    onClose();
    return saveRes.savedPath;
  } on ExportCancelledException catch (e) {
    if (context.mounted && Navigator.canPop(context)) {
      Navigator.pop(context);
    }
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.message)),
      );
    }
    onClose();
    return null;
  } catch (e) {
    // Dismiss loading on error
    if (context.mounted && Navigator.canPop(context)) {
      Navigator.pop(context);
    }

    // Propagate error visibly
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Export error: $e'), backgroundColor: Colors.red),
      );
    }
    onClose();
    rethrow;
  }
}

/// Shows success dialog after export
Future<void> _showExportSuccess(
  BuildContext context,
  String fileName,
  String filePath,
  String displayPath,
  String ext,
  int sizeBytes,
  Uint8List bytes,
) async {
  await showDialog(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('فایل با موفقیت ذخیره شد ✅'),
      content: Text(
        'مسیر: $displayPath\nحجم: ${ExportStorageHelper.formatFileSize(sizeBytes)}',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('بستن'),
        ),
        FilledButton.icon(
          icon: const Icon(Icons.folder_open),
          label: const Text('📂 باز کردن فایل (Open)'),
          onPressed: () async {
            Navigator.pop(ctx);
            await _openFile(context, filePath, ext);
          },
        ),
        OutlinedButton.icon(
          icon: const Icon(Icons.share),
          label: const Text('📤 اشتراک‌گذاری (Share)'),
          onPressed: () async {
            Navigator.pop(ctx);
            await _shareFile(filePath, fileName, ext, bytes);
          },
        ),
      ],
    ),
  );
}

/// Exports document to the specified format
Future<String> _exportDocument({
  required String documentName,
  required ExportFormat format,
  required String text,
  required String direction,
}) async {
  final dir = await getApplicationDocumentsDirectory();
  final baseName = documentName.replaceAll(RegExp(r'\.[^.]+$'), '');

  switch (format) {
    case ExportFormat.pdf:
      return _exportToPdf(dir, baseName, text, direction);
    case ExportFormat.epub:
      return _exportToEpub(dir, baseName, text, direction);
    case ExportFormat.txt:
      return _exportToTxt(dir, baseName, text, direction);
  }
}

/// Export as PDF using syncfusion_flutter_pdf with proper RTL shaping support.
/// Uses PdfTextElement with automatic pagination for continuous text flow.
/// ZWNJ (\u200c) is replaced with space — never empty string — to preserve
/// Persian compound words (نیمفاصله).
Future<String> _exportToPdf(
  Directory dir,
  String baseName,
  String text,
  String direction,
) async {
  final filePath = '${dir.path}/${baseName}_translated.pdf';

  // Load fonts for syncfusion with proper RTL shaping support
  final arabicFontData = (await rootBundle.load('assets/fonts/NotoSansArabic-Regular.ttf')).buffer.asUint8List();
  final notoSansData = (await rootBundle.load('assets/fonts/NotoSans.ttf')).buffer.asUint8List();

  final arabicBodyFont = PdfTrueTypeFont(arabicFontData, 12);
  final arabicTitleFont = PdfTrueTypeFont(arabicFontData, 18, style: PdfFontStyle.bold);
  final latinBodyFont = PdfTrueTypeFont(notoSansData, 12);
  final latinTitleFont = PdfTrueTypeFont(notoSansData, 18, style: PdfFontStyle.bold);
  final headerFooterFont = PdfTrueTypeFont(arabicFontData, 9);

  final document = PdfDocument();
  final isRtl = direction == 'rtl' || _containsRtl(text);

  // Book layout constants
  const double leftMargin = 58.0;
  const double rightMargin = 58.0;
  const double topMargin = 68.0;
  const double bottomMargin = 88.0;
  const double headerFooterY = 32.0;
  const double footerRuleY = 742.0;
  const double footerNumY = 754.0;

  const double pageWidth = 612.0;
  const double pageHeight = 792.0;
  const double contentWidth = pageWidth - leftMargin - rightMargin;

  // Clean book title for header
  String bookTitle = baseName.replaceAll(RegExp(r'\.(pdf|epub|docx?|txt|cbz|cbr)$', caseSensitive: false), '');
  bookTitle = bookTitle.replaceAll(RegExp(r'\s*\(.*\)\s*'), ' ').trim();
  if (bookTitle.length > 40) bookTitle = bookTitle.substring(0, 40) + '...';

  // Start on first page
  var currentPage = document.pages.add();
  var graphics = currentPage.graphics;
  double yOffset = topMargin;

  // Draw title
  final titleFont = isRtl ? arabicTitleFont : latinTitleFont;
  graphics.drawString(
    _applyDirection(baseName, direction, isPdf: true),
    titleFont,
    brush: PdfBrushes.black,
    bounds: Rect.fromLTWH(leftMargin, yOffset, contentWidth, 40),
    format: PdfStringFormat(
      textDirection: isRtl ? PdfTextDirection.rightToLeft : PdfTextDirection.leftToRight,
      alignment: PdfTextAlignment.center,
    ),
  );
  yOffset += 40;

  // Draw separator line under title
  graphics.drawLine(
    PdfPen(PdfColor(100, 100, 100), width: 0.5),
    Offset(leftMargin, yOffset),
    Offset(pageWidth - rightMargin, yOffset),
  );
  yOffset += 20;

  // Split text into paragraphs and draw with continuous pagination
  final paragraphs = text.split('\n');
  final bodyFont = isRtl ? arabicBodyFont : latinBodyFont;

  for (final paragraph in paragraphs) {
    final trimmed = paragraph.trim();
    if (trimmed.isEmpty) {
      yOffset += 8;
      continue;
    }

    final element = PdfTextElement(
      text: _applyDirection(trimmed, direction, isPdf: true),
      font: bodyFont,
      brush: PdfBrushes.black,
      format: PdfStringFormat(
        textDirection: isRtl ? PdfTextDirection.rightToLeft : PdfTextDirection.leftToRight,
        alignment: isRtl ? PdfTextAlignment.right : PdfTextAlignment.left,
        lineSpacing: 6.5,
        paragraphIndent: 0.0,
        wordWrap: PdfWordWrapType.word,
      ),
    );

    final Rect pageContentBounds = Rect.fromLTWH(
      leftMargin,
      topMargin,
      contentWidth,
      pageHeight - topMargin - bottomMargin,
    );

    final layoutResult = element.draw(
      page: currentPage,
      bounds: Rect.fromLTWH(leftMargin, yOffset, contentWidth, pageHeight - bottomMargin - yOffset),
      format: PdfLayoutFormat(
        layoutType: PdfLayoutType.paginate,
        breakType: PdfLayoutBreakType.fitPage,
        paginateBounds: pageContentBounds,
      ),
    );

    if (layoutResult != null) {
      currentPage = layoutResult.page;
      graphics = currentPage.graphics;
      yOffset = layoutResult.bounds.bottom + 8;
    } else {
      yOffset += 15;
    }
  }

  // Post-processing: add running header + page numbers to all pages
  final totalPages = document.pages.count;
  for (int i = 0; i < totalPages; i++) {
    final page = document.pages[i];
    final pg = page.graphics;

    // Skip header on page 0 (title page)
    if (i >= 1) {
      pg.drawString(
        bookTitle,
        headerFooterFont,
        brush: PdfSolidBrush(PdfColor(140, 140, 140)),
        bounds: Rect.fromLTWH(leftMargin, 32.0, contentWidth, 20),
        format: PdfStringFormat(
          alignment: isRtl ? PdfTextAlignment.right : PdfTextAlignment.left,
          textDirection: isRtl ? PdfTextDirection.rightToLeft : PdfTextDirection.leftToRight,
        ),
      );

      // No line under the running header
    }

    // Bottom rule: thin light-gray line across content width
    pg.drawLine(
      PdfPen(PdfColor(200, 200, 200), width: 0.5),
      Offset(leftMargin, footerRuleY),
      Offset(pageWidth - rightMargin, footerRuleY),
    );

    // Page number: Persian digits for RTL, plain for LTR — centered below rule
    final int pageNumber = i + 1;
    String pageNumText;
    if (isRtl) {
      final persianDigits = '۰۱۲۳۴۵۶۷۸۹';
      var numStr = pageNumber.toString();
      String result = '';
      for (int j = 0; j < numStr.length; j++) {
        result += persianDigits[int.parse(numStr[j])];
      }
      pageNumText = result;
    } else {
      pageNumText = '$pageNumber';
    }
    pg.drawString(
      pageNumText,
      headerFooterFont,
      brush: PdfSolidBrush(PdfColor(100, 100, 100)),
      bounds: Rect.fromLTWH(leftMargin, footerNumY, contentWidth, 18),
      format: PdfStringFormat(
        alignment: PdfTextAlignment.center,
      ),
    );
  }

  final bytes = await document.save();
  document.dispose();
  final file = File(filePath);
  await file.writeAsBytes(bytes);
  return filePath;
}

/// Export as EPUB
Future<String> _exportToEpub(
  Directory dir,
  String baseName,
  String text,
  String direction,
) async {
  final filePath = '${dir.path}/${baseName}_translated.epub';
  final file = File(filePath);

  final bytes = _createEpubZip(text, baseName, direction);
  await file.writeAsBytes(bytes);
  return filePath;
}

/// Export as plain text
Future<String> _exportToTxt(
  Directory dir,
  String baseName,
  String text,
  String direction,
) async {
  final filePath = '${dir.path}/${baseName}_translated.txt';
  final file = File(filePath);
  final finalText = _applyDirection(text, direction);
  await file.writeAsString(finalText, encoding: utf8);
  return filePath;
}

/// Applies RTL/LTR directional marks (preserves Persian ZWNJ in TXT/EPUB).
String _applyDirection(String text, String direction, {bool isPdf = false}) {
  if (isPdf) {
    // Syncfusion's Arabic shaper may split or drop ZWNJ glyphs in some fonts; space prevents glued words.
    text = text.replaceAll('\u200c', ' ');
  }
  if (direction == 'rtl') return '\u200F$text';
  if (direction == 'ltr') return '\u200E$text';
  return text;
}

/// Checks if text contains RTL characters (Arabic, Persian, Hebrew, etc.)
bool _containsRtl(String text) {
  return RegExp(
    r'[\u0600-\u06FF\u0750-\u077F\u08A0-\u08FF\uFB50-\uFDFF\uFE70-\uFEFF]',
  ).hasMatch(text);
}

/// Creates EPUB ZIP archive
Uint8List _createEpubZip(String text, String title, String direction) {
  final archive = Archive();

  // mimetype (must be first, uncompressed)
  archive.add(ArchiveFile.noCompress('mimetype', 20, 'application/epub+zip'.codeUnits));

  // META-INF/container.xml
  final containerBytes = utf8.encode('''<?xml version="1.0" encoding="UTF-8"?>
<container version="1.0" xmlns="urn:oasis:names:tc:opendocument:xmlns:container">
  <rootfiles>
    <rootfile full-path="OEBPS/content.opf" media-type="application/oebps-package+xml"/>
  </rootfiles>
</container>''');
  archive.add(ArchiveFile('META-INF/container.xml', containerBytes.length, containerBytes));

  final isRtl = direction == 'rtl' || _containsRtl(text);
  // content.opf
  final opfBytes = utf8.encode('''<?xml version="1.0" encoding="UTF-8"?>
<package xmlns="http://www.idpf.org/2007/opf" unique-identifier="id" version="2.0">
  <metadata xmlns:dc="http://purl.org/dc/elements/1.1/">
    <dc:title>${_xmlEscape(title)} - Translation</dc:title>
    <dc:language>${isRtl ? 'fa' : 'en'}</dc:language>
    <dc:identifier id="id">holkimanyus-${DateTime.now().millisecondsSinceEpoch}</dc:identifier>
  </metadata>
  <manifest>
    <item id="content" href="content.xhtml" media-type="application/xhtml+xml"/>
    <item id="ncx" href="toc.ncx" media-type="application/x-dtbncx+xml"/>
  </manifest>
  <spine toc="ncx"${isRtl ? ' page-progression-direction="rtl"' : ''}>
    <itemref idref="content"/>
  </spine>
</package>''');
  archive.add(ArchiveFile('OEBPS/content.opf', opfBytes.length, opfBytes));

  // toc.ncx
  final ncxBytes = utf8.encode('''<?xml version="1.0" encoding="UTF-8"?>
<ncx xmlns="http://www.daisy.org/z3986/2005/ncx/" version="2005-1">
  <head><meta name="dtb:uid" content="holkimanyus"/></head>
  <docTitle><text>${_xmlEscape(title)}</text></docTitle>
  <navMap>
    <navPoint id="ch1" playOrder="1">
      <navLabel><text>Translation</text></navLabel>
      <content src="content.xhtml"/>
    </navPoint>
  </navMap>
</ncx>''');
  archive.add(ArchiveFile('OEBPS/toc.ncx', ncxBytes.length, ncxBytes));

  // content.xhtml
  final paragraphs = text.split('\n').map((line) {
    if (line.trim().isEmpty) return '<p>&#160;</p>';
    return '<p>${_xmlEscape(line)}</p>';
  }).join('\n      ');

  final dir = isRtl ? 'dir="rtl" lang="fa"' : 'dir="ltr" lang="en"';
  final contentXhtmlBytes = utf8.encode('''<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE html>
<html xmlns="http://www.w3.org/1999/xhtml" $dir>
<head>
  <title>${_xmlEscape(title)}</title>
  <style>
    body { font-family: "Vazirmatn", "Noto Sans Arabic", Tahoma, serif; margin: 1.5em; line-height: 1.85; ${isRtl ? 'text-align: right;' : ''} }
    h1 { text-align: center; margin-bottom: 1.5em; }
  </style>
</head>
<body>
  <h1>${_xmlEscape(title)} - Translation</h1>
  $paragraphs
</body>
</html>''');
  archive.add(ArchiveFile('OEBPS/content.xhtml', contentXhtmlBytes.length, contentXhtmlBytes));

  return Uint8List.fromList(ZipEncoder().encode(archive));
}

/// XML escape helper
String _xmlEscape(String text) {
  return text
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAll('"', '&quot;')
      .replaceAll("'", '&apos;');
}

/// Opens a file using system default app via Android FileProvider
Future<void> _openFile(BuildContext context, String filePath, String ext) async {
  try {
    final opened = await ExportStorageHelper.openFileWithSystem(filePath, ext);
    if (!opened && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('برنامه‌ای برای باز کردن فایل $ext یافت نشد. مسیر: $filePath')),
      );
    }
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('خطا در باز کردن فایل: $e'), backgroundColor: Colors.red),
      );
    }
  }
}

/// Shares a file
Future<void> _shareFile(String filePath, String documentName, String ext, Uint8List bytes) async {
  if (!filePath.startsWith('content://') && await File(filePath).exists()) {
    await Share.shareXFiles([XFile(filePath)], text: 'Translated: $documentName');
  } else {
    await Share.shareXFiles(
      [
        XFile.fromData(
          bytes,
          name: documentName,
          mimeType: ExportStorageHelper.mimeTypeForExtension(ext),
        ),
      ],
      text: 'Translated: $documentName',
    );
  }
}

/// Determines text direction based on language code
String _getDirection(String languageCode) {
  final rtlLanguages = {'ar', 'fa', 'he', 'ur'};
  return rtlLanguages.contains(languageCode) ? 'rtl' : 'ltr';
}

/// Widget for format selection tile
class _FormatTile extends StatelessWidget {
  final ExportFormatOption format;

  const _FormatTile({required this.format});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () => Navigator.pop(context, format.format),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Row(
          children: [
            Icon(format.icon, size: 32, color: Theme.of(context).colorScheme.primary),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    format.label,
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                  ),
                  Text(
                    format.description,
                    style: TextStyle(
                      fontSize: 12,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right),
          ],
        ),
      ),
    );
  }
}