import 'document_parser.dart';
import '../../domain/entities/document_analysis.dart';

/// Registry that manages all available document parsers.
class ParserRegistry {
  final List<DocumentParser> _parsers = [];

  ParserRegistry();

  void register(DocumentParser parser) => _parsers.add(parser);

  /// Get parser for a specific format
  DocumentParser? getParser(SupportedFormat format) {
    return _parsers.where((p) => p.format == format).firstOrNull;
  }

  /// Get parser for a file by extension
  DocumentParser? getParserForFile(String filePath) {
    final ext = _getExtension(filePath);
    return _parsers
        .where((p) => p.supportedExtensions.contains(ext))
        .firstOrNull;
  }

  /// Get all available parsers
  List<DocumentParser> get availableParsers =>
      _parsers.where((p) => p.isAvailable).toList();

  /// Get all parsers (including unavailable)
  List<DocumentParser> get allParsers => List.unmodifiable(_parsers);

  String _getExtension(String path) {
    final lastDot = path.lastIndexOf('.');
    if (lastDot == -1) return '';
    return path.substring(lastDot).toLowerCase();
  }

  /// Create a default registry with all built-in parsers
  static ParserRegistry createDefault() {
    final registry = ParserRegistry();
    // Parsers will be registered here as they are implemented
    return registry;
  }
}
