import '../../domain/entities/document_analysis.dart';

/// Abstract interface for document format parsers.
/// Each supported format implements this interface.
abstract class DocumentParser {
  /// The format this parser handles
  SupportedFormat get format;
  
  /// File extensions this parser supports (e.g., ['.epub', '.zip'])
  List<String> get supportedExtensions;
  
  /// Human-readable name
  String get name;
  
  /// Whether this parser is available on the current platform
  bool get isAvailable;
  
  /// Parse a document file into a DocumentAnalysis
  Future<DocumentAnalysis> parse({
    required String filePath,
    required String sourceLanguage,
    String targetLanguage = '',
  });
  
  /// Quick check if a file can be parsed by this parser
  bool canParse(String filePath);
}
