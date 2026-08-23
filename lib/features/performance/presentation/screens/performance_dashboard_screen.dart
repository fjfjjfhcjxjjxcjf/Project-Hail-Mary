import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../domain/services/image_compressor.dart';
import '../../domain/services/caching_service.dart';
import '../../domain/services/background_translation_service.dart';
import '../../domain/services/memory_monitor.dart';

/// Performance Dashboard Screen
class PerformanceDashboardScreen extends ConsumerWidget {
  const PerformanceDashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final memoryStats = ref.watch(memoryStatusProvider);
    final memoryUsage = ref.watch(memoryUsageProvider);
    final cacheStats = ref.watch(cachingServiceProvider);
    final bgJobs = ref.watch(activeJobsCountProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Performance Dashboard'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: () => ref.read(memoryMonitorProvider).checkMemory(),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // Memory Section
          _buildSection(
            context,
            title: 'Memory Usage',
            icon: Icons.memory,
            children: [
              _buildMetricRow(
                context,
                label: 'Current Usage',
                value: '${memoryUsage} MB',
                status: _getMemoryStatus(memoryUsage),
              ),
              _buildMetricRow(
                context,
                label: 'Status',
                value: memoryStats.toUpperCase(),
                status: memoryStats,
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () => ref.read(memoryMonitorProvider).forceGC(),
                  icon: const Icon(Icons.cleaning_services),
                  label: const Text('Force Garbage Collection'),
                ),
              ),
            ],
          ),
          
          const SizedBox(height: 16),
          
          // Cache Section
          _buildSection(
            context,
            title: 'Translation Cache',
            icon: Icons.cache,
            children: [
              _buildMetricRow(
                context,
                label: 'Disk Size',
                value: '${cacheStats['diskSizeMB']} MB',
              ),
              _buildMetricRow(
                context,
                label: 'Cache Entries',
                value: cacheStats['memoryEntries'].toString(),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () async {
                    await ref.read(cachingServiceProvider).clear();
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Cache cleared')),
                      );
                    }
                  },
                  icon: const Icon(Icons.delete_sweep),
                  label: const Text('Clear Cache'),
                ),
              ),
            ],
          ),
          
          const SizedBox(height: 16),
          
          // Background Jobs Section
          _buildSection(
            context,
            title: 'Background Jobs',
            icon: Icons.hourglass_empty,
            children: [
              _buildMetricRow(
                context,
                label: 'Active Jobs',
                value: '$bgJobs / 2',
              ),
              const SizedBox(height: 12),
              const Text(
                'Background translations run when the app is in the foreground.',
                style: TextStyle(color: Colors.grey, fontSize: 12),
              ),
            ],
          ),
          
          const SizedBox(height: 16),
          
          // Image Compression Section
          _buildSection(
            context,
            title: 'Image Compression',
            icon: Icons.image,
            children: [
              const Text(
                'Images are automatically compressed before processing.',
                style: TextStyle(fontSize: 14),
              ),
              const SizedBox(height: 8),
              const Text(
                '• Max dimensions: 1920x1920',
                style: TextStyle(fontSize: 12, color: Colors.grey),
              ),
              const Text(
                '• Quality: 80%',
                style: TextStyle(fontSize: 12, color: Colors.grey),
              ),
              const Text(
                '• Format: JPEG',
                style: TextStyle(fontSize: 12, color: Colors.grey),
              ),
            ],
          ),
          
          const SizedBox(height: 16),
          
          // Tips Section
          _buildSection(
            context,
            title: 'Performance Tips',
            icon: Icons.lightbulb,
            children: [
              _buildTip('Close unused apps to free memory'),
              _buildTip('Use Wi-Fi for large translations'),
              _buildTip('Clear cache regularly if storage is low'),
              _buildTip('Reduce image quality for faster processing'),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSection(
    BuildContext context, {
    required String title,
    required IconData icon,
    required List<Widget> children,
  }) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, color: Theme.of(context).colorScheme.primary),
                const SizedBox(width: 8),
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
            const Divider(),
            ...children,
          ],
        ),
      ),
    );
  }

  Widget _buildMetricRow(
    BuildContext context, {
    required String label,
    required String value,
    String? status,
  }) {
    Color statusColor;
    switch (status) {
      case 'normal':
        statusColor = Colors.green;
        break;
      case 'warning':
        statusColor = Colors.orange;
        break;
      case 'critical':
        statusColor = Colors.red;
        break;
      default:
        statusColor = Theme.of(context).textTheme.bodyMedium?.color ?? Colors.black;
    }

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(color: Colors.grey)),
          Row(
            children: [
              if (status != null)
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: statusColor,
                    shape: BoxShape.circle,
                  ),
                ),
              const SizedBox(width: 8),
              Text(value, style: const TextStyle(fontWeight: FontWeight.w500)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildTip(String tip) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          const Icon(Icons.check_circle, size: 16, color: Colors.green),
          const SizedBox(width: 8),
          Text(tip, style: const TextStyle(fontSize: 14)),
        ],
      ),
    );
  }

  String _getMemoryStatus(int usageMB) {
    if (usageMB > 400) return 'critical';
    if (usageMB > 200) return 'warning';
    return 'normal';
  }
}

/// Provider for cache service
final cachingServiceProvider = Provider<CachingService>((ref) {
  return CachingService();
});

/// Provider for image compressor
final imageCompressorProvider = Provider<ImageCompressor>((ref) {
  return ImageCompressor();
});
