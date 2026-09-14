import 'dart:convert';

import 'package:hive/hive.dart';
import 'package:uuid/uuid.dart';

import '../entities/document_analysis.dart';

final _uuid = Uuid();

/// Represents a translation project that persists progress.
class TranslationProject {
  final String id;
  final String name;
  final String filePath;
  final String sourceLanguage;
  final String targetLanguage;
  final DocumentAnalysis? analysis;
  final ProjectStatus status;
  final double progress;
  final DateTime createdAt;
  final DateTime updatedAt;

  const TranslationProject({
    required this.id,
    required this.name,
    required this.filePath,
    required this.sourceLanguage,
    required this.targetLanguage,
    this.analysis,
    this.status = ProjectStatus.created,
    this.progress = 0.0,
    required this.createdAt,
    required this.updatedAt,
  });

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'filePath': filePath,
    'sourceLanguage': sourceLanguage,
    'targetLanguage': targetLanguage,
    'status': status.name,
    'progress': progress,
    'createdAt': createdAt.toIso8601String(),
    'updatedAt': updatedAt.toIso8601String(),
  };

  factory TranslationProject.fromJson(Map<String, dynamic> json) =>
      TranslationProject(
        id: json['id'] ?? '',
        name: json['name'] ?? '',
        filePath: json['filePath'] ?? '',
        sourceLanguage: json['sourceLanguage'] ?? '',
        targetLanguage: json['targetLanguage'] ?? '',
        status: ProjectStatus.values.firstWhere(
          (s) => s.name == json['status'],
          orElse: () => ProjectStatus.created,
        ),
        progress: (json['progress'] as num?)?.toDouble() ?? 0.0,
        createdAt: DateTime.parse(
          json['createdAt'] ?? DateTime.now().toIso8601String(),
        ),
        updatedAt: DateTime.parse(
          json['updatedAt'] ?? DateTime.now().toIso8601String(),
        ),
      );
}

enum ProjectStatus { created, analyzing, translating, completed, failed }

/// Service for managing translation projects.
class ProjectService {
  Box<Map>? _projectsBox;

  Future<void> initialize() async {
    _projectsBox = await Hive.openBox<Map>('translation_projects');
  }

  /// Create a new project.
  Future<TranslationProject> createProject({
    required String name,
    required String filePath,
    required String sourceLanguage,
    required String targetLanguage,
  }) async {
    final now = DateTime.now();
    final project = TranslationProject(
      id: _uuid.v4(),
      name: name,
      filePath: filePath,
      sourceLanguage: sourceLanguage,
      targetLanguage: targetLanguage,
      createdAt: now,
      updatedAt: now,
    );

    await _saveProject(project);
    return project;
  }

  /// Update project progress.
  Future<void> updateProgress(
    String projectId,
    double progress,
    ProjectStatus status,
  ) async {
    final project = getProject(projectId);
    if (project == null) return;

    final updated = TranslationProject(
      id: project.id,
      name: project.name,
      filePath: project.filePath,
      sourceLanguage: project.sourceLanguage,
      targetLanguage: project.targetLanguage,
      analysis: project.analysis,
      status: status,
      progress: progress,
      createdAt: project.createdAt,
      updatedAt: DateTime.now(),
    );

    await _saveProject(updated);
  }

  /// Get a project by ID.
  TranslationProject? getProject(String id) {
    final data = _projectsBox?.get(id);
    if (data == null) return null;
    return TranslationProject.fromJson(Map<String, dynamic>.from(data));
  }

  /// Get all projects.
  List<TranslationProject> getAllProjects() {
    if (_projectsBox == null) return [];
    return _projectsBox!.values
        .map(
          (data) =>
              TranslationProject.fromJson(Map<String, dynamic>.from(data)),
        )
        .toList()
      ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
  }

  /// Delete a project.
  Future<void> deleteProject(String id) async {
    await _projectsBox?.delete(id);
  }

  Future<void> _saveProject(TranslationProject project) async {
    await _projectsBox?.put(project.id, project.toJson());
  }
}
