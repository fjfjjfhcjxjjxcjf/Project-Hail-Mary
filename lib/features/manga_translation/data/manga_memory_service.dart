import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import '../domain/models/manga_models.dart';

class MangaCheckpointStatus {
  MangaCheckpointStatus._();

  static const String inProgress = 'in_progress';
  static const String pausedQuota = 'paused_quota';
  static const String paused = 'paused';
  static const String error = 'error';
  static const String completed = 'completed';
}

/// Persisted metadata & assets for a single manga/comic page inside a checkpoint.
class MangaPageStateRecord {
  final int pageIndex;
  final String filename;
  final int width;
  final int height;
  String status;
  String? errorMessage;
  List<MangaTextRegion> regions;
  String originalFile;
  String cleanedFile;
  String renderedFile;

  MangaPageStateRecord({
    required this.pageIndex,
    required this.filename,
    this.width = 0,
    this.height = 0,
    this.status = MangaPageStatus.pending,
    this.errorMessage,
    List<MangaTextRegion>? regions,
    this.originalFile = '',
    this.cleanedFile = '',
    this.renderedFile = '',
  }) : regions = List<MangaTextRegion>.from(regions ?? const [], growable: true);

  bool get isDone =>
      status == MangaPageStatus.done && renderedFile.isNotEmpty;

  factory MangaPageStateRecord.fromJson(Map<String, dynamic> json) {
    final rawRegions = (json['regions'] as List?)
            ?.whereType<Map>()
            .map(
              (r) => MangaTextRegion.fromJson(
                Map<String, dynamic>.from(r),
                0,
              ),
            )
            .toList() ??
        <MangaTextRegion>[];
    return MangaPageStateRecord(
      pageIndex: (json['pageIndex'] as num?)?.toInt() ?? 0,
      filename: json['filename']?.toString() ?? 'page.png',
      width: (json['width'] as num?)?.toInt() ?? 0,
      height: (json['height'] as num?)?.toInt() ?? 0,
      status: json['status']?.toString() ?? MangaPageStatus.pending,
      errorMessage: json['errorMessage']?.toString(),
      regions: List<MangaTextRegion>.from(rawRegions, growable: true),
      originalFile: json['originalFile']?.toString() ?? '',
      cleanedFile: json['cleanedFile']?.toString() ?? '',
      renderedFile: json['renderedFile']?.toString() ?? '',
    );
  }

  Map<String, dynamic> toJson() => {
        'pageIndex': pageIndex,
        'filename': filename,
        'width': width,
        'height': height,
        'status': status,
        if (errorMessage != null && errorMessage!.isNotEmpty)
          'errorMessage': errorMessage,
        'regions': regions.map((r) => r.toJson()).toList(),
        'originalFile': originalFile,
        if (cleanedFile.isNotEmpty) 'cleanedFile': cleanedFile,
        if (renderedFile.isNotEmpty) 'renderedFile': renderedFile,
      };
}

/// Persisted chapter checkpoint saved in `manga_memory/<chapter_id>.json`.
class MangaCheckpoint {
  final String chapterId;
  final String sourceFilename;
  final int totalPages;
  int completedPages;
  final List<MangaPageStateRecord> pageStates;
  final String sourceLanguage;
  final String targetLanguage;
  final String readingDirection;
  final String provider;
  final String modelId;
  String status;
  String lastError;
  DateTime updatedAt;

  MangaCheckpoint({
    required this.chapterId,
    required this.sourceFilename,
    required this.totalPages,
    required this.completedPages,
    required List<MangaPageStateRecord> pageStates,
    this.sourceLanguage = 'Auto Detect',
    this.targetLanguage = 'Persian',
    this.readingDirection = 'mangaRtl',
    this.provider = 'gemini',
    this.modelId = '',
    this.status = MangaCheckpointStatus.inProgress,
    this.lastError = '',
    DateTime? updatedAt,
  })  : pageStates =
            List<MangaPageStateRecord>.from(pageStates, growable: true),
        updatedAt = updatedAt ?? DateTime.now();

