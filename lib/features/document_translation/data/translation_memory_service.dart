import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import '../../document_import/domain/entities/book_front_matter.dart';
import '../../document_import/domain/entities/document_element.dart';

/// Persisted metadata for reconstructing a single translated text block or subtitle cue on resume.
class CheckpointBlockMeta {
  final int pageNumber;
  final String labelName;
  final double fontSize;
  final String fontWeight;
  final String fontStyle;
  final String fontFamily;
  final int? srtIndex;
  final String srtIdentifier;
  final String srtTimecode;

  const CheckpointBlockMeta({
    this.pageNumber = 1,
    this.labelName = 'text',
    this.fontSize = 11.0,
    this.fontWeight = 'normal',
    this.fontStyle = 'normal',
    this.fontFamily = 'serif',
    this.srtIndex,
    this.srtIdentifier = '',
    this.srtTimecode = '',
  });

  factory CheckpointBlockMeta.fromJson(Map<String, dynamic> json) {
    return CheckpointBlockMeta(
      pageNumber: (json['pageNumber'] as num?)?.toInt() ?? 1,
      labelName: json['labelName']?.toString() ?? 'text',
      fontSize: (json['fontSize'] as num?)?.toDouble() ?? 11.0,
      fontWeight: json['fontWeight']?.toString() ?? 'normal',
      fontStyle: json['fontStyle']?.toString() ?? 'normal',
      fontFamily: json['fontFamily']?.toString() ?? 'serif',
      srtIndex: (json['srtIndex'] as num?)?.toInt(),
      srtIdentifier: json['srtIdentifier']?.toString() ?? '',
      srtTimecode: json['srtTimecode']?.toString() ?? '',
    );
  }

  Map<String, dynamic> toJson() => {
        'pageNumber': pageNumber,
        'labelName': labelName,
        'fontSize': fontSize,
        'fontWeight': fontWeight,
        'fontStyle': fontStyle,
        'fontFamily': fontFamily,
        if (srtIndex != null) 'srtIndex': srtIndex,
        if (srtIdentifier.isNotEmpty) 'srtIdentifier': srtIdentifier,
        if (srtTimecode.isNotEmpty) 'srtTimecode': srtTimecode,
      };
}

/// Persisted metadata for an extracted cover or inline plate image cached on disk.
class CheckpointImageRef {
  final String assetFile;
  final bool isCover;
  final int afterBlockIndex;
  final String mimeType;
  final String name;
  final int width;
  final int height;
  final String id;
  final int pageIndex;
  final String caption;
  final String tempFilePath;

  const CheckpointImageRef({
    required this.assetFile,
    required this.isCover,
    required this.afterBlockIndex,
    required this.mimeType,
    required this.name,
    this.width = 0,
    this.height = 0,
    this.id = '',
    this.pageIndex = -1,
    this.caption = '',
    this.tempFilePath = '',
  });

  factory CheckpointImageRef.fromJson(Map<String, dynamic> json) {
    return CheckpointImageRef(
      assetFile: json['assetFile']?.toString() ?? '',
      isCover: json['isCover'] == true,
      afterBlockIndex: (json['afterBlockIndex'] as num?)?.toInt() ?? -1,
      mimeType: json['mimeType']?.toString() ?? 'image/jpeg',
      name: json['name']?.toString() ?? '',
      width: (json['width'] as num?)?.toInt() ?? 0,
      height: (json['height'] as num?)?.toInt() ?? 0,
      id: json['id']?.toString() ?? '',
      pageIndex: (json['pageIndex'] as num?)?.toInt() ?? -1,
      caption: json['caption']?.toString() ?? '',
      tempFilePath: json['tempFilePath']?.toString() ?? '',
    );
  }

  Map<String, dynamic> toJson() => {
        'assetFile': assetFile,
        'isCover': isCover,
        'afterBlockIndex': afterBlockIndex,
        'mimeType': mimeType,
        'name': name,
        'width': width,
        'height': height,
        if (id.isNotEmpty) 'id': id,
        if (pageIndex >= 0) 'pageIndex': pageIndex,
        if (caption.isNotEmpty) 'caption': caption,
        if (tempFilePath.isNotEmpty) 'tempFilePath': tempFilePath,
      };
}

class TranslationCheckpointStatus {
  TranslationCheckpointStatus._();

  static const String inProgress = 'in_progress';
  static const String pausedQuota = 'paused_quota';
  static const String paused = 'paused';
  static const String error = 'error';
  static const String completed = 'completed';
}

