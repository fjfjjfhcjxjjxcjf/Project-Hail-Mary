import 'dart:convert';
import 'dart:io';

import 'package:logger/logger.dart';
import 'package:path_provider/path_provider.dart';

/// Backup and restore service.
class BackupService {
  final Logger _logger = Logger(printer: PrettyPrinter(methodCount: 0));

  /// Export settings to JSON.
  Future<String> exportSettings(Map<String, dynamic> settings) async {
    final dir = await getApplicationDocumentsDirectory();
    final file = File('${dir.path}/doclingo_settings_backup.json');
    await file.writeAsString(jsonEncode(settings));
    _logger.i('Settings exported to ${file.path}');
    return file.path;
  }

  /// Import settings from JSON file.
  Future<Map<String, dynamic>?> importSettings(String filePath) async {
    try {
      final file = File(filePath);
      if (!await file.exists()) return null;
      final content = await file.readAsString();
      return jsonDecode(content) as Map<String, dynamic>;
    } catch (e) {
      _logger.e('Settings import failed: $e');
      return null;
    }
  }

  /// Backup a project (JSON export).
  Future<String> backupProject(
    Map<String, dynamic> projectData,
    String projectId,
  ) async {
    final dir = await getApplicationDocumentsDirectory();
    final backupDir = Directory('${dir.path}/backups');
    await backupDir.create(recursive: true);
    final file = File('${backupDir.path}/project_$projectId.json');
    await file.writeAsString(jsonEncode(projectData));
    _logger.i('Project backed up to ${file.path}');
    return file.path;
  }

  /// Restore a project from backup.
  Future<Map<String, dynamic>?> restoreProject(String filePath) async {
    try {
      final file = File(filePath);
      if (!await file.exists()) return null;
      final content = await file.readAsString();
      return jsonDecode(content) as Map<String, dynamic>;
    } catch (e) {
      _logger.e('Project restore failed: $e');
      return null;
    }
  }

  /// List available backups.
  Future<List<FileSystemEntity>> listBackups() async {
    final dir = await getApplicationDocumentsDirectory();
    final backupDir = Directory('${dir.path}/backups');
    if (!await backupDir.exists()) return [];
    return backupDir.listSync();
  }
}
