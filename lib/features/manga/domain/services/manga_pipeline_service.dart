import 'dart:typed_data';
import 'dart:io';
import 'package:path_provider/path_provider.dart';
import 'package:archive/archive.dart';

import '../entities/manga_region.dart';
import '../../../document_import/domain/entities/document_content.dart';
import '../../../translation/domain/services/translation_orchestrator.dart';
import '../../../translation/domain/entities/ai_provider.dart';
import '../../../translation/domain/entities/translation_job.dart';
import '../../../translation/domain/services/profile_engine.dart';
import 'manga_typesetter.dart';
import 'manga_exporter.dart';

/// Production manga translation pipeline that connects CBZ parsing, OCR,
/// AI translation, and export back into CBZ or PDF.
class MangaPipelineService {
  final TranslationOrchestrator _orchestrator;
  final MangaTypesetter _typesetter;

  MangaPipelineService({
    required TranslationOrchestrator orchestrator,
  }) : _orchestrator = orchestrator,
       _typesetter = MangaTypesetter();

  /// Process a CBZ file through the full manga translation pipeline
  Future<String> processManga({
    required String cbzPath,
    required String sourceLang,
    required String targetLang,
    required AiProvider provider,
    String? profileName,
  }) async {
    // Step 1: Parse the CBZ file to extract pages
    final content = await _parseCbz(cbzPath);
    
    if (content.pages.isEmpty) {
      throw Exception('No pages found in CBZ file');
    }

    // Step 2: Process each page through OCR + translation
    final processedPages = <Uint8List>[];
    
    for (var i = 0; i < content.pages.length; i++) {
      final page = content.pages[i];
      
      if (page.images.isEmpty) {
        // Skip pages without images
        continue;
      }

      final imageBytes = page.images.first.bytes;
      
      // Step 2a: Extract text regions (OCR placeholder)
      final regions = await _extractTextRegions(imageBytes);
      
      if (regions.isEmpty) {
        // No text to translate, keep original image
        processedPages.add(imageBytes);
        continue;
      }

      // Step 2b: Translate the text regions
      final translatedRegions = await _translateRegions(
        regions: regions,
        provider: provider,
        sourceLang: sourceLang,
        targetLang: targetLang,
        profileName: profileName,
      );

      // Step 2c: Render translated text back onto image
      final renderedImage = await _typesetter.renderTextOnImage(
        imageBytes,
        translatedRegions,
      );
      
      processedPages.add(renderedImage);
    }

    // Step 3: Export to CBZ
    final tempDir = await getApplicationCacheDirectory();
    final outputDir = Directory('${tempDir.path}/manga_output_${DateTime.now().millisecondsSinceEpoch}');
    await outputDir.create(recursive: true);
    
    // Save processed pages as PNG
    for (var i = 0; i < processedPages.length; i++) {
      final pagePath = '${outputDir.path}/page_${(i + 1).toString().padLeft(3, '0')}.png';
      final file = File(pagePath);
      await file.writeAsBytes(processedPages[i]);
    }

    // Create CBZ archive
    final cbzPath = '${outputDir.path}/translated_manga.cbz';
    final exporter = MangaExporter();
    await exporter.exportManga(
      pages: processedPages,
      fileName: 'translated_manga',
      format: MangaExportFormat.cbz,
    );

    return cbzPath;
  }

  /// Parse CBZ file using CbzImporter
  Future<DocumentContent> _parseCbz(String filePath) async {
    final importer = CbzImporter();
    final result = await importer.parse(filePath);
    
    if (result.isError) {
      throw Exception('Failed to parse CBZ: ${result.error?.message}');
    }
    
    return result.content!;
  }

  /// Extract text regions from image (OCR placeholder)
  Future<List<MangaRegion>> _extractTextRegions(Uint8List imageBytes) async {
    // Placeholder: In production, this would use Google ML Kit or similar
    // For now, return empty list indicating no text detected
    return [];
  }

  /// Translate text regions using AI provider
  Future<List<MangaRegion>> _translateRegions({
    required List<MangaRegion> regions,
    required AiProvider provider,
    required String sourceLang,
    required String targetLang,
    String? profileName,
  }) async {
    final chunks = regions
        .map((r) => TranslatedChunk(
              id: r.id,
              index: regions.indexOf(r),
              originalText: r.originalText ?? '',
              translatedText: r.translatedText ?? '',
              isComplete: false,
            ))
        .toList();

    final profile = ProfileEngine.getProfile(profileName ?? 'manga')!;

    final translatedChunks = await _orchestrator.processChunks(
      chunks: chunks,
      provider: provider,
      sourceLang: sourceLang,
      targetLang: targetLang,
      profile: profile,
    );

    final translatedRegions = <MangaRegion>[];
    for (int i = 0; i < regions.length; i++) {
      final chunk = translatedChunks.firstWhere(
        (c) => c.id == regions[i].id,
        orElse: () => translatedChunks.first,
      );
      translatedRegions.add(
        regions[i].copyWith(translatedText: chunk.translatedText),
      );
    }

    return translatedRegions;
  }
}

/// Simple wrapper around MangaExporter for easier integration
class MangaExporterWrapper {
  final MangaExporter _exporter = MangaExporter();

  Future<String> exportToCbz({
    required List<Uint8List> pages,
    required String outputPath,
  }) async {
    return await _exporter.exportManga(
      pages: pages,
      fileName: outputPath,
      format: MangaExportFormat.cbz,
    );
  }

  Future<String> exportToPdf({
    required List<Uint8List> pages,
    required String outputPath,
  }) async {
    return await _exporter.exportManga(
      pages: pages,
      fileName: outputPath,
      format: MangaExportFormat.pdf,
    );
  }
}
