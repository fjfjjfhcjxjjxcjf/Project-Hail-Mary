import 'dart:io';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image/image.dart' as img;
import '../../data/services/image_editor.dart';

/// Handles complete manga/comic translation pipeline:
/// 1. Detect text regions in image
/// 2. OCR to extract original text
/// 3. Translate text (handled by caller)
/// 4. Clean images (remove original text)
/// 5. Place translated text back
class MangaTranslator {
  static final _textRecognizer = TextRecognizer(script: TextRecognitionScript.japanese);

  /// Analyze a manga page and extract all text regions with their content.
  static Future<MangaPageAnalysis> analyzePage(String imagePath) async {
    final inputImage = InputImage.fromFilePath(imagePath);
    final recognizedText = await _textRecognizer.processImage(inputImage);

    final regions = <TextRegion>[];
    final originalTexts = <String>[];

    for (final block in recognizedText.blocks) {
      // Get bounding box
      final rect = block.boundingBox;
      
      regions.add(TextRegion(
        left: rect.left.toInt(),
        top: rect.top.toInt(),
        right: rect.right.toInt(),
        bottom: rect.bottom.toInt(),
        detectedText: block.text,
      ));
      
      originalTexts.add(block.text);
    }

    return MangaPageAnalysis(
      imagePath: imagePath,
      regions: regions,
      originalTexts: originalTexts,
      totalRegions: regions.length,
    );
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
  }) async {
    final processedPages = <String>[];
    final allOriginalTexts = <String>[];
    final allTranslatedTexts = <String>[];

    // Step 1: Analyze all pages
    for (final pagePath in pagePaths) {
      final analysis = await analyzePage(pagePath);
      allOriginalTexts.addAll(analysis.originalTexts);
    }

    // Step 2: Translate all texts at once (batch translation)
    final translatedTexts = await translator(allOriginalTexts);

    // Step 3: Process each page
    int textIndex = 0;
    for (final pagePath in pagePaths) {
      final analysis = await analyzePage(pagePath);
      
      // Get translations for this page
      final pageTranslations = translatedTexts.sublist(
        textIndex,
        textIndex + analysis.totalRegions,
      );
      textIndex += analysis.totalRegions;

      // Clean and replace text
      final outputPath = '${pagePath}_translated.png';
      
      // First clean the page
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

    return MangaChapterResult(
      processedPages: processedPages,
      totalOriginalTexts: allOriginalTexts.length,
      totalTranslatedTexts: allTranslatedTexts.length,
    );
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
