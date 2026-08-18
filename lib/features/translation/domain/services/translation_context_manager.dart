class TranslationContextManager {
  // Short-term memory: Keeps the exact text of the last few chunks
  final List<String> _recentTranslatedChunks = [];
  final int _maxRecentChunks = 2; // Sliding window size

  // Long-term memory: A highly compressed running summary of the story
  String _runningSummary = '';
  
  // Track chunk count to trigger summary updates
  int _chunksProcessedSinceLastSummary = 0;
  final int _summaryUpdateInterval = 20; // Update summary every 20 chunks

  void addTranslatedChunk(String translatedText) {
    _recentTranslatedChunks.add(translatedText);
    if (_recentTranslatedChunks.length > _maxRecentChunks) {
      _recentTranslatedChunks.removeAt(0); // Slide the window
    }
    _chunksProcessedSinceLastSummary++;
  }

  bool get needsSummaryUpdate => _chunksProcessedSinceLastSummary >= _summaryUpdateInterval;

  void updateRunningSummary(String newSummary) {
    _runningSummary = newSummary;
    _chunksProcessedSinceLastSummary = 0;
  }

  String buildContextPrompt() {
    final buffer = StringBuffer();
    
    if (_runningSummary.isNotEmpty) {
      buffer.writeln('\n--- Story Context (Up to this point) ---');
      buffer.writeln(_runningSummary);
    }

    if (_recentTranslatedChunks.isNotEmpty) {
      buffer.writeln('\n--- Immediate Previous Text ---');
      buffer.writeln(_recentTranslatedChunks.join('\n\n'));
    }

    return buffer.toString();
  }
  
  void clear() {
    _recentTranslatedChunks.clear();
    _runningSummary = '';
    _chunksProcessedSinceLastSummary = 0;
  }
}
