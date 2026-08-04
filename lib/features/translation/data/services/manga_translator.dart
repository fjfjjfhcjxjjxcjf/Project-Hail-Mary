import 'dart:io';
import 'dart:ui';
import 'dart:math' as math;
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image/image.dart' as img;
import '../../data/services/image_editor.dart';
import 'manga_region_classifier.dart';
import 'smart_text_fitter.dart';
import 'edge_aware_inpainter.dart';

/// Complete manga/comic translation pipeline (spec §3, Volume I).
///
/// Upgraded:
/// - Region classification via [MangaRegionClassifier] (bubble/thought/
///   narration/SFX/sign/handwriting).
/// - Smart text fitting via [SmartTextFitter] (auto font size, wrapping).
/// - Edge-aware inpainting via [EdgeAwareInpainter].
/// - SFX policy: skip/keep/translate per region kind.
class MangaTranslator {
  static TextRecognizer? _textRecognizer;
  static bool _initialized = false;

  static const MangaRegionClassifier _classifier = MangaRegionClassifier();

  /// Initialize ML Kit text recognizer.
  static Future<void> _ensureInitialized() async {
    if (_initialized && _textRecognizer != null) return;
    try {
      _textRecognizer = TextRecognizer();
      _initialized = true;
    } catch (e) {
      throw Exception('ML Kit text recognition not available: $e');
    }
  }

  /// Analyze a manga page and extract all text regions with their content.
  static Future<MangaPageAnalysis> analyzePage(String imagePath) async {
    try {
      await _ensureInitialized();

      final file = File(imagePath);
      if (!await file.exists()) {
        return MangaPageAnalysis(
          imagePath: imagePath,
          regions: [],
          originalTexts: [],
          totalRegions: 0,
        );
      }

      final inputImage = InputImage.fromFilePath(imagePath);
      final recognizedText = await _textRecognizer!.processImage(inputImage);

      final regions = <TextRegion>[];
      final originalTexts = <String>[];

      for (final block in recognizedText.blocks) {
        final rect = block.boundingBox;
        if (rect == null) continue;

        final text = block.text.trim();
        if (text.isEmpty) continue;
        if (rect.width < 10 || rect.height < 10) continue;

        // Classify with the upgraded region classifier.
        final kind = classifyMangaRegion(
          text: text,
          left: rect.left,
          top: rect.top,
          right: rect.right,
          bottom: rect.bottom,
        );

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

      return MangaPageAnalysis(
        imagePath: imagePath,
        regions: regions,
        originalTexts: originalTexts,
        totalRegions: regions.length,
      );
    } catch (e) {
      return MangaPageAnalysis(
        imagePath: imagePath,
        regions: [],
        originalTexts: [],
        totalRegions: 0,
      );
    }
  }

  /// Clean a manga page by removing all text regions.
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

  /// Replace text in a manga page with translations.
  /// Regions classified as SFX with `keepOriginalSfx` are skipped.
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

  /// Process a complete manga chapter (multiple pages).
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

  /// Dispose ML Kit resources.
  static void dispose() {
    _textRecognizer?.close();
    _textRecognizer = null;
    _initialized = false;
  }
}

/// Analysis result for a single manga page.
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

/// Result of processing a complete manga chapter.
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
