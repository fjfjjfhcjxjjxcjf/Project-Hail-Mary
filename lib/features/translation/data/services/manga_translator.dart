import 'dart:io';
import 'dart:math' as math;

import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

import 'image_editor.dart';
import '../../../document_import/domain/services/manga_region_classifier.dart';
import '../../../document_import/domain/services/google_vision_ocr_engine.dart';
import '../../../document_import/domain/services/hybrid_ocr_engine.dart';
import '../../../../core/debug/debug_log.dart';

/// Complete manga/comic translation pipeline (spec §3, Volume I).
class MangaTranslator {
  /// On-device recognizers — one per ML Kit script (free, like Google Lens
  /// offline). Covers Latin, Chinese, Devanagari, Japanese, Korean.
  static final Map<TextRecognitionScript, TextRecognizer> _recognizers = {};
  static bool _initialized = false;

  /// Hybrid OCR: Google Vision (cloud) when an API key is set, otherwise
  /// the 5-script on-device ML Kit engines (always free, no key needed).
  static HybridOcrEngine? _hybridOcr;

  static HybridOcrEngine get _ocr =>
      _hybridOcr ??= HybridOcrEngine(onDeviceOcr: _detectWithMlKit);

  static Future<void> _ensureInitialized() async {
    if (_initialized) return;
    try {
      for (final script in TextRecognitionScript.values) {
        _recognizers[script] = TextRecognizer(script: script);
      }
      _initialized = true;
    } catch (e) {
      throw Exception('ML Kit text recognition not available: $e');
    }
  }

  /// On-device detection: run ALL free ML Kit scripts in parallel
  /// (latin, chinese, devanagiri, japanese, korean) and deduplicate
  /// overlapping blocks — mirrors Google Lens offline coverage.
  static Future<List<Map<String, dynamic>>> _detectWithMlKit(
    String imagePath,
  ) async {
    final inputImage = InputImage.fromFilePath(imagePath);

    final results = await Future.wait([
      for (final recognizer in _recognizers.values)
        recognizer.processImage(inputImage),
    ]);

    final seen = <String>{};
    final regions = <Map<String, dynamic>>[];
    for (final recognized in results) {
      for (final block in recognized.blocks) {
        final rect = block.boundingBox;
        if (rect.width < 10 || rect.height < 10) continue;
        final key =
            '${rect.left ~/ 20}_${rect.top ~/ 20}_${rect.width ~/ 40}_${rect.height ~/ 40}';
        if (seen.contains(key)) continue;
        seen.add(key);

        final text = block.text.trim();
        // Estimate dominant font size from the median line height.
        final lineHeights = block.lines
            .map((l) => l.boundingBox.height)
            .where((h) => h > 0)
            .toList();
        final estSize = lineHeights.isEmpty
            ? rect.height.toDouble()
            : lineHeights[lineHeights.length ~/ 2].toDouble();

        // Direction: taller-than-wide block with CJK → vertical (tategaki);
        // Arabic/Hebrew script → rtl; otherwise horizontal.
        final isCjk = text.runes.any(
          (r) =>
              (r >= 0x3040 && r <= 0x30FF) ||
              (r >= 0x4E00 && r <= 0x9FFF) ||
              (r >= 0xAC00 && r <= 0xD7AF),
        );
        final hasRtlScript = text.runes.any(
          (r) =>
              (r >= 0x0590 && r <= 0x05FF) || // Hebrew
              (r >= 0x0600 && r <= 0x06FF),
        ); // Arabic/Persian
        final direction = (isCjk && rect.height > rect.width * 1.4)
            ? 'vertical'
            : (hasRtlScript ? 'rtl' : 'horizontal');

        regions.add({
          'text': text,
          'box': [rect.left, rect.top, rect.width, rect.height],
          'direction': direction,
          'fontSize': estSize,
        });
      }
    }
    return regions;
  }

