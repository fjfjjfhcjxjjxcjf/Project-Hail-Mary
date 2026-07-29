import '../entities/document_element.dart';

/// Interface for parsers that preserve layout information.
/// Each parser extracts text blocks with positions, images with positions,
/// and other elements, enabling "replace in place" translation.
abstract class LayoutParser {
  /// Parse a file and extract the full layout with all elements.
  Future<DocumentLayout> parseLayout(String filePath);

  /// Supported file extensions.
  List<String> get supportedExtensions;
}
