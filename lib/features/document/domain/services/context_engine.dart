import 'package:logger/logger.dart';
import '../entities/document_block.dart';
import '../entities/document_page.dart';
import '../entities/document_analysis.dart';

/// Context Engine - never translate isolated paragraphs.
/// Uses surrounding context to reduce ambiguity.
class ContextEngine {
  final Logger _logger = Logger(printer: PrettyPrinter(methodCount: 0));

  /// Build translation context for a specific block.
  String buildContext({
    required DocumentAnalysis analysis,
    required int pageIndex,
    required int blockIndex,
    int contextWindow = 3,
  }) {
    final buffer = StringBuffer();

    // Previous paragraphs
    final prevBlocks = _getPreviousBlocks(analysis, pageIndex, blockIndex, contextWindow);
    if (prevBlocks.isNotEmpty) {
      buffer.writeln('--- Previous context ---');
      for (final block in prevBlocks) {
        buffer.writeln(block.text);
      }
      buffer.writeln();
    }

    // Chapter summary
    if (pageIndex > 0 || blockIndex > 0) {
      final summary = _getChapterSummary(analysis, pageIndex);
      if (summary.isNotEmpty) {
        buffer.writeln('--- Chapter summary ---');
        buffer.writeln(summary);
        buffer.writeln();
      }
    }

    // Previous dialogue
    final lastDialogue = _getLastDialogue(analysis, pageIndex, blockIndex);
    if (lastDialogue != null) {
      buffer.writeln('--- Recent dialogue ---');
      buffer.writeln(lastDialogue);
      buffer.writeln();
    }

    // Current speaker detection
    final speaker = _detectCurrentSpeaker(analysis, pageIndex, blockIndex);
    if (speaker != null) {
      buffer.writeln('--- Current speaker: $speaker ---');
      buffer.writeln();
    }

    return buffer.toString();
  }

  /// Get previous blocks for context.
  List<DocumentBlock> _getPreviousBlocks(
    DocumentAnalysis analysis,
    int pageIndex,
    int blockIndex,
    int count,
  ) {
    final result = <DocumentBlock>[];

    // Look backwards in current page
    if (pageIndex < analysis.pages.length) {
      final page = analysis.pages[pageIndex];
      for (int i = blockIndex - 1; i >= 0 && result.length < count; i--) {
        if (i < page.blocks.length && page.blocks[i].text.trim().isNotEmpty) {
          result.add(page.blocks[i]);
        }
      }
    }

    // If not enough, look at previous page
    if (result.length < count && pageIndex > 0) {
      final prevPage = analysis.pages[pageIndex - 1];
      for (int i = prevPage.blocks.length - 1; i >= 0 && result.length < count; i--) {
        if (prevPage.blocks[i].text.trim().isNotEmpty) {
          result.add(prevPage.blocks[i]);
        }
      }
    }

    return result.reversed.toList();
  }

  /// Get next blocks for context.
  List<DocumentBlock> _getNextBlocks(
    DocumentAnalysis analysis,
    int pageIndex,
    int blockIndex,
    int count,
  ) {
    final result = <DocumentBlock>[];

    if (pageIndex < analysis.pages.length) {
      final page = analysis.pages[pageIndex];
      for (int i = blockIndex + 1; i < page.blocks.length && result.length < count; i++) {
        if (page.blocks[i].text.trim().isNotEmpty) {
          result.add(page.blocks[i]);
        }
      }
    }

    if (result.length < count && pageIndex + 1 < analysis.pages.length) {
      final nextPage = analysis.pages[pageIndex + 1];
      for (int i = 0; i < nextPage.blocks.length && result.length < count; i++) {
        if (nextPage.blocks[i].text.trim().isNotEmpty) {
          result.add(nextPage.blocks[i]);
        }
      }
    }

    return result;
  }

  /// Get a brief summary of the chapter so far.
  String _getChapterSummary(DocumentAnalysis analysis, int currentPageIndex) {
    if (currentPageIndex <= 0) return '';

    // Combine first few blocks of current and previous pages
    final textParts = <String>[];

    for (int i = 0; i <= currentPageIndex && i < analysis.pages.length; i++) {
      final page = analysis.pages[i];
      for (int j = 0; j < page.blocks.length && textParts.length < 5; j++) {
        if (page.blocks[j].text.trim().isNotEmpty) {
          textParts.add(page.blocks[j].text);
        }
      }
    }

    // Return abbreviated summary
    final fullText = textParts.join(' ');
    if (fullText.length > 500) {
      return '${fullText.substring(0, 500)}...';
    }
    return fullText;
  }

  /// Find the most recent dialogue in the document.
  String? _getLastDialogue(DocumentAnalysis analysis, int pageIndex, int blockIndex) {
    // Search backwards for dialogue (text with quotes)
    for (int pi = pageIndex; pi >= 0; pi--) {
      final page = analysis.pages[pi];
      final startBlock = pi == pageIndex ? blockIndex - 1 : page.blocks.length - 1;

      for (int bi = startBlock; bi >= 0; bi--) {
        final text = page.blocks[bi].text;
        if (text.contains('"') || text.contains('"') || text.contains('"')) {
          return text;
        }
      }
    }
    return null;
  }

  /// Detect who is currently speaking based on dialogue patterns.
  String? _detectCurrentSpeaker(DocumentAnalysis analysis, int pageIndex, int blockIndex) {
    // Look backwards for dialogue tags
    for (int pi = pageIndex; pi >= 0; pi--) {
      final page = analysis.pages[pi];
      final startBlock = pi == pageIndex ? blockIndex - 1 : page.blocks.length - 1;

      for (int bi = startBlock; bi >= 0; bi--) {
        final text = page.blocks[bi].text;

        // Look for dialogue tags like "said Michael", "Michael said"
        final saidPattern = RegExp(r'(\w+)\s+(said|asked|replied|whispered|shouted|murmured)', caseSensitive: false);
        final match = saidPattern.firstMatch(text);
        if (match != null) {
          return match.group(1);
        }

        // Reverse pattern: "said Michael"
        final reversePattern = RegExp(r'(said|asked|replied|whispered|shouted|murmured)\s+(\w+)', caseSensitive: false);
        final reverseMatch = reversePattern.firstMatch(text);
        if (reverseMatch != null) {
          return reverseMatch.group(2);
        }
      }
    }
    return null;
  }

  /// Generate context prompt for AI translation.
  String generateContextPrompt({
    required DocumentAnalysis analysis,
    required int pageIndex,
    required int blockIndex,
  }) {
    final context = buildContext(
      analysis: analysis,
      pageIndex: pageIndex,
      blockIndex: blockIndex,
    );

    if (context.isEmpty) return '';

    return '''
$context
--- Translate the following text using the above context for consistency ---
''';
  }
}
