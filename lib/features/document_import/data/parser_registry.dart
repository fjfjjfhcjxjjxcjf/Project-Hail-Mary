import '../domain/entities/document_parser.dart';
import 'file_type_detector.dart';
import 'parsers/cbz_importer.dart';

/// Central registry for document parsers.
/// Parsers register themselves here. Adding a new format = register a parser.
class ParserRegistry {
  final List<DocumentParser> _parsers = [];
  final FileTypeDetector _detector = FileTypeDetector();

  /// Register a parser for one or more file formats.
  void register(DocumentParser parser) {
    // Avoid duplicate registrations
    final existing = _parsers.where(
      (p) => p.supportedExtensions.any(
        (e) => parser.supportedExtensions.contains(e),
      ),
    );
    if (existing.isEmpty) {
      _parsers.add(parser);
    }
  }

  /// Unregister all parsers (useful for testing).
  void clear() => _parsers.clear();

  /// All registered parsers.
  List<DocumentParser> get parsers => List.unmodifiable(_parsers);

  /// All supported extensions across all parsers.
  List<String> get supportedExtensions {
    return _parsers.expand((p) => p.supportedExtensions).toList();
  }

  /// Find the parser that handles a given normalized format name.
  DocumentParser? findParser(String format) {
    for (final p in _parsers) {
      if (p.supportedExtensions.any((e) => e == format)) {
        return p;
      }
    }
    return null;
  }

  /// Find the parser for a file using extension + magic bytes detection.
  Future<DocumentParser?> detectParser(String filePath) async {
    final detection = await _detector.detect(filePath);
    if (detection.confidence == DetectionConfidence.none) return null;
    return findParser(detection.detectedFormat);
  }

  /// Whether any registered parser handles this format.
  bool supports(String format) => findParser(format) != null;

  /// Whether any registered parser handles this file extension.
  bool supportsExtension(String ext) {
    final format = FileTypeDetector.extToFormat[ext.toLowerCase()];
    return format != null && supports(format);
  }

  /// Detect and return file type info for a file path.
  Future<FileTypeDetection> detectFileType(String filePath) {
    return _detector.detect(filePath);
  }
}
