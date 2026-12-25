import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

class ExportCancelledException implements Exception {
  final String message;
  const ExportCancelledException([this.message = 'ذخیره فایل لغو شد']);
  @override
  String toString() => message;
}

class ExportSaveResult {
  final String fileName;
  final String savedPath;
  final String displayPath;
  final int sizeBytes;
  final bool savedViaPicker;

  const ExportSaveResult({
    required this.fileName,
    required this.savedPath,
    required this.displayPath,
    required this.sizeBytes,
    this.savedViaPicker = false,
  });
}

/// Shared export filename sanitization, scoped-storage-safe public directory saving,
/// and Android FileProvider system open helper.
class ExportStorageHelper {
  ExportStorageHelper._();

  static const String defaultPublicDirPath =
      '/storage/emulated/0/Download/HailMary_Translations';

  static const MethodChannel _fileOpenerChannel =
      MethodChannel('com.holkimanyus/file_opener');

  /// Sanitizes a base title (strips z-library tags, illegal chars, max 60 chars, `_fa` suffix).
  static String sanitizeBaseTitle(String rawName) {
    var base = rawName.trim();
    base = base.replaceAll(
      RegExp(
        r'\.(pdf|epub|docx?|txt|md|markdown|json|html?|srt|vtt|cbz|cbr|zip|rar|png|jpe?g|webp|bmp|gif)$',
        caseSensitive: false,
      ),
      '',
    );
    // Strip z-library / 1lib / calibre digital release parentheticals or trailing domains
    base = base.replaceAll(
      RegExp(r'\([^)]*(z-?lib(?:rary)?|1lib(?:\.\w+)?|libgen|epub|pdfdrive)[^)]*\)', caseSensitive: false),
      ' ',
    );
    base = base.replaceAll(
      RegExp(r'\b(z-?library|z-?lib|1lib(?:\.\w+)?)\b', caseSensitive: false),
      ' ',
    );
    // Remove illegal filesystem characters and parentheses/brackets that clutter names
    base = base.replaceAll(RegExp(r'[<>:"/\\|?*,\(\)\[\]]+'), ' ');
    // Collapse whitespace and separators to clean single underscores
    base = base.trim().replaceAll(RegExp(r'[\s_]+'), '_');
    base = base.replaceAll(RegExp(r'^_+|_+$'), '');
    base = base.replaceAll(RegExp(r'(_fa|_translated)+$', caseSensitive: false), '');
    base = base.replaceAll(RegExp(r'^_+|_+$'), '');

    if (base.isEmpty) {
      base = 'document';
    }
    if (base.length > 60) {
      base = base.substring(0, 60).replaceAll(RegExp(r'_+$'), '');
      if (base.isEmpty) base = 'document';
    }
    return '${base}_fa';
  }

  /// Strips `(z-library...)` / `1lib.sk`, illegal chars `[<>:"/\\|?*,]`,
  /// trims base name to max 60 chars, appends `_fa`, and returns `<base>_fa.<ext>`.
  static String sanitizeExportFilename(String rawName, String ext) {
    final cleanExt = ext.replaceAll(RegExp(r'^\.+'), '').trim().toLowerCase();
    final stem = sanitizeBaseTitle(rawName);
    return '$stem.$cleanExt';
  }

  /// Writes bytes directly to [targetDir] using unique `_1`, `_2` suffixing if needed.
  static Future<String> _writeUniqueToDirectory(
    Directory targetDir,
    String fileName,
    Uint8List bytes,
  ) async {
    if (!await targetDir.exists()) {
      await targetDir.create(recursive: true);
    }
    final dotIdx = fileName.lastIndexOf('.');
    final stem = dotIdx > 0 ? fileName.substring(0, dotIdx) : fileName;
    final ext = dotIdx > 0 ? fileName.substring(dotIdx) : '';

    var candidatePath = '${targetDir.path}/$fileName';
    var counter = 1;
    while (await File(candidatePath).exists()) {
      candidatePath = '${targetDir.path}/${stem}_$counter$ext';
      counter++;
    }
    final outFile = File(candidatePath);
    await outFile.writeAsBytes(bytes, flush: true);
    return outFile.path;
  }

  /// Saves bytes into a dedicated subfolder under [customDirectory] or
  /// `/storage/emulated/0/Download/HailMary_Translations/<subfolder>/`,
  /// falling back to SAF FilePicker if direct filesystem write fails.
  static Future<ExportSaveResult> saveExportedBytesInSubfolder({
    required Uint8List bytes,
    required String subfolderRawName,
    required String fileName,
    required String ext,
    String? customDirectory,
  }) async {
    final folderName = sanitizeBaseTitle(subfolderRawName);
    final baseRoots = <String>[
      if (customDirectory != null && customDirectory.trim().isNotEmpty)
        customDirectory.trim(),
      defaultPublicDirPath,
    ];

    for (final root in baseRoots) {
      try {
        final targetDir = Directory('$root/$folderName');
        final saved = await _writeUniqueToDirectory(targetDir, fileName, bytes);
        return ExportSaveResult(
          fileName: saved.split('/').last,
          savedPath: saved,
          displayPath: formatDisplayPath(saved),
          sizeBytes: bytes.length,
        );
      } catch (e) {
        debugPrint('[ExportStorage] Subfolder write failed ($root/$folderName): $e');
      }
    }

    return saveExportedBytes(
      bytes: bytes,
      rawName: '${folderName}_$fileName',
      ext: ext,
      customDirectory: customDirectory,
    );
  }

