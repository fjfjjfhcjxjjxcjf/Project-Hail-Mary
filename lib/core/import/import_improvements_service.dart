import 'dart:io';

import 'package:logger/logger.dart';

/// Import preview data.
class ImportPreview {
  final String filePath;
  final String fileName;
  final String format;
  final int fileSizeBytes;
  final String encoding;
  final String? detectedLanguage;
  final int? pageCount;
  final String? estimatedProcessingTime;
  final Map<String, dynamic> metadata;

  const ImportPreview({
    required this.filePath,
    required this.fileName,
    required this.format,
    required this.fileSizeBytes,
    this.encoding = 'UTF-8',
    this.detectedLanguage,
    this.pageCount,
    this.estimatedProcessingTime,
    this.metadata = const {},
  });

  String get fileSizeFormatted {
    if (fileSizeBytes < 1024) return '$fileSizeBytes B';
    if (fileSizeBytes < 1024 * 1024)
      return '${(fileSizeBytes / 1024).toStringAsFixed(1)} KB';
    return '${(fileSizeBytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
}

/// Import Improvements Service.
/// Provides preview and metadata before importing.
class ImportImprovementsService {
  final Logger _logger = Logger(printer: PrettyPrinter(methodCount: 0));

  /// Generate import preview for a file.
  Future<ImportPreview> preview(String filePath) async {
    _logger.i('Generating import preview for: $filePath');

    final file = File(filePath);
    final exists = await file.exists();

    if (!exists) {
      return ImportPreview(
        filePath: filePath,
        fileName: filePath.split('/').last,
        format: _getFormat(filePath),
        fileSizeBytes: 0,
      );
    }

    final stat = await file.stat();
    final fileName = filePath.split('/').last;

    return ImportPreview(
      filePath: filePath,
      fileName: fileName,
      format: _getFormat(filePath),
      fileSizeBytes: stat.size,
      detectedLanguage: await _detectLanguage(filePath),
      pageCount: await _estimatePageCount(filePath),
      estimatedProcessingTime: _estimateProcessingTime(stat.size),
    );
  }

  String _getFormat(String path) {
    final ext = path.split('.').last.toLowerCase();
    return ext;
  }

  Future<String?> _detectLanguage(String filePath) async {
    try {
      final file = File(filePath);
      final content = await file.readAsString().catchError((_) => '');

      if (content.isEmpty) return null;

      // Simple language detection based on character ranges
      final sample = content.substring(0, content.length.clamp(0, 500));

      // Check for Arabic/Persian
      if (sample.runes.any((r) => r >= 0x0600 && r <= 0x06FF)) return 'ar/fa';
      // Check for CJK
      if (sample.runes.any((r) => r >= 0x4E00 && r <= 0x9FFF)) return 'zh/ja';
      // Check for Cyrillic
      if (sample.runes.any((r) => r >= 0x0400 && r <= 0x04FF)) return 'ru';
      // Default to English
      return 'en';
    } catch (e) {
      return null;
    }
  }

  Future<int?> _estimatePageCount(String filePath) async {
    try {
      final ext = filePath.split('.').last.toLowerCase();
      if (ext == 'txt' || ext == 'md') {
        final file = File(filePath);
        final content = await file.readAsString().catchError((_) => '');
        final lines = content.split('\n').length;
        return (lines / 50).ceil(); // ~50 lines per page
      }
      return null;
    } catch (e) {
      return null;
    }
  }

  String? _estimateProcessingTime(int fileSizeBytes) {
    final kb = fileSizeBytes / 1024;
    if (kb < 100) return 'Seconds';
    if (kb < 1000) return '1-2 minutes';
    if (kb < 10000) return '2-5 minutes';
    return '5+ minutes';
  }
}