/// Persistent JSON checkpoint for resilient document/subtitle translation across
/// app restarts and daily API quota limits.
class TranslationCheckpoint {
  final String jobId;
  final String sourceFilename;
  final String sourceFormat;
  String title;
  final String author;
  final int totalBlocks;
  int completedBlocks;
  final List<String> sourceBlocks;
  final List<String> translatedBlocks;
  final List<CheckpointBlockMeta> blockMeta;
  final List<CheckpointImageRef> imageRefs;
  final int rangeStart;
  final int rangeEnd;
  final int totalOriginalPages;
  final String engineMode;
  final String providerName;
  final String modelId;
  final String sourceLang;
  final String targetLang;
  String status;
  String lastError;
  DateTime updatedAt;
  BookFrontMatter? frontMatter;

  TranslationCheckpoint({
    required this.jobId,
    required this.sourceFilename,
    this.sourceFormat = 'pdf',
    this.title = '',
    this.author = '',
    required this.totalBlocks,
    required this.completedBlocks,
    required List<String> sourceBlocks,
    required List<String> translatedBlocks,
    List<CheckpointBlockMeta> blockMeta = const <CheckpointBlockMeta>[],
    List<CheckpointImageRef> imageRefs = const <CheckpointImageRef>[],
    this.rangeStart = 1,
    this.rangeEnd = 1,
    this.totalOriginalPages = 1,
    this.engineMode = 'aiApi',
    this.providerName = 'openrouter',
    this.modelId = '',
    this.sourceLang = 'auto',
    this.targetLang = 'fa',
    this.status = TranslationCheckpointStatus.inProgress,
    this.lastError = '',
    DateTime? updatedAt,
    this.frontMatter,
  })  : sourceBlocks = List<String>.from(sourceBlocks, growable: true),
        translatedBlocks = List<String>.from(
          _normalizeTranslatedLength(translatedBlocks, sourceBlocks.length),
          growable: true,
        ),
        blockMeta = List<CheckpointBlockMeta>.from(blockMeta, growable: true),
        imageRefs = List<CheckpointImageRef>.from(imageRefs, growable: true),
        updatedAt = updatedAt ?? DateTime.now();

  static List<String> _normalizeTranslatedLength(List<String> raw, int targetLen) {
    final out = List<String>.filled(targetLen, '', growable: true);
    for (int i = 0; i < targetLen && i < raw.length; i++) {
      out[i] = raw[i];
    }
    return out;
  }

  void recountCompleted() {
    int count = 0;
    for (final s in translatedBlocks) {
      if (s.trim().isNotEmpty) count++;
    }
    completedBlocks = count;
  }

  double get progress =>
      totalBlocks <= 0 ? 0.0 : (completedBlocks / totalBlocks).clamp(0.0, 1.0);

  bool get isResumable =>
      status != TranslationCheckpointStatus.completed &&
      totalBlocks > 0 &&
      completedBlocks < totalBlocks;

  factory TranslationCheckpoint.fromJson(Map<String, dynamic> json) {
    final rawSrc = (json['sourceBlocks'] as List?)
            ?.map((e) => e?.toString() ?? '')
            .toList() ??
        <String>[];
    final rawTrans = (json['translatedBlocks'] as List?)
            ?.map((e) => e?.toString() ?? '')
            .toList() ??
        <String>[];
    final rawMeta = (json['blockMeta'] as List?)
            ?.whereType<Map>()
            .map((e) => CheckpointBlockMeta.fromJson(Map<String, dynamic>.from(e)))
            .toList() ??
        <CheckpointBlockMeta>[];
    final rawImgs = (json['imageRefs'] as List?)
            ?.whereType<Map>()
            .map((e) => CheckpointImageRef.fromJson(Map<String, dynamic>.from(e)))
            .toList() ??
        <CheckpointImageRef>[];

    final rawFrontMatter = json['frontMatter'];
    final parsedFrontMatter = rawFrontMatter is Map
        ? BookFrontMatter.fromJson(
            Map<String, dynamic>.from(rawFrontMatter),
            targetLanguage: json['targetLang']?.toString() ?? 'fa',
          )
        : null;

    final cp = TranslationCheckpoint(
      jobId: json['jobId']?.toString() ?? '',
      sourceFilename: json['sourceFilename']?.toString() ?? 'document',
      sourceFormat: json['sourceFormat']?.toString() ?? 'pdf',
      title: json['title']?.toString() ?? '',
      author: json['author']?.toString() ?? '',
      totalBlocks: (json['totalBlocks'] as num?)?.toInt() ?? rawSrc.length,
      completedBlocks: (json['completedBlocks'] as num?)?.toInt() ?? 0,
      sourceBlocks: List<String>.from(rawSrc, growable: true),
      translatedBlocks: List<String>.from(rawTrans, growable: true),
      blockMeta: rawMeta,
      imageRefs: rawImgs,
      rangeStart: (json['rangeStart'] as num?)?.toInt() ?? 1,
      rangeEnd: (json['rangeEnd'] as num?)?.toInt() ?? 1,
      totalOriginalPages: (json['totalOriginalPages'] as num?)?.toInt() ?? 1,
      engineMode: json['engineMode']?.toString() ?? 'aiApi',
      providerName: json['providerName']?.toString() ?? 'openrouter',
      modelId: json['modelId']?.toString() ?? '',
      sourceLang: json['sourceLang']?.toString() ?? 'auto',
      targetLang: json['targetLang']?.toString() ?? 'fa',
      status:
          json['status']?.toString() ?? TranslationCheckpointStatus.inProgress,
      lastError: json['lastError']?.toString() ?? '',
      updatedAt: DateTime.tryParse(json['updatedAt']?.toString() ?? '') ??
          DateTime.now(),
      frontMatter: parsedFrontMatter,
    );
    cp.recountCompleted();
    return cp;
  }