  void recountCompleted() {
    int count = 0;
    for (final p in pageStates) {
      if (p.status == MangaPageStatus.done) count++;
    }
    completedPages = count;
  }

  double get progress =>
      totalPages <= 0 ? 0.0 : (completedPages / totalPages).clamp(0.0, 1.0);

  bool get isResumable =>
      status != MangaCheckpointStatus.completed &&
      totalPages > 0 &&
      completedPages < totalPages;

  factory MangaCheckpoint.fromJson(Map<String, dynamic> json) {
    final rawStates = (json['pageStates'] as List?)
            ?.whereType<Map>()
            .map(
              (s) => MangaPageStateRecord.fromJson(
                Map<String, dynamic>.from(s),
              ),
            )
            .toList() ??
        <MangaPageStateRecord>[];
    final cp = MangaCheckpoint(
      chapterId: json['chapterId']?.toString() ?? '',
      sourceFilename: json['sourceFilename']?.toString() ?? 'manga_chapter',
      totalPages: (json['totalPages'] as num?)?.toInt() ?? rawStates.length,
      completedPages: (json['completedPages'] as num?)?.toInt() ?? 0,
      pageStates: rawStates,
      sourceLanguage: json['sourceLanguage']?.toString() ?? 'Auto Detect',
      targetLanguage: json['targetLanguage']?.toString() ?? 'Persian',
      readingDirection: json['readingDirection']?.toString() ?? 'mangaRtl',
      provider: json['provider']?.toString() ?? 'gemini',
      modelId: json['modelId']?.toString() ?? '',
      status: json['status']?.toString() ?? MangaCheckpointStatus.inProgress,
      lastError: json['lastError']?.toString() ?? '',
      updatedAt: DateTime.tryParse(json['updatedAt']?.toString() ?? '') ??
          DateTime.now(),
    );
    cp.recountCompleted();
    return cp;
  }

  Map<String, dynamic> toJson() => {
        'chapterId': chapterId,
        'sourceFilename': sourceFilename,
        'totalPages': totalPages,
        'completedPages': completedPages,
        'pageStates': pageStates.map((s) => s.toJson()).toList(),
        'sourceLanguage': sourceLanguage,
        'targetLanguage': targetLanguage,
        'readingDirection': readingDirection,
        'provider': provider,
        'modelId': modelId,
        'status': status,
        'lastError': lastError,
        'updatedAt': updatedAt.toIso8601String(),
      };
}

/// Manages page-level checkpoints under
/// `<ApplicationDocumentsDirectory>/manga_memory/<chapter_id>.json` and page artifacts
/// under `manga_memory/<chapter_id>/page_<index>.png`.
class MangaMemoryService {
  final Future<Directory> Function()? _directoryProvider;
  Future<void> _ioQueue = Future<void>.value();

  MangaMemoryService({Future<Directory> Function()? directoryProvider})
      : _directoryProvider = directoryProvider;

