import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../domain/entities/translation_progress.dart';
import '../providers/translation_state_provider.dart';

/// Translation History Screen
class TranslationHistoryScreen extends ConsumerWidget {
  const TranslationHistoryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final allProgress = ref.watch(allTranslationProgressProvider);
    final sortedProgress = allProgress.entries
        .where((e) => e.value.isCompleted || e.value.isError || e.value.isCancelled)
        .toList()
      ..sort((a, b) => (b.value.endTime ?? DateTime.now()).compareTo(
            a.value.endTime ?? DateTime.now()));

    return Scaffold(
      appBar: AppBar(
        title: const Text('Translation History'),
        actions: [
          if (allProgress.isNotEmpty)
            IconButton(
              icon: const Icon(Icons.delete_sweep),
              onPressed: () => _confirmClearHistory(context, ref),
              tooltip: 'Clear History',
            ),
        ],
      ),
      body: sortedProgress.isEmpty
          ? _buildEmptyState(context)
          : ListView.builder(
              padding: const EdgeInsets.symmetric(vertical: 8),
              itemCount: sortedProgress.length,
              itemBuilder: (context, index) {
                final entry = sortedProgress[index];
                return _buildHistoryItem(context, ref, entry.value);
              },
            ),
    );
  }

  Widget _buildEmptyState(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.history, size: 64, color: Colors.grey),
          const SizedBox(height: 16),
          const Text(
            'No translation history',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w500),
          ),
          const SizedBox(height: 8),
          const Text(
            'Completed translations will appear here',
            style: TextStyle(color: Colors.grey),
          ),
        ],
      ),
    );
  }

  Widget _buildHistoryItem(BuildContext context, WidgetRef ref, TranslationProgress progress) {
    final isCompleted = progress.isCompleted;
    final isError = progress.isError;
    final isCancelled = progress.isCancelled;

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: isCompleted
              ? Colors.green.shade100
              : isError
                  ? Colors.red.shade100
                  : Colors.orange.shade100,
          child: Icon(
            isCompleted
                ? Icons.check
                : isError
                    ? Icons.error
                    : Icons.cancel,
            color: isCompleted
                ? Colors.green.shade800
                : isError
                    ? Colors.red.shade800
                    : Colors.orange.shade800,
          ),
        ),
        title: Text(
          progress.documentName,
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${progress.completedChunks}/${progress.totalChunks} chunks',
              style: const TextStyle(fontSize: 12),
            ),
            if (progress.endTime != null)
              Text(
                _formatDateTime(progress.endTime!),
                style: TextStyle(
                  color: Theme.of(context).textTheme.bodySmall?.color,
                  fontSize: 12,
                ),
              ),
            if (isError && progress.errorMessage.isNotEmpty)
              Text(
                progress.errorMessage,
                style: const TextStyle(color: Colors.red, fontSize: 12),
              ),
          ],
        ),
        trailing: Icon(
          Icons.chevron_right,
          color: Theme.of(context).textTheme.bodySmall?.color,
        ),
        onTap: () => _showProgressDetails(context, progress),
      ),
    );
  }

  void _showProgressDetails(BuildContext context, TranslationProgress progress) {
    showModalBottomSheet(
      context: context,
      builder: (ctx) => _ProgressDetailsSheet(progress: progress),
    );
  }

  void _confirmClearHistory(BuildContext context, WidgetRef ref) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Clear History'),
        content: const Text('Are you sure you want to clear all translation history?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () {
              // Clear all progress
              final tracker = ref.read(translationProgressTrackerProvider);
              tracker.dispose();
              Navigator.pop(ctx);
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('History cleared')),
              );
            },
            child: const Text('Clear'),
          ),
        ],
      ),
    );
  }

  String _formatDateTime(DateTime dateTime) {
    return '${dateTime.day}/${dateTime.month}/${dateTime.year} ${dateTime.hour}:${dateTime.minute.toString().padLeft(2, '0')}';
  }
}

/// Progress Details Sheet
class _ProgressDetailsSheet extends StatelessWidget {
  final TranslationProgress progress;

  const _ProgressDetailsSheet({required this.progress});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
        left: 16,
        right: 16,
        top: 16,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            progress.documentName,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 16),
          
          _buildInfoRow('Status', _getStatusText()),
          _buildInfoRow('Chunks', '${progress.completedChunks}/${progress.totalChunks}'),
          _buildInfoRow('Progress', '${progress.percentage.toStringAsFixed(1)}%'),
          if (progress.startTime != null)
            _buildInfoRow('Started', _formatDateTime(progress.startTime!)),
          if (progress.endTime != null)
            _buildInfoRow('Completed', _formatDateTime(progress.endTime!)),
          if (progress.errorMessage.isNotEmpty)
            _buildErrorRow(progress.errorMessage),
          
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  String _getStatusText() {
    if (progress.isCompleted) return 'Completed';
    if (progress.isError) return 'Error';
    if (progress.isCancelled) return 'Cancelled';
    return 'Unknown';
  }

  Widget _buildInfoRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(color: Colors.grey)),
          Text(value, style: const TextStyle(fontWeight: FontWeight.w500)),
        ],
      ),
    );
  }

  Widget _buildErrorRow(String error) {
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Text(
        error,
        style: const TextStyle(color: Colors.red),
      ),
    );
  }

  String _formatDateTime(DateTime dateTime) {
    return '${dateTime.day}/${dateTime.month}/${dateTime.year} ${dateTime.hour}:${dateTime.minute.toString().padLeft(2, '0')}';
  }
}
