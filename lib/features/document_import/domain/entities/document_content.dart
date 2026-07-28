import 'dart:io';
import 'dart:convert';

/// Reading direction detected in the document.
enum DocumentReadingDirection { ltr, rtl, vertical, auto }

/// Comprehensive metadata for an imported document.
class DocumentMetadata {
  final String? title;
  final String? author;
  final String? detectedLanguage;
  final int pageCount;
  final DocumentReadingDirection readingDirection;
  final int fileSizeBytes;
  final String? checksum;
  final String parserUsed;
  final DateTime importedAt;

  const DocumentMetadata({
    this.title,
    this.author,
    this.detectedLanguage,
    this.pageCount = 0,
    this.readingDirection = DocumentReadingDirection.ltr,
    this.fileSizeBytes = 0,
    this.checksum,
    required this.parserUsed,
    required this.importedAt,
  });

  Map<String, String> toMap() => {
        if (title != null) 'title': title!,
        if (author != null) 'author': author!,
        if (detectedLanguage != null) 'language': detectedLanguage!,
        'pages': pageCount.toString(),
        'readingDirection': readingDirection.name,
        'fileSize': _formatSize(fileSizeBytes),
        if (checksum != null) 'checksum': checksum!,
        'parser': parserUsed,
        'imported': importedAt.toIso8601String(),
      };

  String _formatSize(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
}

/// Optional layout information for a page.
class PageLayoutInfo {
  final double? width;
  final double? height;
  final bool isScanned;

  const PageLayoutInfo({this.width, this.height, this.isScanned = false});
}

/// A single page of content extracted from a document.
class DocumentPage {
  final int pageNumber;
  final String text;
  final List<DocumentImage> images;
  final DocumentReadingDirection? readingDirection;
  final PageLayoutInfo? layoutInfo;

  const DocumentPage({
    required this.pageNumber,
    required this.text,
    this.images = const [],
    this.readingDirection,
    this.layoutInfo,
  });

  int get characterCount => text.length;
  int get wordCount => text.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).length;
  bool get hasImages => images.isNotEmpty;
  bool get isEmpty => text.trim().isEmpty && images.isEmpty;
}

/// An image extracted from a document.
class DocumentImage {
  final String? label;
  final List<int> bytes;
  final int? pageNumber;

  const DocumentImage({this.label, required this.bytes, this.pageNumber});
}

/// Represents the extracted content from any document format.
/// This is the single input type that TranslationScreen receives.
class DocumentContent {
  final String extractedText;
  final List<DocumentPage> pages;
  final List<DocumentImage> images;
  final DocumentMetadata metadata;

  const DocumentContent({
    required this.extractedText,
    this.pages = const [],
    this.images = const [],
    required this.metadata,
  });

  bool get hasImages => images.isNotEmpty;
  bool get hasPages => pages.isNotEmpty;
  int get totalCharacters => extractedText.length;
  int get totalPages => pages.length;

  /// Convenience: text of a specific page.
  String textOfPage(int pageNumber) {
    final idx = pageNumber - 1;
    if (idx < 0 || idx >= pages.length) return '';
    return pages[idx].text;
  }
}
