import 'dart:io';
import 'dart:convert';

import '../../../translation/domain/services/translation_orchestrator.dart';
import '../../../translation/domain/entities/translation_job.dart';
import '../../../translation/domain/services/profile_engine.dart';

class SubtitleBlock {
  final int index;
  final String timecode;
  final String originalText;
  String translatedText;

  SubtitleBlock({
    required this.index,
    required this.timecode,
    required this.originalText,
    this.translatedText = '',
  });
}

class SubtitlePipeline {
  final TranslationOrchestrator _orchestrator;
  static final RegExp _footnoteRegex = RegExp(
    r'\[FOOTNOTE:\s*(.*?)\s*-\s*(.*?)\]',
  );

  SubtitlePipeline(this._orchestrator);

  /// Parses an SRT file, translates the text blocks safely, handles AI Notes, and saves the new SRT.
  Future<String> processSrtFile({
    required String filePath,
    required String sourceLang,
    required String targetLang,
    required dynamic aiProvider,
    required String profileId,
  }) async {
    final file = File(filePath);
    if (!await file.exists()) throw Exception('Subtitle file not found.');

    final lines = await file.readAsLines();
    final blocks = _parseSrt(lines);

    if (blocks.isEmpty) throw Exception('No valid subtitle blocks found.');

    // 1. Prepare Chunks (Send ONLY text to AI, never timecodes)
    final chunks = blocks
        .map(
          (b) => TranslatedChunk(
            id: b.index.toString(),
            index: b.index,
            originalText: b.originalText,
            isComplete: false,
          ),
        )
        .toList();

    // 2. Translate in Parallel using our robust Orchestrator
    final translatedChunks = await _orchestrator.processChunks(
      chunks: chunks,
      provider: aiProvider,
      sourceLang: sourceLang,
      targetLang: targetLang,
      profile: const TranslationProfileConfig(
        id: 'default',
        name: 'Default',
        description: 'Default translation profile',
        systemPrompt: '',
      ),
    );

    // 3. Reconstruct Blocks and Format AI Notes
    for (int i = 0; i < blocks.length; i++) {
      final translatedText = translatedChunks[i].translatedText;
      String rawTranslation = translatedText;

      // Extract Footnotes and convert to on-screen Translator Notes
      final notes = <String>[];
      final matches = _footnoteRegex.allMatches(rawTranslation);
      for (final match in matches) {
        notes.add('(TL Note: ${match.group(1)} - ${match.group(2)})');
      }

      // Clean the translation
      String cleanText = rawTranslation.replaceAll(_footnoteRegex, '').trim();

      // Append notes to the subtitle text
      if (notes.isNotEmpty) {
        cleanText += '\n' + notes.join('\n');
      }

      blocks[i].translatedText = cleanText;
    }

    // 4. Export the new SRT file
    return await _exportSrt(filePath, blocks);
  }

  List<SubtitleBlock> _parseSrt(List<String> lines) {
    final blocks = <SubtitleBlock>[];
    int currentIndex = -1;
    String currentTimecode = '';
    final textBuffer = StringBuffer();

    void saveCurrentBlock() {
      if (currentIndex != -1 &&
          currentTimecode.isNotEmpty &&
          textBuffer.isNotEmpty) {
        blocks.add(
          SubtitleBlock(
            index: currentIndex,
            timecode: currentTimecode,
            originalText: textBuffer.toString().trim(),
          ),
        );
      }
    }

    for (final line in lines) {
      final trimmed = line.trim();
      if (trimmed.isEmpty) {
        saveCurrentBlock();
        currentIndex = -1;
        currentTimecode = '';
        textBuffer.clear();
        continue;
      }

      // Check if line is an index (numbers only)
      if (RegExp(r'^\d+$').hasMatch(trimmed) && currentIndex == -1) {
        currentIndex = int.parse(trimmed);
      }
      // Check if line is a timecode
      else if (trimmed.contains('-->')) {
        currentTimecode = trimmed;
      }
      // Otherwise, it's subtitle text
      else {
        if (textBuffer.isNotEmpty) textBuffer.write('\n');
        textBuffer.write(trimmed);
      }
    }

    // Save the last block if file doesn't end with a newline
    saveCurrentBlock();

    return blocks;
  }

  Future<String> _exportSrt(
    String originalPath,
    List<SubtitleBlock> blocks,
  ) async {
    final newPath = originalPath.replaceAll(
      RegExp(r'\.srt$', caseSensitive: false),
      '_translated.srt',
    );
    final file = File(newPath);

    final buffer = StringBuffer();
    for (final block in blocks) {
      buffer.writeln(block.index);
      buffer.writeln(block.timecode);
      buffer.writeln(block.translatedText);
      buffer.writeln(); // Empty line between blocks
    }

    await file.writeAsString(buffer.toString());
    return newPath;
  }
}