  Map<String, dynamic> toJson() => {
        'jobId': jobId,
        'sourceFilename': sourceFilename,
        'sourceFormat': sourceFormat,
        'title': title,
        'author': author,
        'totalBlocks': totalBlocks,
        'completedBlocks': completedBlocks,
        'sourceBlocks': sourceBlocks,
        'translatedBlocks': translatedBlocks,
        'blockMeta': blockMeta.map((m) => m.toJson()).toList(),
        'imageRefs': imageRefs.map((r) => r.toJson()).toList(),
        'rangeStart': rangeStart,
        'rangeEnd': rangeEnd,
        'totalOriginalPages': totalOriginalPages,
        'engineMode': engineMode,
        'providerName': providerName,
        'modelId': modelId,
        'sourceLang': sourceLang,
        'targetLang': targetLang,
        'status': status,
        'lastError': lastError,
        'updatedAt': updatedAt.toIso8601String(),
        if (frontMatter != null) 'frontMatter': frontMatter!.toJson(),
      };
}

/// Manages JSON checkpoints under `<ApplicationDocumentsDirectory>/translation_memory/<job_id>.json`.
class TranslationMemoryService {
  final Future<Directory> Function()? _directoryProvider;
  Future<void> _ioQueue = Future<void>.value();

  TranslationMemoryService({Future<Directory> Function()? directoryProvider})
      : _directoryProvider = directoryProvider;

