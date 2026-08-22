import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../domain/entities/translation_progress.dart';
import '../providers/translation_state_provider.dart';

/// Widget to display translation progress
class TranslationProgressWidget extends ConsumerWidget {
  final String jobId;
  final bool showDetails;

  const TranslationProgressWidget({
    super.key,
    required this.jobId,
    this.showDetails = true,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final progress = ref.watch(translationProgressProvider(jobId));
    
    if (progress == null) {
      return const SizedBox.shrink();
    }

    return _buildProgressCard(context, progress);
  }

  Widget _buildProgressCard(BuildContext context, TranslationProgress progress) {
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header
            Row(
              children: [
                _buildStatusIcon(progress),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        progress.documentName,
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 16,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      if (showDetails)
                        Text(
                          _getStatusText(progress),
                          style: TextStyle(
                            color: Theme.of(context).textTheme.bodySmall?.color,
                            fontSize: 12,
                          ),
                        ),
                    ],
                  ),
                ),
                _buildActionButtons(context, progress),
              ],
            ),
            const SizedBox(height: 16),
            
            // Progress Bar
            if (progress.isInProgress || progress.eventType == ProgressEventType.starting)
              _buildProgressBar(context, progress),
            
            const SizedBox(height: 12),
            
            // Details
            if (showDetails && progress.isInProgress)
              _buildProgressDetails(progress),
            
            // Error Message
            if (progress.isError && progress.errorMessage.isNotEmpty)
              _buildErrorMessage(context, progress.errorMessage),
            
            // Action Buttons
            if (progress.canRetry)
              _buildRetryButton(context, progress),
          ],
        ),
      ),
    );
  }

  Widget _buildStatusIcon(TranslationProgress progress) {
    Color color;
    IconData icon;

    if (progress.isCompleted) {
      color = Colors.green;
      icon = Icons.check_circle;
    } else if (progress.isError) {
      color = Colors.red;
      icon = Icons.error;
    } else if (progress.isCancelled) {
      color = Colors.grey;
      icon = Icons.cancel;
    } else if (progress.isInProgress) {
      color = Theme.of(context).colorScheme.primary;
      icon = Icons.sync;
    } else {
      color = Colors.grey;
      icon = Icons.hourglass_empty;
    }

    return CircleAvatar(
      backgroundColor: color.withOpacity(0.1),
      radius: 16,
      child: Icon(icon, color: color, size: 20),
    );
  }

  String _getStatusText(TranslationProgress progress) {
    if (progress.isCompleted) return 'Completed';
    if (progress.isError) return 'Error';
    if (progress.isCancelled) return 'Cancelled';
    if (progress.isInProgress) {
      final chunks = progress.totalChunks > 0 
          ? '${progress.completedChunks}/${progress.totalChunks} chunks'
          : '';
      return 'Translating... $chunks';
    }
    return 'Starting...';
  }

  Widget _buildProgressBar(BuildContext context, TranslationProgress progress) {
    return Column(
      children: [
        LinearProgressIndicator(
          value: progress.percentage / 100,
          backgroundColor: Theme.of(context).colorScheme.surfaceVariant,
          valueColor: AlwaysStoppedAnimation<Color>(
            Theme.of(context).colorScheme.primary,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          '${progress.percentage.toStringAsFixed(1)}%',
          style: TextStyle(
            color: Theme.of(context).textTheme.bodySmall?.color,
            fontSize: 12,
          ),
        ),
      ],
    );
  }

  Widget _buildProgressDetails(TranslationProgress progress) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          'Chunk: ${progress.currentChunk.isEmpty ? 'N/A' : progress.currentChunk.substring(0, progress.currentChunk.length.clamp(0, 30))}${progress.currentChunk.length > 30 ? '...' : ''}',
          style: const TextStyle(fontSize: 12),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        Text(
          '${progress.completedChunks}/${progress.totalChunks}',
          style: const TextStyle(fontSize: 12),
        ),
      ],
    );
  }

  Widget _buildErrorMessage(BuildContext context, String message) {
    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.red.shade50,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.red.shade200),
      ),
      child: Row(
        children: [
          Icon(Icons.error_outline, color: Colors.red.shade700, size: 20),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: TextStyle(color: Colors.red.shade900, fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRetryButton(BuildContext context, TranslationProgress progress) {
    return SizedBox(
      width: double.infinity,
      child: OutlinedButton.icon(
        onPressed: () {
          // Retry logic will be handled by the parent
        },
        icon: const Icon(Icons.refresh),
        label: const Text('Retry'),
        style: OutlinedButton.styleFrom(
          foregroundColor: Colors.blue,
        ),
      ),
    );
  }

  Widget _buildActionButtons(BuildContext context, TranslationProgress progress) {
    if (progress.isInProgress) {
      return IconButton(
        icon: const Icon(Icons.stop, color: Colors.red),
        onPressed: () {
          // Cancel translation
        },
        tooltip: 'Cancel',
      );
    }
    return const SizedBox.shrink();
  }
}

/// Stream provider for progress updates
final translationProgressStreamProvider = StreamProvider.family<TranslationProgress, String>((ref, jobId) {
  final tracker = ref.watch(translationProgressTrackerProvider);
  return tracker.getJobProgressStream(jobId);
});

/// Single progress provider
final translationProgressProvider = Provider.family<TranslationProgress?, String>((ref, jobId) {
  final tracker = ref.watch(translationProgressTrackerProvider);
  return tracker.getProgress(jobId);
});