  /// 3-step Android-safe export save pipeline:
  /// 1) Custom folder from Settings (if configured & writable)
  /// 2) `/storage/emulated/0/Download/HailMary_Translations/`
  /// 3) System SAF FilePicker (`FilePicker.platform.saveFile`)
  static Future<ExportSaveResult> saveExportedBytes({
    required Uint8List bytes,
    required String rawName,
    required String ext,
    String? customDirectory,
  }) async {
    final cleanName = sanitizeExportFilename(rawName, ext);
    final errors = <String>[];

    // Step 1: User-configured custom folder
    if (customDirectory != null && customDirectory.trim().isNotEmpty) {
      try {
        final saved = await _writeUniqueToDirectory(
          Directory(customDirectory.trim()),
          cleanName,
          bytes,
        );
        return ExportSaveResult(
          fileName: saved.split('/').last,
          savedPath: saved,
          displayPath: formatDisplayPath(saved),
          sizeBytes: bytes.length,
        );
      } catch (e) {
        errors.add('Custom dir ($customDirectory): $e');
        debugPrint('[ExportStorage] Custom directory write failed: $e');
      }
    }

    // Step 2: Public Android Downloads/HailMary_Translations folder
    try {
      final saved = await _writeUniqueToDirectory(
        Directory(defaultPublicDirPath),
        cleanName,
        bytes,
      );
      return ExportSaveResult(
        fileName: saved.split('/').last,
        savedPath: saved,
        displayPath: formatDisplayPath(saved),
        sizeBytes: bytes.length,
      );
    } catch (e) {
      errors.add('Downloads dir: $e');
      debugPrint('[ExportStorage] Public Downloads write failed ($e); launching SAF picker.');
    }

    // Step 3: SAF FilePicker fallback (Android 11–15 scoped storage safe)
    try {
      final cleanExt = ext.replaceAll(RegExp(r'^\.+'), '').trim().toLowerCase();
      final pickedPath = await FilePicker.platform.saveFile(
        dialogTitle: 'انتخاب مسیر ذخیره فایل',
        fileName: cleanName,
        bytes: bytes,
        type: FileType.custom,
        allowedExtensions: [cleanExt],
      );
      if (pickedPath != null && pickedPath.trim().isNotEmpty) {
        return ExportSaveResult(
          fileName: cleanName,
          savedPath: pickedPath.trim(),
          displayPath: formatDisplayPath(pickedPath.trim()),
          sizeBytes: bytes.length,
          savedViaPicker: true,
        );
      }
      throw const ExportCancelledException();
    } on ExportCancelledException {
      rethrow;
    } catch (e) {
      throw Exception(
        'ذخیره فایل ناموفق بود (${errors.join(' | ')} | SAF: $e)',
      );
    }
  }

  static String formatDisplayPath(String fullPath) {
    const prefix = '/storage/emulated/0/';
    if (fullPath.startsWith(prefix)) {
      return fullPath.substring(prefix.length);
    }
    return fullPath;
  }

  static String formatFileSize(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).toStringAsFixed(0)} KB';
    }
    return '${(bytes / (1024 * 1024)).toStringAsFixed(2)} MB';
  }

  static String mimeTypeForExtension(String ext) {
    switch (ext.replaceAll('.', '').toLowerCase()) {
      case 'pdf':
        return 'application/pdf';
      case 'docx':
        return 'application/vnd.openxmlformats-officedocument.wordprocessingml.document';
      case 'epub':
        return 'application/epub+zip';
      case 'html':
      case 'htm':
        return 'text/html';
      case 'md':
      case 'markdown':
        return 'text/markdown';
      case 'json':
        return 'application/json';
      case 'txt':
      case 'srt':
      case 'vtt':
        return 'text/plain';
      case 'png':
        return 'image/png';
      case 'jpg':
      case 'jpeg':
        return 'image/jpeg';
      case 'webp':
        return 'image/webp';
      case 'bmp':
        return 'image/bmp';
      case 'gif':
        return 'image/gif';
      case 'cbz':
        return 'application/x-cbz';
      case 'zip':
        return 'application/zip';
      default:
        return '*/*';
    }
  }

  /// Opens a saved file with the system viewer via Android FileProvider MethodChannel.
  static Future<bool> openFileWithSystem(String path, String ext) async {
    if (Platform.isAndroid) {
      final ok = await _fileOpenerChannel.invokeMethod<bool>('openFile', {
        'path': path,
        'mimeType': mimeTypeForExtension(ext),
      });
      return ok ?? false;
    }
    return false;
  }
}
