import 'package:logger/logger.dart';

/// Translation statistics data.
class TranslationStatistics {
  final int totalWords;
  final int totalCharacters;
  final int totalPages;
  final int totalBlocks;
  final int translatedBlocks;
  final Duration translationTime;
  final String providerName;
  final String modelName;
  final int estimatedTokens;
  final double estimatedCost;
  final double qualityScore;

  const TranslationStatistics({
    this.totalWords = 0,
    this.totalCharacters = 0,
    this.totalPages = 0,
    this.totalBlocks = 0,
    this.translatedBlocks = 0,
    this.translationTime = Duration.zero,
    this.providerName = '',
    this.modelName = '',
    this.estimatedTokens = 0,
    this.estimatedCost = 0,
    this.qualityScore = 0,
  });

  double get completionRate =>
      totalBlocks > 0 ? translatedBlocks / totalBlocks : 0;
  String get translationTimeString {
    final minutes = translationTime.inMinutes;
    final seconds = translationTime.inSeconds % 60;
    if (minutes > 0) return '${minutes}m ${seconds}s';
    return '${seconds}s';
  }
}

/// Translation Statistics Service.
/// Tracks and displays translation statistics.
class TranslationStatisticsService {
  // Logger available for debugging
  final List<_TranslationRecord> _records = [];

  /// Record a translation.
  void recordTranslation({
    required int words,
    required int characters,
    required String provider,
    required String model,
    required int tokens,
    required double cost,
    required Duration time,
  }) {
    _records.add(
      _TranslationRecord(
        words: words,
        characters: characters,
        provider: provider,
        model: model,
        tokens: tokens,
        cost: cost,
        time: time,
        timestamp: DateTime.now(),
      ),
    );
  }

  /// Get overall statistics.
  TranslationStatistics getOverallStats() {
    if (_records.isEmpty) return const TranslationStatistics();

    return TranslationStatistics(
      totalWords: _records.fold<int>(0, (sum, r) => sum + r.words),
      totalCharacters: _records.fold<int>(0, (sum, r) => sum + r.characters),
      translationTime: _records.fold<Duration>(
        Duration.zero,
        (sum, r) => sum + r.time,
      ),
      estimatedTokens: _records.fold<int>(0, (sum, r) => sum + r.tokens),
      estimatedCost: _records.fold<double>(0, (sum, r) => sum + r.cost),
    );
  }

  /// Generate formatted statistics report.
  String generateReport() {
    final stats = getOverallStats();

    final buffer = StringBuffer();
    buffer.writeln('=== Translation Statistics ===');
    buffer.writeln('Words translated: ${stats.totalWords}');
    buffer.writeln('Characters: ${stats.totalCharacters}');
    buffer.writeln('Time: ${stats.translationTimeString}');
    buffer.writeln('Tokens used: ${stats.estimatedTokens}');
    buffer.writeln(
      'Estimated cost: \$${stats.estimatedCost.toStringAsFixed(4)}',
    );
    buffer.writeln('Total operations: ${_records.length}');

    return buffer.toString();
  }
}

class _TranslationRecord {
  final int words;
  final int characters;
  final String provider;
  final String model;
  final int tokens;
  final double cost;
  final Duration time;
  final DateTime timestamp;

  const _TranslationRecord({
    required this.words,
    required this.characters,
    required this.provider,
    required this.model,
    required this.tokens,
    required this.cost,
    required this.time,
    required this.timestamp,
  });
}
