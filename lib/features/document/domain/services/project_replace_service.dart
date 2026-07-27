import 'package:logger/logger.dart';
import '../entities/document_block.dart';
import '../entities/document_analysis.dart';

/// Project-wide Replace result.
class ReplaceResult {
  final int occurrencesReplaced;
  final List<String> affectedBlocks;
  final String from;
  final String to;

  const ReplaceResult({
    required this.occurrencesReplaced,
    required this.affectedBlocks,
    required this.from,
    required this.to,
  });
}

/// Project-wide Replace service.
/// Allows changing a translated term globally across the project.
class ProjectReplaceService {
  final Logger _logger = Logger(printer: PrettyPrinter(methodCount: 0));

  /// Replace all occurrences of a term in translated text.
  ReplaceResult replaceAll({
    required DocumentAnalysis analysis,
    required String from,
    required String to,
  }) {
    _logger.i('Replacing "$from" → "$to" across project...');

    int replaced = 0;
    final affectedBlocks = <String>[];

    final updatedPages = analysis.pages.map((page) {
      final updatedBlocks = page.blocks.map((block) {
        if (block.translatedText == null) return block;
        if (!block.translatedText!.contains(from)) return block;

        final newTranslation = block.translatedText!.replaceAll(from, to);
        replaced++;
        affectedBlocks.add(block.id);

        return block.copyWith(translatedText: newTranslation);
      }).toList();

      return page.copyWith(blocks: updatedBlocks);
    }).toList();

    _logger.i('Replaced $replaced occurrences');
    return ReplaceResult(
      occurrencesReplaced: replaced,
      affectedBlocks: affectedBlocks,
      from: from,
      to: to,
    );
  }

  /// Case-insensitive replace.
  ReplaceResult replaceAllCaseInsensitive({
    required DocumentAnalysis analysis,
    required String from,
    required String to,
  }) {
    _logger.i('Replacing "$from" → "$to" (case-insensitive)...');

    int replaced = 0;
    final affectedBlocks = <String>[];

    final pattern = RegExp(from, caseSensitive: false);

    final updatedPages = analysis.pages.map((page) {
      final updatedBlocks = page.blocks.map((block) {
        if (block.translatedText == null) return block;
        if (!pattern.hasMatch(block.translatedText!)) return block;

        final newTranslation = block.translatedText!.replaceAll(pattern, to);
        replaced++;
        affectedBlocks.add(block.id);

        return block.copyWith(translatedText: newTranslation);
      }).toList();

      return page.copyWith(blocks: updatedBlocks);
    }).toList();

    _logger.i('Replaced $replaced occurrences');
    return ReplaceResult(
      occurrencesReplaced: replaced,
      affectedBlocks: affectedBlocks,
      from: from,
      to: to,
    );
  }

  /// Count occurrences before replacing.
  int countOccurrences(DocumentAnalysis analysis, String term) {
    int count = 0;
    for (final page in analysis.pages) {
      for (final block in page.blocks) {
        if (block.translatedText != null) {
          count += _countOccurrences(block.translatedText!, term);
        }
      }
    }
    return count;
  }

  int _countOccurrences(String text, String term) {
    int count = 0;
    int index = 0;
    while ((index = text.indexOf(term, index)) != -1) {
      count++;
      index += term.length;
    }
    return count;
  }
}
