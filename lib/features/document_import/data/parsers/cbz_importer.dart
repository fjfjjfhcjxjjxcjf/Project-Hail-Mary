import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:archive/archive.dart';

import '../../domain/entities/document_content.dart';
import '../../domain/entities/document_parser.dart';

/// Robust CBZ/ZIP archive importer with natural alphanumeric sorting
/// and safe image extraction to prevent buffer overflow crashes.
class CbzImporter extends DocumentParser {
  @override
  String get name => 'CBZ Importer';

  @override
  List<String> get supportedExtensions => ['cbz', 'zip'];

  // Maximum total size for all extracted images (50MB limit)
  static const int _maxTotalSize = 50 * 1024 * 1024;
  
  // Maximum number of images to prevent memory issues
  static const int _maxImages = 200;

  @override
  Future<ParserResult> parse(String filePath) async {
    return _parse(filePath);
  }

  /// Alias for parse() — compatibility with any parser expecting parseDocument
  Future<ParserResult> parseDocument(String filePath) async {
    return _parse(filePath);
  }

  /// Internal parsing logic shared between parse() and parseDocument()
  Future<ParserResult> _parse(String filePath) async {
    final sw = Stopwatch()..start();
    final warnings = <ImportWarning>[];

    try {
      final file = File(filePath);
      if (!await file.exists()) {
        sw.stop();
        return ParserResult.failure(
          error: const ImportError(
            type: ImportErrorType.fileNotFound,
            message: 'File not found',
          ),
          parserName: name,
          elapsedTime: sw.elapsed,
        );
      }

      final fileSize = await file.length();
      if (fileSize == 0) {
        sw.stop();
        return ParserResult.failure(
          error: const ImportError(
            type: ImportErrorType.fileEmpty,
            message: 'File is empty',
          ),
          parserName: name,
          elapsedTime: sw.elapsed,
        );
      }

      final bytes = await file.readAsBytes();
      
      // Verify ZIP magic number (PK\x03\x04)
      if (!_isZipFile(bytes)) {
        sw.stop();
        return ParserResult.failure(
          error: const ImportError(
            type: ImportErrorType.corruptedFile,
            message: 'Not a valid ZIP/CBZ archive',
          ),
          parserName: name,
          elapsedTime: sw.elapsed,
        );
      }

      Archive archive;
      try {
        archive = ZipDecoder().decodeBytes(bytes);
      } catch (e) {
        sw.stop();
        return ParserResult.failure(
          error: ImportError(
            type: ImportErrorType.corruptedFile,
            message: 'Cannot decompress archive: $e',
          ),
          parserName: name,
          elapsedTime: sw.elapsed,
        );
      }

      // Extract only valid image files with size limits
      final extractedFiles = <_ExtractedImage>[];
      int totalSize = 0;
      
      for (final f in archive.files) {
        if (!f.isFile) continue;
        if (!_isImageFile(f.name)) continue;
        
        // Clamp content extraction to actual array bounds
        List<int> content;
        try {
          final rawContent = f.content;
          if (rawContent is Uint8List) {
            // Ensure we don't access beyond bounds
            final safeLength = rawContent.length.clamp(0, _maxTotalSize);
            content = rawContent.sublist(0, safeLength);
          } else if (rawContent is List<int>) {
            final safeLength = rawContent.length.clamp(0, _maxTotalSize);
            content = List<int>.from(rawContent.sublist(0, safeLength));
          } else {
            continue;
          }
        } catch (e) {
          warnings.add(ImportWarning('Failed to extract ${f.name}: $e'));
          continue;
        }

        // Skip oversized single files (max 20MB each)
        if (content.length > 20 * 1024 * 1024) {
          warnings.add(ImportWarning('Skipping oversized file: ${f.name} (>20MB)'));
          continue;
        }

        totalSize += content.length;
        if (totalSize > _maxTotalSize) {
          warnings.add(ImportWarning(
            'Reached maximum total size limit (${_maxTotalSize ~/ 1024 ~/ 1024}MB), stopping extraction',
          ));
          break;
        }

        extractedFiles.add(_ExtractedImage(f.name, Uint8List.fromList(content)));

        if (extractedFiles.length >= _maxImages) {
          warnings.add(ImportWarning('Reached maximum image limit ($_maxImages), stopping extraction'));
          break;
        }
      }

      if (extractedFiles.isEmpty) {
        sw.stop();
        return ParserResult.failure(
          error: const ImportError(
            type: ImportErrorType.parseFailed,
            message: 'No valid image pages found in archive',
          ),
          parserName: name,
          elapsedTime: sw.elapsed,
        );
      }

      // Sort using natural alphanumeric order (page_1.jpg, page_2.jpg, page_10.jpg)
      extractedFiles.sort((a, b) => _naturalCompare(a.name, b.name));

      final pages = <DocumentPage>[];
      final allImages = <DocumentImage>[];

      for (var i = 0; i < extractedFiles.length; i++) {
        final imgFile = extractedFiles[i];
        try {
          final label = _extractFilename(imgFile.name);
          final image = DocumentImage(
            label: label,
            bytes: imgFile.bytes,
            pageNumber: i + 1,
          );
          allImages.add(image);

          pages.add(
            DocumentPage(
              pageNumber: i + 1,
              text: '[Page ${i + 1}: ${label}]',
              images: [image],
            ),
          );
        } catch (e) {
          warnings.add(ImportWarning('Failed to process ${imgFile.name}: $e'));
        }
      }

      final isRtl = _detectRtlFromNames(extractedFiles.map((f) => f.name).toList());

      sw.stop();

      return ParserResult.success(
        content: DocumentContent(
          extractedText: pages.map((p) => p.text).join('\n\n'),
          pages: pages,
          images: allImages,
          metadata: DocumentMetadata(
            pageCount: pages.length,
            fileSizeBytes: fileSize,
            readingDirection: isRtl
                ? DocumentReadingDirection.rtl
                : DocumentReadingDirection.ltr,
            parserUsed: name,
            importedAt: DateTime.now(),
          ),
        ),
        warnings: warnings,
        parserName: name,
        elapsedTime: sw.elapsed,
      );
    } catch (e) {
      sw.stop();
      return ParserResult.failure(
        error: ImportError(
          type: ImportErrorType.parseFailed,
          message: 'CBZ parsing failed: $e',
          filePath: filePath,
          parserName: name,
        ),
        parserName: name,
        elapsedTime: sw.elapsed,
      );
    }
  }