  Future<Directory> _ensureMemoryDir() async {
    final base = _directoryProvider != null
        ? await _directoryProvider()
        : await getApplicationDocumentsDirectory();
    final dir = Directory('${base.path}/translation_memory');
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  Future<T> _enqueueIo<T>(Future<T> Function() action) {
    final completer = _ioQueue.then((_) => action());
    _ioQueue = completer.then((_) {}, onError: (_) {});
    return completer;
  }

  static String buildJobId(String filename, int totalBlocks) {
    final stem = filename
        .replaceAll(RegExp(r'[^a-zA-Z0-9\u0600-\u06FF._-]+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    final clipped = stem.length > 40 ? stem.substring(0, 40) : stem;
    final ms = DateTime.now().millisecondsSinceEpoch;
    return '${clipped.isEmpty ? 'job' : clipped}_${totalBlocks}_$ms';
  }

  /// Stores extracted cover & inline plate images into `<jobId>_assets/` so resumed exports keep artwork.
  Future<List<CheckpointImageRef>> saveExtractedImages(
    String jobId,
    List<ExtractedImage> images,
  ) {
    return _enqueueIo(() async {
      if (images.isEmpty) return <CheckpointImageRef>[];
      final dir = await _ensureMemoryDir();
      final assetsDir = Directory('${dir.path}/${jobId}_assets');
      if (!await assetsDir.exists()) {
        await assetsDir.create(recursive: true);
      }

      const maxTotalAssetBytes = 64 * 1024 * 1024;
      int runningBytes = 0;
      final refs = <CheckpointImageRef>[];
      for (int i = 0; i < images.length; i++) {
        final im = images[i];
        if (im.bytes.isEmpty) continue;
        runningBytes += im.bytes.length;
        if (runningBytes > maxTotalAssetBytes) break;

        final fileName = 'img_${i.toString().padLeft(3, '0')}.bin';
        final outFile = File('${assetsDir.path}/$fileName');
        await outFile.writeAsBytes(im.bytes, flush: true);
        final resolvedId = im.resolvedId(i);
        final tempPath = im.tempFilePath.isNotEmpty
            ? im.tempFilePath
            : ExtractedImage.writeTempImageAsset(
                im.bytes,
                id: resolvedId,
                mimeType: im.mimeType,
                namespace: jobId,
              );
        refs.add(
          CheckpointImageRef(
            assetFile: fileName,
            isCover: im.isCover,
            afterBlockIndex: im.afterBlockIndex,
            mimeType: im.mimeType,
            name: im.name,
            width: im.width,
            height: im.height,
            id: resolvedId,
            pageIndex: im.pageIndex,
            caption: im.caption,
            tempFilePath: tempPath,
          ),
        );
      }
      return refs;
    });
  }

  Future<List<ExtractedImage>> loadExtractedImages(
    String jobId,
    List<CheckpointImageRef> refs,
  ) async {
    if (refs.isEmpty) return <ExtractedImage>[];
    final dir = await _ensureMemoryDir();
    final assetsDir = Directory('${dir.path}/${jobId}_assets');
    if (!await assetsDir.exists()) return <ExtractedImage>[];

    final out = <ExtractedImage>[];
    for (int i = 0; i < refs.length; i++) {
      final ref = refs[i];
      if (ref.assetFile.isEmpty) continue;
      final f = File('${assetsDir.path}/${ref.assetFile}');
      if (!await f.exists()) continue;
      final bytes = await f.readAsBytes();
      if (bytes.isEmpty) continue;
      final resolvedId = ref.id.isNotEmpty ? ref.id : 'IMG_$i';
      out.add(
        ExtractedImage(
          bytes: Uint8List.fromList(bytes),
          isCover: ref.isCover,
          afterBlockIndex: ref.afterBlockIndex,
          mimeType: ref.mimeType,
          name: ref.name,
          width: ref.width,
          height: ref.height,
          id: resolvedId,
          pageIndex: ref.pageIndex,
          caption: ref.caption,
          tempFilePath: ref.tempFilePath,
        ),
      );
    }
    return out;
  }

  /// Atomically writes [checkpoint] to `<job_id>.json`.
  Future<void> saveCheckpoint(TranslationCheckpoint checkpoint) {
    return _enqueueIo(() async {
      checkpoint.recountCompleted();
      checkpoint.updatedAt = DateTime.now();
      final dir = await _ensureMemoryDir();
      final targetFile = File('${dir.path}/${checkpoint.jobId}.json');
      final tmpFile = File('${dir.path}/${checkpoint.jobId}.json.tmp');
      final encoded = jsonEncode(checkpoint.toJson());
      await tmpFile.writeAsString(encoded, flush: true);
      await tmpFile.rename(targetFile.path);
    });
  }

  Future<TranslationCheckpoint?> loadCheckpoint(String jobId) async {
    final dir = await _ensureMemoryDir();
    final file = File('${dir.path}/$jobId.json');
    if (!await file.exists()) return null;
    try {
      final raw = await file.readAsString();
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        return TranslationCheckpoint.fromJson(Map<String, dynamic>.from(decoded));
      }
    } catch (e) {
      debugPrint('[TranslationMemory] Failed to parse checkpoint $jobId: $e');
    }
    return null;
  }

  /// Lists checkpoints sorted newest-first. When [resumableOnly] is true,
  /// filters out completed jobs so the Docs tab shows only resumable work.
  Future<List<TranslationCheckpoint>> listCheckpoints({
    bool resumableOnly = true,
  }) async {
    final dir = await _ensureMemoryDir();
    final list = <TranslationCheckpoint>[];
    final entities = await dir.list().toList();
    for (final entity in entities) {
      if (entity is! File) continue;
      if (!entity.path.endsWith('.json')) continue;
      try {
        final raw = await entity.readAsString();
        final decoded = jsonDecode(raw);
        if (decoded is Map) {
          final cp = TranslationCheckpoint.fromJson(
            Map<String, dynamic>.from(decoded),
          );
          if (!resumableOnly || cp.isResumable) {
            list.add(cp);
          }
        }
      } catch (e) {
        debugPrint('[TranslationMemory] Skipping corrupt checkpoint ${entity.path}: $e');
      }
    }
    list.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    return list;
  }

  Future<void> deleteCheckpoint(String jobId) {
    return _enqueueIo(() async {
      final dir = await _ensureMemoryDir();
      final file = File('${dir.path}/$jobId.json');
      if (await file.exists()) {
        await file.delete();
      }
      final tmp = File('${dir.path}/$jobId.json.tmp');
      if (await tmp.exists()) {
        await tmp.delete();
      }
      final assetsDir = Directory('${dir.path}/${jobId}_assets');
      if (await assetsDir.exists()) {
        await assetsDir.delete(recursive: true);
      }
    });
  }
}
