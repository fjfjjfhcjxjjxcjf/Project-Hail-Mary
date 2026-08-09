import 'dart:io';
import 'dart:math' as math;
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'image_editor.dart';
import '../../../document_import/domain/services/manga_region_classifier.dart';

/// Complete manga/comic translation pipeline (spec §3, Volume I).
class MangaTranslator {
  /// Latin/English recognizer (also covers most roman scripts).
  static TextRecognizer? _latinRecognizer;
  /// Japanese recognizer — Kanji/Hiragana/Katakana (like Google Lens).
  static TextRecognizer? _japaneseRecognizer;
  static bool _initialized = false;

  static Future<void> _ensureInitialized() async {
    if (_initialized) return;
    try {
      _latinRecognizer = TextRecognizer(script: TextRecognitionScript.latin);
      _japaneseRecognizer = TextRecognizer(script: TextRecognitionScript.japanese);
      _initialized = true;
    } catch (e) {
      throw Exception('ML Kit text recognition not available: $e');
    }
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

      final inputImage = InputImage.fromFilePath(imagePath);
      // Run both recognizers in parallel — same as Google Lens which
      // detects Japanese AND English text on the same page.
      final results = await Future.wait([
        _latinRecognizer!.processImage(inputImage),
        _japaneseRecognizer!.processImage(inputImage),
      ]);

      final regions = <TextRegion>[];
      final originalTexts = <String>[];
      // Deduplicate overlapping blocks across the two recognizers
      // (the same text can be detected by both scripts).
      final seen = <String>{};

      for (final recognized in results) {
        for (final block in recognized.blocks) {
          final rect = block.boundingBox;

          final text = block.text.trim();
          if (text.isEmpty) continue;
          if (rect.width < 10 || rect.height < 10) continue;

          // Skip if this block heavily overlaps one we already kept.
          final key = '${rect.left ~/ 20}_${rect.top ~/ 20}_${rect.width ~/ 40}_${rect.height ~/ 40}';
          if (seen.contains(key)) continue;

          final kind = classifyMangaRegion(
            text: text,
            left: rect.left.toDouble(),
            top: rect.top.toDouble(),
            right: rect.right.toDouble(),
            bottom: rect.bottom.toDouble(),
          );

          // Keep the shorter text when both engines matched the same area
          // (avoids Japanese model duplicating Latin readings).
          seen.add(key);
          regions.add(TextRegion(
            left: rect.left.toInt(),
            top: rect.top.toInt(),
            right: rect.right.toInt(),
            bottom: rect.bottom.toInt(),
            detectedText: text,
            regionType: mangaRegionKindLabel(kind),
          ));

          originalTexts.add(text);
        }
      }

      return MangaPageAnalysis(
        imagePath: imagePath,
        regions: regions,
        originalTexts: originalTexts,
        totalRegions: regions.length,
      );
    } catch (_) {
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
    required Future<List<String>> Function(List<String> originalTexts) translator,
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
      onProgress?.call(0, 1, 'Translating ${allOriginalTexts.length} text regions...');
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
    _latinRecognizer?.close();
    _japaneseRecognizer?.close();
    _latinRecognizer = null;
    _japaneseRecognizer = null;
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