  Future<Directory> _ensureMemoryDir() async {
    final base = _directoryProvider != null
        ? await _directoryProvider()
        : await getApplicationDocumentsDirectory();
    final dir = Directory('${base.path}/manga_memory');
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  Future<Directory> _ensureChapterDir(String chapterId) async {
    final memDir = await _ensureMemoryDir();
    final chapDir = Directory('${memDir.path}/$chapterId');
    if (!await chapDir.exists()) {
      await chapDir.create(recursive: true);
    }
    return chapDir;
  }

  Future<T> _enqueueIo<T>(Future<T> Function() action) {
    final completer = _ioQueue.then((_) => action());
    _ioQueue = completer.then((_) {}, onError: (_) {});
    return completer;
  }

  static String buildChapterId(String filename, int totalPages) {
    final stem = filename
        .replaceAll(RegExp(r'[^a-zA-Z0-9\u0600-\u06FF._-]+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    final clipped = stem.length > 40 ? stem.substring(0, 40) : stem;
    final ms = DateTime.now().millisecondsSinceEpoch;
    return '${clipped.isEmpty ? 'manga' : clipped}_${totalPages}_$ms';
  }

  /// Writes all original chapter page bytes into `manga_memory/<chapterId>/` once
  /// when translation starts so pending pages can resume across restarts without re-importing.
  Future<List<MangaPageStateRecord>> initializeChapterAssets(
    String chapterId,
    List<MangaPageItem> pages,
  ) {
    return _enqueueIo(() async {
      final chapDir = await _ensureChapterDir(chapterId);
      final records = <MangaPageStateRecord>[];
      for (int i = 0; i < pages.length; i++) {
        final p = pages[i];
        final origName = 'orig_$i.bin';
        await File('${chapDir.path}/$origName')
            .writeAsBytes(p.originalBytes, flush: true);

        var cleanedName = '';
        if (p.cleanedBytes != null && p.cleanedBytes!.isNotEmpty) {
          cleanedName = 'cleaned_$i.bin';
          await File('${chapDir.path}/$cleanedName')
              .writeAsBytes(p.cleanedBytes!, flush: true);
        }

        var renderedName = '';
        if (p.renderedBytes != null && p.renderedBytes!.isNotEmpty) {
          renderedName = 'page_$i.png';
          await File('${chapDir.path}/$renderedName')
              .writeAsBytes(p.renderedBytes!, flush: true);
        }

        records.add(
          MangaPageStateRecord(
            pageIndex: p.pageIndex,
            filename: p.filename,
            width: p.width,
            height: p.height,
            status: p.status,
            errorMessage: p.errorMessage,
            regions: List<MangaTextRegion>.from(p.regions, growable: true),
            originalFile: origName,
            cleanedFile: cleanedName,
            renderedFile: renderedName,
          ),
        );
      }
      return records;
    });
  }

  /// Persists completed page bytes (`page_<index>.png` + `cleaned_<index>.bin`)
  /// and returns updated file names for the checkpoint record.
  Future<void> saveCompletedPageAndCheckpoint({
    required MangaCheckpoint checkpoint,
    required MangaPageItem page,
  }) {
    return _enqueueIo(() async {
      final chapDir = await _ensureChapterDir(checkpoint.chapterId);
      final idx = page.pageIndex;
      final recIdx = checkpoint.pageStates
          .indexWhere((s) => s.pageIndex == page.pageIndex);

      var cleanedName = '';
      if (page.cleanedBytes != null && page.cleanedBytes!.isNotEmpty) {
        cleanedName = 'cleaned_$idx.bin';
        await File('${chapDir.path}/$cleanedName')
            .writeAsBytes(page.cleanedBytes!, flush: true);
      }

      var renderedName = '';
      if (page.renderedBytes != null && page.renderedBytes!.isNotEmpty) {
        renderedName = 'page_$idx.png';
        await File('${chapDir.path}/$renderedName')
            .writeAsBytes(page.renderedBytes!, flush: true);
      }

      final updatedRecord = MangaPageStateRecord(
        pageIndex: page.pageIndex,
        filename: page.filename,
        width: page.width,
        height: page.height,
        status: page.status,
        errorMessage: page.errorMessage,
        regions: List<MangaTextRegion>.from(page.regions, growable: true),
        originalFile: recIdx >= 0
            ? checkpoint.pageStates[recIdx].originalFile
            : 'orig_$idx.bin',
        cleanedFile: cleanedName,
        renderedFile: renderedName,
      );

      if (recIdx >= 0) {
        checkpoint.pageStates[recIdx] = updatedRecord;
      } else {
        checkpoint.pageStates.add(updatedRecord);
      }

      await _writeCheckpointLocked(checkpoint);
    });
  }

  Future<void> saveCheckpoint(MangaCheckpoint checkpoint) {
    return _enqueueIo(() => _writeCheckpointLocked(checkpoint));
  }

  Future<void> _writeCheckpointLocked(MangaCheckpoint checkpoint) async {
    checkpoint.recountCompleted();
    checkpoint.updatedAt = DateTime.now();
    final dir = await _ensureMemoryDir();
    final targetFile = File('${dir.path}/${checkpoint.chapterId}.json');
    final tmpFile = File('${dir.path}/${checkpoint.chapterId}.json.tmp');
    await tmpFile.writeAsString(jsonEncode(checkpoint.toJson()), flush: true);
    await tmpFile.rename(targetFile.path);
  }

  Future<MangaCheckpoint?> loadCheckpoint(String chapterId) async {
    final dir = await _ensureMemoryDir();
    final file = File('${dir.path}/$chapterId.json');
    if (!await file.exists()) return null;
    try {
      final raw = await file.readAsString();
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        return MangaCheckpoint.fromJson(Map<String, dynamic>.from(decoded));
      }
    } catch (e) {
      debugPrint('[MangaMemory] Failed to parse checkpoint $chapterId: $e');
    }
    return null;
  }

  /// Reconstructs growable [MangaPageItem]s from disk, loading already-translated
  /// `page_<index>.png` and `cleaned_<index>.bin` bytes so completed pages are skipped.
  Future<List<MangaPageItem>> loadCheckpointPages(
    MangaCheckpoint checkpoint,
  ) async {
    final chapDir = await _ensureChapterDir(checkpoint.chapterId);
    final pages = <MangaPageItem>[];
    final sortedStates =
        List<MangaPageStateRecord>.from(checkpoint.pageStates, growable: true)
          ..sort((a, b) => a.pageIndex.compareTo(b.pageIndex));

    for (final rec in sortedStates) {
      Uint8List origBytes = Uint8List(0);
      if (rec.originalFile.isNotEmpty) {
        final origF = File('${chapDir.path}/${rec.originalFile}');
        if (await origF.exists()) {
          origBytes = Uint8List.fromList(await origF.readAsBytes());
        }
      }

      Uint8List? cleanedBytes;
      if (rec.cleanedFile.isNotEmpty) {
        final cleanF = File('${chapDir.path}/${rec.cleanedFile}');
        if (await cleanF.exists()) {
          cleanedBytes = Uint8List.fromList(await cleanF.readAsBytes());
        }
      }

      Uint8List? renderedBytes;
      if (rec.renderedFile.isNotEmpty) {
        final rendF = File('${chapDir.path}/${rec.renderedFile}');
        if (await rendF.exists()) {
          renderedBytes = Uint8List.fromList(await rendF.readAsBytes());
        }
      }

      pages.add(
        MangaPageItem(
          pageIndex: rec.pageIndex,
          filename: rec.filename,
          originalBytes: origBytes,
          width: rec.width,
          height: rec.height,
          cleanedBytes: cleanedBytes,
          renderedBytes: renderedBytes,
          regions: List<MangaTextRegion>.from(rec.regions, growable: true),
          status: (rec.status == MangaPageStatus.done && renderedBytes != null)
              ? MangaPageStatus.done
              : MangaPageStatus.pending,
          errorMessage: rec.errorMessage,
        ),
      );
    }
    return pages;
  }

  Future<List<MangaCheckpoint>> listCheckpoints({
    bool resumableOnly = true,
  }) async {
    final dir = await _ensureMemoryDir();
    final list = <MangaCheckpoint>[];
    final entities = await dir.list().toList();
    for (final entity in entities) {
      if (entity is! File) continue;
      if (!entity.path.endsWith('.json')) continue;
      try {
        final raw = await entity.readAsString();
        final decoded = jsonDecode(raw);
        if (decoded is Map) {
          final cp =
              MangaCheckpoint.fromJson(Map<String, dynamic>.from(decoded));
          if (!resumableOnly || cp.isResumable) {
            list.add(cp);
          }
        }
      } catch (e) {
        debugPrint('[MangaMemory] Skipping corrupt checkpoint ${entity.path}: $e');
      }
    }
    list.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    return list;
  }

  Future<void> deleteCheckpoint(String chapterId) {
    return _enqueueIo(() async {
      final dir = await _ensureMemoryDir();
      final jsonFile = File('${dir.path}/$chapterId.json');
      if (await jsonFile.exists()) await jsonFile.delete();
      final tmpFile = File('${dir.path}/$chapterId.json.tmp');
      if (await tmpFile.exists()) await tmpFile.delete();
      final chapDir = Directory('${dir.path}/$chapterId');
      if (await chapDir.exists()) {
        await chapDir.delete(recursive: true);
      }
    });
  }
}