  bool _isZipFile(List<int> bytes) =>
      bytes.length >= 4 &&
      bytes[0] == 0x50 &&
      bytes[1] == 0x4B &&
      bytes[2] == 0x03 &&
      bytes[3] == 0x04;

  bool _isImageFile(String name) {
    final lower = name.toLowerCase();
    // Skip macOS resource fork / metadata junk entries in ZIP/CBZ archives
    if (lower.startsWith('__macosx/') || lower.contains('/__macosx/')) {
      return false;
    }
    final baseName = lower.split('/').last;
    if (baseName.startsWith('._') || baseName == '.ds_store') {
      return false;
    }
    return lower.endsWith('.jpg') ||
        lower.endsWith('.jpeg') ||
        lower.endsWith('.png') ||
        lower.endsWith('.webp') ||
        lower.endsWith('.bmp') ||
        lower.endsWith('.gif');
  }

  String _extractFilename(String path) {
    final parts = path.split('/');
    return parts.isNotEmpty ? parts.last : path;
  }

  /// Natural alphanumeric comparison for proper numeric sorting
  int _naturalCompare(String a, String b) {
    final aParts = _splitNatural(a);
    final bParts = _splitNatural(b);
    
    final maxLength = math.min(aParts.length, bParts.length);
    for (var i = 0; i < maxLength; i++) {
      final aIsNum = _isNumeric(aParts[i]);
      final bIsNum = _isNumeric(bParts[i]);
      
      if (aIsNum && bIsNum) {
        final aNum = int.tryParse(aParts[i]) ?? 0;
        final bNum = int.tryParse(bParts[i]) ?? 0;
        final cmp = aNum.compareTo(bNum);
        if (cmp != 0) return cmp;
      } else {
        final cmp = aParts[i].compareTo(bParts[i]);
        if (cmp != 0) return cmp;
      }
    }
    return aParts.length.compareTo(bParts.length);
  }

  bool _isNumeric(String s) => int.tryParse(s) != null;

  List<String> _splitNatural(String s) {
    final parts = <String>[];
    final buffer = StringBuffer();
    bool? lastWasDigit;
    
    for (final char in s.split('')) {
      final isDigit = _isNumeric(char);
      if (lastWasDigit != null && lastWasDigit != isDigit) {
        parts.add(buffer.toString());
        buffer.clear();
      }
      buffer.write(char);
      lastWasDigit = isDigit;
    }
    if (buffer.isNotEmpty) parts.add(buffer.toString());
    return parts;
  }

  bool _detectRtlFromNames(List<String> filenames) {
    for (final name in filenames) {
      for (final char in name.codeUnits) {
        if ((char >= 0x4E00 && char <= 0x9FFF) ||
            (char >= 0x3040 && char <= 0x30FF)) {
          return true;
        }
      }
    }
    return false;
  }
}

/// Helper class to hold extracted image data
class _ExtractedImage {
  final String name;
  final Uint8List bytes;
  
  const _ExtractedImage(this.name, this.bytes);
}
