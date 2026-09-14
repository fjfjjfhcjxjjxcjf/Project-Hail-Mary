import 'dart:io';
import 'dart:math';

import 'package:archive/archive.dart';

import '../../domain/entities/document_content.dart';
import '../../domain/entities/document_parser.dart';

/// Memory-safe Comic Book parser for CBZ (ZIP) and CBR (RAR) archives.
class ComicParser extends DocumentParser {
  @override
  String get name => 'Comic Parser';

  @override
  List<String> get supportedExtensions => ['cbz', 'cbr'];

  @override
  Future<ParserResult> parse(String filePath) async {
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

      final ext = filePath.split('.').last.toLowerCase();
      final bytes = await file.readAsBytes();
      Archive? archive;

      if (ext == 'cbz' || _isZipFile(bytes)) {
        try {
          archive = ZipDecoder().decodeBytes(bytes);
        } catch (e) {
          sw.stop();
          return ParserResult.failure(
            error: const ImportError(
              type: ImportErrorType.corruptedFile,
              message: 'Cannot decompress CBZ archive',
            ),
            parserName: name,
            elapsedTime: sw.elapsed,
          );
        }
      } else if (ext == 'cbr' || _isRarFile(bytes)) {
        sw.stop();
        return ParserResult.failure(
          error: const ImportError(
            type: ImportErrorType.unsupportedFormat,
            message: 'CBR (RAR) format requires conversion to CBZ',
          ),
          parserName: name,
          elapsedTime: sw.elapsed,
        );
      }

      if (archive == null) {
        sw.stop();
        return ParserResult.failure(
          error: const ImportError(
            type: ImportErrorType.corruptedFile,
            message: 'Failed to decode comic archive',
          ),
          parserName: name,
          elapsedTime: sw.elapsed,
        );
      }

      final imageFiles =
          archive.files.where((f) => f.isFile && _isImageFile(f.name)).toList()
            ..sort((a, b) => _naturalCompare(a.name, b.name));

      if (imageFiles.isEmpty) {
        sw.stop();
        return ParserResult.failure(
          error: const ImportError(
            type: ImportErrorType.parseFailed,
            message: 'No image pages found in comic archive',
          ),
          parserName: name,
          elapsedTime: sw.elapsed,
        );
      }

      final pages = <DocumentPage>[];
      final allImages = <DocumentImage>[];
      final textBuffer = StringBuffer();

      for (var i = 0; i < imageFiles.length; i++) {
        final imgFile = imageFiles[i];
        try {
          final content = imgFile.content;
          if (content is List<int> && content.isNotEmpty) {
            final image = DocumentImage(
              label: imgFile.name.split('/').last,
              bytes: content,
              pageNumber: i + 1,
            );
            allImages.add(image);

            pages.add(
              DocumentPage(
                pageNumber: i + 1,
                text: '[Page ${i + 1}: ${imgFile.name.split('/').last}]',
                images: [image],
              ),
            );

            textBuffer.write(
              '[Page ${i + 1}: ${imgFile.name.split('/').last}]\n',
            );
          }
        } catch (e) {
          warnings.add(ImportWarning('Failed to extract ${imgFile.name}: $e'));
        }
      }

      final isRtl = _detectRtlFromFilenames(
        imageFiles.map((f) => f.name).toList(),
      );
      sw.stop();

      return ParserResult.success(
        content: DocumentContent(
          extractedText: textBuffer.toString().trim(),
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
          message: 'Comic parsing failed: $e',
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

  bool _isRarFile(List<int> bytes) =>
      bytes.length >= 4 &&
      bytes[0] == 0x52 &&
      bytes[1] == 0x61 &&
      bytes[2] == 0x72 &&
      bytes[3] == 0x21;

  bool _isImageFile(String name) {
    final lower = name.toLowerCase();
    return lower.endsWith('.jpg') ||
        lower.endsWith('.jpeg') ||
        lower.endsWith('.png') ||
        lower.endsWith('.webp') ||
        lower.endsWith('.bmp');
  }

  int _naturalCompare(String a, String b) {
    final aParts = _splitNatural(a);
    final bParts = _splitNatural(b);
    for (var i = 0; i < min(aParts.length, bParts.length); i++) {
      final aIsNum = int.tryParse(aParts[i]) != null;
      final bIsNum = int.tryParse(bParts[i]) != null;
      if (aIsNum && bIsNum) {
        final cmp = int.parse(aParts[i]).compareTo(int.parse(bParts[i]));
        if (cmp != 0) return cmp;
      } else {
        final cmp = aParts[i].compareTo(bParts[i]);
        if (cmp != 0) return cmp;
      }
    }
    return aParts.length.compareTo(bParts.length);
  }

  List<String> _splitNatural(String s) {
    final parts = <String>[];
    final buffer = StringBuffer();
    bool? lastWasDigit;
    for (final char in s.split('')) {
      final isDigit = int.tryParse(char) != null;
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

  bool _detectRtlFromFilenames(List<String> filenames) {
    for (final name in filenames) {
      for (final char in name.codeUnits) {
        if ((char >= 0x4E00 && char <= 0x9FFF) ||
            (char >= 0x3040 && char <= 0x30FF))
          return true;
      }
    }
    return false;
  }
}
