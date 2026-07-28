import 'dart:io';

/// Confidence level for file type detection.
enum DetectionConfidence {
  high, // Matched by magic bytes + extension
  medium, // Matched by extension only
  low, // Matched by MIME type or heuristic
  none, // Unable to determine
}

/// Result of file type detection.
class FileTypeDetection {
  final String extension;
  final String? mimeType;
  final String detectedFormat; // normalized: 'pdf', 'txt', 'md', etc.
  final DetectionConfidence confidence;

  const FileTypeDetection({
    required this.extension,
    this.mimeType,
    required this.detectedFormat,
    required this.confidence,
  });

  @override
  String toString() =>
      'FileTypeDetection($detectedFormat, ext=$extension, mime=$mimeType, confidence=${confidence.name})';
}

/// Detects file type using extension, MIME hints, and magic bytes.
class FileTypeDetector {
  /// Magic byte signatures for common file types.
  static const Map<String, List<int>> _magicBytes = {
    'pdf': [0x25, 0x50, 0x44, 0x46], // %PDF
    'epub': [0x50, 0x4B, 0x03, 0x04], // PK (ZIP-based)
    'zip': [0x50, 0x4B, 0x03, 0x04], // PK
    'png': [0x89, 0x50, 0x4E, 0x47], // .PNG
    'jpg': [0xFF, 0xD8, 0xFF], // JPEG SOI
    'gif': [0x47, 0x49, 0x46, 0x38], // GIF8
    'bmp': [0x42, 0x4D], // BM
    'webp': [0x52, 0x49, 0x46, 0x46], // RIFF (WebP container)
    'tiff': [0x49, 0x49, 0x2A, 0x00], // II*\0 (little-endian TIFF)
    'tiff_be': [0x4D, 0x4D, 0x00, 0x2A], // MM\0* (big-endian TIFF)
    'cbz': [0x50, 0x4B, 0x03, 0x04], // PK (ZIP-based)
    'cbr': [0x52, 0x61, 0x72, 0x21], // Rar!
    'rar': [0x52, 0x61, 0x72, 0x21], // Rar!
  };

  /// MIME types to format mapping.
  static const Map<String, String> _mimeToFormat = {
    'application/pdf': 'pdf',
    'application/epub+zip': 'epub',
    'application/zip': 'zip',
    'application/x-cbz': 'cbz',
    'application/vnd.comicbook-rar': 'cbr',
    'text/plain': 'txt',
    'text/markdown': 'md',
    'text/html': 'html',
    'image/png': 'png',
    'image/jpeg': 'jpg',
    'image/gif': 'gif',
    'image/webp': 'webp',
    'image/bmp': 'bmp',
    'image/tiff': 'tiff',
  };

  /// Extension to normalized format mapping.
  static const Map<String, String> _extToFormat = {
    'txt': 'txt',
    'md': 'md',
    'markdown': 'md',
    'text': 'txt',
    'pdf': 'pdf',
    'epub': 'epub',
    'zip': 'zip',
    'cbz': 'cbz',
    'cbr': 'cbr',
    'docx': 'docx',
    'png': 'png',
    'jpg': 'jpg',
    'jpeg': 'jpg',
    'gif': 'gif',
    'webp': 'webp',
    'bmp': 'bmp',
    'tiff': 'tiff',
    'tif': 'tiff',
  };

  /// Detect file type from file path.
  Future<FileTypeDetection> detect(String filePath) async {
    final ext = filePath.split('.').last.toLowerCase();
    final extFormat = _extToFormat[ext];

    // Try magic bytes
    String? magicFormat;
    try {
      final file = File(filePath);
      if (await file.exists()) {
        final bytes = await file.openRead(0, 16).first;
        magicFormat = _matchMagicBytes(bytes.toList());
      }
    } catch (_) {
      // Can't read file header — fall through to extension-only
    }

    // Combine results
    if (magicFormat != null && extFormat != null && magicFormat == extFormat) {
      return FileTypeDetection(
        extension: ext,
        detectedFormat: magicFormat,
        confidence: DetectionConfidence.high,
      );
    }

    if (magicFormat != null && extFormat == null) {
      return FileTypeDetection(
        extension: ext,
        detectedFormat: magicFormat,
        confidence: DetectionConfidence.medium,
      );
    }

    if (extFormat != null) {
      return FileTypeDetection(
        extension: ext,
        detectedFormat: extFormat,
        confidence: extFormat == 'txt' || extFormat == 'md'
            ? DetectionConfidence.medium
            : DetectionConfidence.medium,
      );
    }

    return FileTypeDetection(
      extension: ext,
      detectedFormat: ext,
      confidence: DetectionConfidence.none,
    );
  }

  /// Detect file type from bytes (no file path needed).
  FileTypeDetection detectFromBytes(List<int> bytes, String extension) {
    final ext = extension.toLowerCase();
    final extFormat = _extToFormat[ext];
    final magicFormat = _matchMagicBytes(bytes);

    if (magicFormat != null && extFormat != null && magicFormat == extFormat) {
      return FileTypeDetection(
        extension: ext,
        detectedFormat: magicFormat,
        confidence: DetectionConfidence.high,
      );
    }

    if (magicFormat != null) {
      return FileTypeDetection(
        extension: ext,
        detectedFormat: magicFormat,
        confidence: DetectionConfidence.medium,
      );
    }

    if (extFormat != null) {
      return FileTypeDetection(
        extension: ext,
        detectedFormat: extFormat,
        confidence: DetectionConfidence.medium,
      );
    }

    return FileTypeDetection(
      extension: ext,
      detectedFormat: ext,
      confidence: DetectionConfidence.none,
    );
  }

  /// Normalize a MIME type string.
  String? normalizeMime(String mime) => _mimeToFormat[mime];

  /// Match magic bytes against known signatures.
  String? _matchMagicBytes(List<int> header) {
    for (final entry in _magicBytes.entries) {
      if (entry.value.length <= header.length) {
        bool match = true;
        for (int i = 0; i < entry.value.length; i++) {
          if (header[i] != entry.value[i]) {
            match = false;
            break;
          }
        }
        if (match) {
          // Normalize tiff_be to tiff
          return entry.key == 'tiff_be' ? 'tiff' : entry.key;
        }
      }
    }
    return null;
  }
}
