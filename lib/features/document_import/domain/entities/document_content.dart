/// Represents the extracted content from any document format.
/// This is the single input type that [TranslationScreen] receives.
class DocumentContent {
  /// Full extracted text (plain text representation).
  final String extractedText;

  /// Individual pages, if the document has page structure.
  final List<DocumentPageContent> pages;

  /// Images extracted from the document (e.g., comic panels, embedded images).
  final List<DocumentImage> images;

  /// Document metadata (title, author, format info, etc.).
  final Map<String, String> metadata;

  /// Detected reading direction of the source text.
  final DocumentReadingDirection readingDirection;

  /// Detected or provided source language code (e.g., 'en', 'ja').
  final String? sourceLanguage;

  /// Original file name.
  final String fileName;

  /// Original file extension.
  final String fileExtension;

  const DocumentContent({
    required this.extractedText,
    this.pages = const [],
    this.images = const [],
    this.metadata = const {},
    this.readingDirection = DocumentReadingDirection.ltr,
    this.sourceLanguage,
    required this.fileName,
    required this.fileExtension,
  });

  /// Whether this document contains images (e.g., comics, scanned docs).
  bool get hasImages => images.isNotEmpty;

  /// Whether this document has page-level structure.
  bool get hasPages => pages.isNotEmpty;

  /// Total character count across all text.
  int get totalCharacters => extractedText.length;
}

/// A single page of content extracted from a document.
class DocumentPageContent {
  final int pageNumber;
  final String text;
  final List<DocumentImage> images;

  const DocumentPageContent({
    required this.pageNumber,
    required this.text,
    this.images = const [],
  });
}

/// An image extracted from a document.
class DocumentImage {
  final String? label;
  final List<int> bytes;
  final int? pageNumber;

  const DocumentImage({
    this.label,
    required this.bytes,
    this.pageNumber,
  });
}

/// Reading direction detected in the document.
enum DocumentReadingDirection {
  ltr,
  rtl,
  vertical,
  auto,
}
