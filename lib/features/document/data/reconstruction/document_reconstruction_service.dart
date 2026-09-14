import 'dart:io';

import 'package:logger/logger.dart';

import '../../domain/entities/document_block.dart';
import '../../domain/entities/document_page.dart';
import '../../domain/entities/document_analysis.dart';

/// Configuration for document reconstruction.
class ReconstructionConfig {
  final bool preserveLayout;
  final bool preserveImages;
  final bool bilingual;
  final bool sideBySide;
  final String? outputPath;

  const ReconstructionConfig({
    this.preserveLayout = true,
    this.preserveImages = true,
    this.bilingual = false,
    this.sideBySide = false,
    this.outputPath,
  });
}

/// Base class for document reconstructors.
/// Each output format implements this interface.
abstract class DocumentReconstructor {
  String get format;

  /// Reconstruct a document from analyzed and translated blocks.
  Future<String> reconstruct({
    required DocumentAnalysis analysis,
    required ReconstructionConfig config,
  });
}

/// Default HTML reconstructor (works for most document types).
class HtmlReconstructor implements DocumentReconstructor {
  final Logger _logger = Logger(printer: PrettyPrinter(methodCount: 0));

  @override
  String get format => 'html';

  @override
  Future<String> reconstruct({
    required DocumentAnalysis analysis,
    required ReconstructionConfig config,
  }) async {
    _logger.i('Reconstructing document as HTML: ${analysis.filePath}');

    final buffer = StringBuffer();
    buffer.writeln('<!DOCTYPE html>');
    buffer.writeln('<html lang="en">');
    buffer.writeln('<head>');
    buffer.writeln('<meta charset="UTF-8">');
    buffer.writeln(
      '<meta name="viewport" content="width=device-width, initial-scale=1.0">',
    );
    buffer.writeln('<title>${analysis.filePath} - Translated</title>');
    buffer.writeln('<style>');
    buffer.writeln(_getDefaultStyles());
    buffer.writeln('</style>');
    buffer.writeln('</head>');
    buffer.writeln('<body>');

    for (final page in analysis.pages) {
      buffer.writeln('<div class="page" data-page="${page.pageNumber}">');

      for (final block in page.blocks) {
        if (block.text.trim().isEmpty) continue;

        final displayText = config.bilingual && block.translatedText != null
            ? '${block.translatedText}<br><small>${block.text}</small>'
            : block.translatedText ?? block.text;

        switch (block.type) {
          case BlockType.title:
            buffer.writeln(
              '<h1 class="block" data-id="${block.id}">$displayText</h1>',
            );
            break;
          case BlockType.subtitle:
            buffer.writeln(
              '<h2 class="block" data-id="${block.id}">$displayText</h2>',
            );
            break;
          case BlockType.caption:
            buffer.writeln(
              '<p class="caption block" data-id="${block.id}"><em>$displayText</em></p>',
            );
            break;
          case BlockType.footer:
            buffer.writeln(
              '<footer class="block" data-id="${block.id}">$displayText</footer>',
            );
            break;
          case BlockType.header:
            buffer.writeln(
              '<header class="block" data-id="${block.id}">$displayText</header>',
            );
            break;
          default:
            buffer.writeln(
              '<p class="block" data-id="${block.id}">$displayText</p>',
            );
            break;
        }
      }

      buffer.writeln('</div>');
    }

    buffer.writeln('</body>');
    buffer.writeln('</html>');

    return buffer.toString();
  }

  String _getDefaultStyles() {
    return '''
      body { font-family: serif; line-height: 1.6; max-width: 800px; margin: 0 auto; padding: 20px; }
      .page { page-break-after: always; margin-bottom: 40px; }
      .block { margin: 12px 0; }
      h1 { font-size: 1.8em; margin-top: 24px; }
      h2 { font-size: 1.4em; margin-top: 20px; }
      .caption { font-size: 0.9em; color: #555; text-align: center; }
      footer, header { font-size: 0.8em; color: #777; }
    ''';
  }
}

/// TXT reconstructor.
class TxtReconstructor implements DocumentReconstructor {
  @override
  String get format => 'txt';

  @override
  Future<String> reconstruct({
    required DocumentAnalysis analysis,
    required ReconstructionConfig config,
  }) async {
    final buffer = StringBuffer();

    for (final page in analysis.pages) {
      for (final block in page.blocks) {
        if (block.text.trim().isEmpty) continue;

        final text = block.translatedText ?? block.text;
        buffer.writeln(text);
        buffer.writeln();
      }
    }

    return buffer.toString();
  }
}

/// Reconstruction service that selects the right reconstructor.
class DocumentReconstructionService {
  final Map<String, DocumentReconstructor> _reconstructors = {};
  final Logger _logger = Logger(printer: PrettyPrinter(methodCount: 0));

  DocumentReconstructionService() {
    // Register built-in reconstructors
    registerReconstructor(HtmlReconstructor());
    registerReconstructor(TxtReconstructor());
  }

  void registerReconstructor(DocumentReconstructor reconstructor) {
    _reconstructors[reconstructor.format] = reconstructor;
  }

  /// Reconstruct document to specified format.
  Future<String> reconstruct({
    required DocumentAnalysis analysis,
    required String outputFormat,
    ReconstructionConfig config = const ReconstructionConfig(),
  }) async {
    final reconstructor = _reconstructors[outputFormat];
    if (reconstructor == null) {
      throw UnsupportedError('No reconstructor for format: $outputFormat');
    }

    _logger.i('Reconstructing as $outputFormat');
    return reconstructor.reconstruct(analysis: analysis, config: config);
  }

  /// Save reconstructed document to file.
  Future<String> saveToFile({
    required DocumentAnalysis analysis,
    required String outputFormat,
    required String outputPath,
    ReconstructionConfig config = const ReconstructionConfig(),
  }) async {
    final content = await reconstruct(
      analysis: analysis,
      outputFormat: outputFormat,
      config: config,
    );

    final file = File(outputPath);
    await file.parent.create(recursive: true);
    await file.writeAsString(content);

    _logger.i('Saved reconstructed document to: $outputPath');
    return outputPath;
  }

  List<String> get supportedFormats => _reconstructors.keys.toList();
}
