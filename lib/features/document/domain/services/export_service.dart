import 'dart:io';
import 'package:logger/logger/logger.dart';
import '../entities/document_analysis.dart';

/// Export format options.
enum ExportFormat { pdf, epub, cbz, docx, html, txt }

/// Export mode options.
enum ExportMode { translatedOnly, bilingual, sideBySide }

/// Configuration for document export.
class ExportConfig {
  final ExportFormat format;
  final ExportMode mode;
  final String outputPath;
  final bool preserveImages;
  final bool preserveLayout;

  const ExportConfig({
    required this.format,
    this.mode = ExportMode.translatedOnly,
    required this.outputPath,
    this.preserveImages = true,
    this.preserveLayout = true,
  });
}

/// Export result.
class ExportResult {
  final String filePath;
  final int pageCount;
  final int blockCount;
  final int fileSize;

  const ExportResult({
    required this.filePath,
    required this.pageCount,
    required this.blockCount,
    required this.fileSize,
  });
}

/// Abstract interface for document exporters.
abstract class DocumentExporter {
  ExportFormat get format;
  Future<ExportResult> export(DocumentAnalysis analysis, ExportConfig config);
}

/// HTML exporter implementation.
class HtmlExporter implements DocumentExporter {
  final Logger _logger = Logger(printer: PrettyPrinter(methodCount: 0));

  @override
  ExportFormat get format => ExportFormat.html;

  @override
  Future<ExportResult> export(DocumentAnalysis analysis, ExportConfig config) async {
    _logger.i('Exporting as HTML: ${analysis.documentName}');

    final buffer = StringBuffer();
    buffer.writeln('<!DOCTYPE html>');
    buffer.writeln('<html><head><meta charset="UTF-8">');
    buffer.writeln('<title>${analysis.documentName}</title>');
    buffer.writeln('<style>body{font-family:sans-serif;max-width:800px;margin:auto;padding:20px;}</style>');
    buffer.writeln('</head><body>');

    int blockCount = 0;
    for (final page in analysis.pages) {
      buffer.writeln('<div class="page">');
      for (final block in page.blocks) {
        if (block.text.trim().isEmpty) continue;
        final text = config.mode == ExportMode.bilingual && block.translatedText != null
            ? '${block.translatedText}<br><small>${block.text}</small>'
            : block.translatedText ?? block.text;
        buffer.writeln('<p>$text</p>');
        blockCount++;
      }
      buffer.writeln('</div>');
    }

    buffer.writeln('</body></html>');

    final file = File(config.outputPath);
    await file.parent.create(recursive: true);
    await file.writeAsString(buffer.toString());

    return ExportResult(
      filePath: config.outputPath,
      pageCount: analysis.pages.length,
      blockCount: blockCount,
      fileSize: await file.length(),
    );
  }
}

/// TXT exporter implementation.
class TxtExporter implements DocumentExporter {
  final Logger _logger = Logger(printer: PrettyPrinter(methodCount: 0));

  @override
  ExportFormat get format => ExportFormat.txt;

  @override
  Future<ExportResult> export(DocumentAnalysis analysis, ExportConfig config) async {
    _logger.i('Exporting as TXT: ${analysis.documentName}');

    final buffer = StringBuffer();
    int blockCount = 0;

    for (final page in analysis.pages) {
      for (final block in page.blocks) {
        if (block.text.trim().isEmpty) continue;
        final text = config.mode == ExportMode.bilingual && block.translatedText != null
            ? '${block.translatedText}\n${block.text}'
            : block.translatedText ?? block.text;
        buffer.writeln(text);
        buffer.writeln();
        blockCount++;
      }
    }

    final file = File(config.outputPath);
    await file.parent.create(recursive: true);
    await file.writeAsString(buffer.toString());

    return ExportResult(
      filePath: config.outputPath,
      pageCount: analysis.pages.length,
      blockCount: blockCount,
      fileSize: await file.length(),
    );
  }
}

/// Export service that manages multiple exporters.
class ExportService {
  final Map<ExportFormat, DocumentExporter> _exporters = {};
  final Logger _logger = Logger(printer: PrettyPrinter(methodCount: 0));

  ExportService() {
    _exporters[ExportFormat.html] = HtmlExporter();
    _exporters[ExportFormat.txt] = TxtExporter();
  }

  void registerExporter(DocumentExporter exporter) {
    _exporters[exporter.format] = exporter;
  }

  Future<ExportResult> export(DocumentAnalysis analysis, ExportConfig config) async {
    final exporter = _exporters[config.format];
    if (exporter == null) {
      throw UnsupportedError('No exporter for format: ${config.format}');
    }

    _logger.i('Exporting to ${config.format.name}');
    return exporter.export(analysis, config);
  }

  List<ExportFormat> get supportedFormats => _exporters.keys.toList();
}
