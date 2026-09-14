import 'package:logger/logger.dart';
import 'package:holkimanyus/features/document/domain/entities/document_analysis.dart';

/// Export format options.
enum ExportFormatType { pdf, epub, docx, txt, html, markdown, cbz, zip }

/// Export improvements service.
class ExportImprovementsService {
  final Logger _logger = Logger(printer: PrettyPrinter(methodCount: 0));

  /// Get supported export formats for a document.
  List<ExportFormatType> getSupportedFormats(DocumentAnalysis analysis) {
    final formats = <ExportFormatType>[
      ExportFormatType.txt,
      ExportFormatType.html,
      ExportFormatType.markdown,
    ];

    // Add format-specific options based on content
    final hasImages = analysis.pages.any((p) => p.images.isNotEmpty);
    if (hasImages) {
      formats.add(ExportFormatType.pdf);
      formats.add(ExportFormatType.epub);
      formats.add(ExportFormatType.cbz);
    }

    return formats;
  }

  /// Export to TXT.
  Future<String> exportToTxt(
    DocumentAnalysis analysis,
    String outputPath,
  ) async {
    final buffer = StringBuffer();

    for (final page in analysis.pages) {
      for (final block in page.blocks) {
        final text = block.translatedText ?? block.text;
        if (text.isNotEmpty) {
          buffer.writeln(text);
          buffer.writeln();
        }
      }
    }

    _logger.i('Exported to TXT: $outputPath');
    return buffer.toString();
  }

  /// Export to HTML.
  Future<String> exportToHtml(
    DocumentAnalysis analysis,
    String outputPath,
  ) async {
    final buffer = StringBuffer();
    buffer.writeln('<!DOCTYPE html>');
    buffer.writeln(
      '<html><head><meta charset="UTF-8"><title>Translation</title>',
    );
    buffer.writeln(
      '<style>body{font-family:sans-serif;max-width:800px;margin:0 auto;padding:20px;}</style>',
    );
    buffer.writeln('</head><body>');

    for (final page in analysis.pages) {
      buffer.writeln('<div class="page">');
      for (final block in page.blocks) {
        final text = block.translatedText ?? block.text;
        if (text.isNotEmpty) {
          buffer.writeln('<p>${_escapeHtml(text)}</p>');
        }
      }
      buffer.writeln('</div><hr>');
    }

    buffer.writeln('</body></html>');
    _logger.i('Exported to HTML: $outputPath');
    return buffer.toString();
  }

  /// Export to Markdown.
  Future<String> exportToMarkdown(
    DocumentAnalysis analysis,
    String outputPath,
  ) async {
    final buffer = StringBuffer();
    buffer.writeln('# Translation');
    buffer.writeln();

    for (final page in analysis.pages) {
      for (final block in page.blocks) {
        final text = block.translatedText ?? block.text;
        if (text.isNotEmpty) {
          buffer.writeln(text);
          buffer.writeln();
        }
      }
    }

    _logger.i('Exported to Markdown: $outputPath');
    return buffer.toString();
  }

  String _escapeHtml(String text) {
    return text
        .replaceAll('&', '&amp;')
        .replaceAll('<', '&lt;')
        .replaceAll('>', '&gt;');
  }
}
