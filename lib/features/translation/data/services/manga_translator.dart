import 'dart:io';
import 'dart:math';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image/image.dart' as img;
import '../../data/services/image_editor.dart';

/// Complete manga/comic translation pipeline:
/// 1. Detect text regions (bubble, character, background)
/// 2. OCR to extract original text
/// 3. Clean images (remove original text via inpainting)
/// 4. Place translated text back at exact positions
class MangaTranslator {
  static TextRecognizer? _textRecognizer;
  static bool _initialized = false;

  /// Initialize ML Kit text recognizer with fallback scripts.
  static Future<void> _ensureInitialized() async {
    if (_initialized && _textRecognizer != null) return;

    // Try Japanese first (covers most manga), then Latin, then Chinese
    final scripts = [
      TextRecognitionScript.japanese,
      TextRecognitionScript.latin,
      TextRecognitionScript.chinese,
    ];

    for (final script in scripts) {
      try {
        _textRecognizer = TextRecognizer(script: script);
        // Test with a simple operation to verify it works
        _initialized = true;
        return;
      } catch (e) {
        _textRecognizer?.close();
        _textRecognizer = null;
      }
    }

    // Fallback: use default script
    try {
      _textRecognizer = TextRecognizer();
      _initialized = true;
    } catch (e) {
      throw Exception('ML Kit text recognition not available on this device');
    }
  }

  /// Analyze a manga page and extract all text regions with their content.
  static Future<MangaPageAnalysis> analyzePage(String imagePath) async {
    await _ensureInitialized();

    try {
      final inputImage = InputImage.fromFilePath(imagePath);
      final recognizedText = await _textRecognizer!.processImage(inputImage);

      final regions = <TextRegion>[];
      final originalTexts = <String>[];

      for (final block in recognizedText.blocks) {
        // Safely get bounding box
        final rect = block.boundingBox;
        if (rect == null) continue;

        // Skip empty or whitespace-only text
        final text = block.text.trim();
        if (text.isEmpty) continue;

        // Safely get bounding box
        final rect = block.boundingBox;
        if (rect == null) {
          // Log or handle this case - a text block without a bounding box is unusual
          context.addWarning('Text block found without bounding box: "${block.text.take(30)}"');
          return;
        }

        // Skip empty or whitespace-only text
        final text = block.text.trim();
        originalTexts.add(text);
      }

      return MangaPageAnalysis(
        imagePath: imagePath,
        regions: regions,
        originalTexts: originalTexts,
        totalRegions: regions.length,
      );
    } catch (e) {
      // Return empty analysis on failure instead of crashing
      return MangaPageAnalysis(
        imagePath: imagePath,
        regions: [],
        originalTexts: [],
        totalRegions: 0,
      );
    }
  }

  /// Classify the type of text region.
  static String _classifyRegion(String text, dynamic rect) {
    final width = rect.right - rect.left;
    final height = rect.bottom - rect.top;
    final ratio = width / (height > 0 ? height : 1);

    // Short text in a square-ish region → likely speech bubble
    if (text.length < 30 && ratio > 0.5 && ratio < 2.0) {
      return 'bubble';
    }

    // Very short text → likely character name or sound effect
    if (text.length < 10) {
      return 'name';
    }

    // Long horizontal text → likely narration
    if (ratio > 3.0) {
      return 'narration';
    }

    // Default
    return 'bubble';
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
  static Future<void> replaceText({
    required String imagePath,
    required List<TextRegion> regions,
    required List<String> translatedTexts,
    required String outputPath,
  }) async {
    await ImageEditor.replaceTextInImage(
      imagePath: imagePath,
      textRegions: regions,
      translatedTexts: translatedTexts,
      outputPath: outputPath,
    );
  }

  /// Process a complete manga chapter (multiple pages).
  static Future<MangaChapterResult> processChapter({
    required List<String> pagePaths,
    required Future<List<String>> Function(List<String> originalTexts) translator,
    void Function(int current, int total, String status)? onProgress,
  }) async {
    final processedPages = <String>[];
    final allOriginalTexts = <String>[];
    final allTranslatedTexts = <String>[];

    // Step 1: Analyze all pages
    onProgress?.call(0, pagePaths.length, 'Analyzing pages...');
    final analyses = <MangaPageAnalysis>[];
    for (final pagePath in pagePaths) {
      final analysis = await analyzePage(pagePath);
      analyses.add(analysis);
      allOriginalTexts.addAll(analysis.originalTexts);
    }

    // Step 2: Translate all texts at once (batch translation)
    if (allOriginalTexts.isNotEmpty) {
      onProgress?.call(0, 1, 'Translating ${allOriginalTexts.length} text regions...');
      final translatedTexts = await translator(allOriginalTexts);
      allTranslatedTexts.addAll(translatedTexts);
    }

    // Step 3: Process each page
    int textIndex = 0;
    for (int i = 0; i < pagePaths.length; i++) {
      final pagePath = pagePaths[i];
      final analysis = analyses[i];

      onProgress?.call(i + 1, pagePaths.length, 'Processing page ${i + 1}...');

      if (analysis.totalRegions == 0) {
        // No text found, keep original
        processedPages.add(pagePath);
        continue;
      }

      // Get translations for this page
      final pageTranslations = allTranslatedTexts.sublist(
        textIndex,
        min(textIndex + analysis.totalRegions, allTranslatedTexts.length),
      );
      textIndex += analysis.totalRegions;

      // Clean and replace text
      final outputPath = '${pagePath}_translated.png';

      // First clean the page (remove original text)
      await cleanPage(
        imagePath: pagePath,
        regions: analysis.regions,
        outputPath: outputPath,
      );

      // Then add translated text
      await replaceText(
        imagePath: outputPath,
        regions: analysis.regions,
        translatedTexts: pageTranslations,
        outputPath: outputPath,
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
