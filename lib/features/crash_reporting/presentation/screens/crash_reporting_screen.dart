import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../domain/services/crash_reporting_service.dart';

/// Screen to view crash history and report
class CrashReportingScreen extends ConsumerWidget {
  const CrashReportingScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final crashService = ref.watch(crashReportingServiceProvider);
    final crashes = crashService.getCrashHistory();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Crash Reports'),
        actions: [
          if (crashes.isNotEmpty)
            IconButton(
              icon: const Icon(Icons.delete_sweep),
              onPressed: () {
                crashService.clearCrashHistory();
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Crash history cleared')),
                  );
                }
              },
            ),
        ],
      ),
      body: crashes.isEmpty
          ? const Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.check_circle, size: 64, color: Colors.green),
                  SizedBox(height: 16),
                  Text(
                    'No crashes recorded',
                    style: TextStyle(fontSize: 18),
                  ),
                ],
              ),
            )
          : ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: crashes.length,
              itemBuilder: (context, index) {
                final crash = crashes[index];
                return Card(
                  margin: const EdgeInsets.only(bottom: 12),
                  child: ListTile(
                    leading: CircleAvatar(
                      backgroundColor: Colors.red.withOpacity(0.1),
                      child: const Icon(Icons.error, color: Colors.red),
                    ),
                    title: Text(crash.type.toUpperCase()),
                    subtitle: Text(
                      crash.message.length > 50
                          ? '${crash.message.substring(0, 50)}...'
                          : crash.message,
                    ),
                    trailing: Text(
                      '${crash.timestamp.day}/${crash.timestamp.month}/${crash.timestamp.year}',
                      style: const TextStyle(color: Colors.grey),
                    ),
                    onTap: () => _showCrashDetails(context, crashService, crash),
                  ),
                );
              },
            ),
    );
  }

  void _showCrashDetails(
    BuildContext context,
    CrashReportingService service,
    dynamic crash,
  ) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Crash Details'),
        content: SingleChildScrollView(
          child: Text(service.formatCrashReport(crash)),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
          ElevatedButton(
            onPressed: () async {
              await service.sendCrashReport(crash);
              if (context.mounted) {
                Navigator.pop(context);
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Crash report sent')),
                );
              }
            },
            child: const Text('Send Report'),
          ),
        ],
      ),
    );
  }
}