  static Future<MangaPageAnalysis> analyzePage(String imagePath) async {
    try {
      await _ensureInitialized();

      final file = File(imagePath);
      if (!await file.exists()) {
        return const MangaPageAnalysis(
          imagePath: '',
          regions: [],
          originalTexts: [],
          totalRegions: 0,
        );
      }

      // Google Lens-style hybrid detection: Vision cloud OCR first,
      // ML Kit (latin + japanese) as offline fallback.
      final detected = await _ocr.detectRegions(imagePath);

      final regions = <TextRegion>[];
      final originalTexts = <String>[];

      for (final region in detected) {
        final text = (region['text'] as String? ?? '').trim();
        if (text.isEmpty) continue;

        final box = region['box'] as List<dynamic>;
        final left = (box[0] as num).toDouble();
        final top = (box[1] as num).toDouble();
        final width = (box[2] as num).toDouble();
        final height = (box[3] as num).toDouble();
        if (width < 10 || height < 10) continue;

        final kind = classifyMangaRegion(
          text: text,
          left: left,
          top: top,
          right: left + width,
          bottom: top + height,
        );

        // Direction + font size come from the OCR backend when available
        // (ML Kit: per-block line heights + script detection).
        final direction = (region['direction'] as String?) ?? 'horizontal';
        final estSize = (region['fontSize'] as num?)?.toDouble() ?? 0;

        regions.add(
          TextRegion(
            left: left.round(),
            top: top.round(),
            right: (left + width).round(),
            bottom: (top + height).round(),
            detectedText: text,
            regionType: mangaRegionKindLabel(kind),
            direction: direction,
            estimatedFontSize: estSize,
          ),
        );

        originalTexts.add(text);
      }

      dlog('MANGA', 'analyzePage: ${regions.length} regions (hybrid OCR)');
      return MangaPageAnalysis(
        imagePath: imagePath,
        regions: regions,
        originalTexts: originalTexts,
        totalRegions: regions.length,
      );
    } catch (e) {
      dlog('MANGA', 'analyzePage error: $e');
      return MangaPageAnalysis(
        imagePath: imagePath,
        regions: const [],
        originalTexts: const [],
        totalRegions: 0,
      );
    }
  }

  static Future<void> cleanPage({
    required String imagePath,
    required List<TextRegion> regions,
    required String outputPath,
  }) async {
    await ImageEditor.cleanImage(
      imagePath: imagePath,
      textRegions: regions,
      outputPath: outputPath,
    );
  }

  static Future<void> replaceText({
    required String imagePath,
    required List<TextRegion> regions,
    required List<String> translatedTexts,
    required String outputPath,
    bool keepSfx = false,
  }) async {
    await ImageEditor.replaceTextInImage(
      imagePath: imagePath,
      textRegions: regions,
      translatedTexts: translatedTexts,
      outputPath: outputPath,
      keepSfx: keepSfx,
    );
  }

  static Future<MangaChapterResult> processChapter({
    required List<String> pagePaths,
    required Future<List<String>> Function(List<String> originalTexts)
    translator,
    void Function(int current, int total, String status)? onProgress,
    bool keepSfx = false,
  }) async {
    final processedPages = <String>[];
    final allOriginalTexts = <String>[];
    final allTranslatedTexts = <String>[];

    onProgress?.call(0, pagePaths.length, 'Analyzing pages...');
    final analyses = <MangaPageAnalysis>[];
    for (final pagePath in pagePaths) {
      final analysis = await analyzePage(pagePath);
      analyses.add(analysis);
      allOriginalTexts.addAll(analysis.originalTexts);
    }

    if (allOriginalTexts.isNotEmpty) {
      onProgress?.call(
        0,
        1,
        'Translating ${allOriginalTexts.length} text regions...',
      );
      final translatedTexts = await translator(allOriginalTexts);
      allTranslatedTexts.addAll(translatedTexts);
    }

    int textIndex = 0;
    for (int i = 0; i < pagePaths.length; i++) {
      final pagePath = pagePaths[i];
      final analysis = analyses[i];

      onProgress?.call(i + 1, pagePaths.length, 'Processing page ${i + 1}...');

      if (analysis.totalRegions == 0) {
        processedPages.add(pagePath);
        continue;
      }

      final pageTranslations = allTranslatedTexts.sublist(
        textIndex,
        math.min(textIndex + analysis.totalRegions, allTranslatedTexts.length),
      );
      textIndex += analysis.totalRegions;

      final outputPath = '${pagePath}_translated.png';

      await cleanPage(
        imagePath: pagePath,
        regions: analysis.regions,
        outputPath: outputPath,
      );

      await replaceText(
        imagePath: outputPath,
        regions: analysis.regions,
        translatedTexts: pageTranslations,
        outputPath: outputPath,
        keepSfx: keepSfx,
      );

      processedPages.add(outputPath);
    }

    onProgress?.call(pagePaths.length, pagePaths.length, 'Complete!');

    return MangaChapterResult(
      processedPages: processedPages,
      totalOriginalTexts: allOriginalTexts.length,
      totalTranslatedTexts: allTranslatedTexts.length,
    );
  }

  static void dispose() {
    for (final recognizer in _recognizers.values) {
      recognizer.close();
    }
    _recognizers.clear();
    _initialized = false;
  }
}

class MangaPageAnalysis {
  final String imagePath;
  final List<TextRegion> regions;
  final List<String> originalTexts;
  final int totalRegions;

  const MangaPageAnalysis({
    required this.imagePath,
    required this.regions,
    required this.originalTexts,
    required this.totalRegions,
  });
}

class MangaChapterResult {
  final List<String> processedPages;
  final int totalOriginalTexts;
  final int totalTranslatedTexts;

  const MangaChapterResult({
    required this.processedPages,
    required this.totalOriginalTexts,
    required this.totalTranslatedTexts,
  });
}
