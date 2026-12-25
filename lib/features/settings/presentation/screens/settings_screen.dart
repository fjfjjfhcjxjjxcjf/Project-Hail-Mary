import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/services/export_storage_helper.dart';
import '../../domain/entities/app_settings.dart';
import '../providers/settings_provider.dart';

/// Top-bar ⚙️ Settings Screen: Export Folder & Theme (v2.0.0).
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final customExportDir = ref.watch(exportDirectoryProvider);
    final displayExportDir = (customExportDir != null &&
            customExportDir.isNotEmpty)
        ? ExportStorageHelper.formatDisplayPath(customExportDir)
        : ExportStorageHelper.formatDisplayPath(
            ExportStorageHelper.defaultPublicDirPath,
          );
    final colors = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('تنظیمات'),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'مسیر ذخیره فایل‌های خروجی',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    displayExportDir,
                    style: TextStyle(
                      color: colors.onSurfaceVariant,
                      fontSize: 12.5,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton.tonalIcon(
                          onPressed: () => _pickExportDirectory(context, ref),
                          icon: const Icon(Icons.folder_open_outlined, size: 18),
                          label: const Text('تغییر پوشه ذخیره'),
                        ),
                      ),
                      if (customExportDir != null &&
                          customExportDir.isNotEmpty) ...[
                        const SizedBox(width: 8),
                        OutlinedButton.icon(
                          onPressed: () async {
                            await ref
                                .read(exportDirectoryProvider.notifier)
                                .setDirectory(null);
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text(
                                    'مسیر پیش‌فرض Download/HailMary_Translations بازنشانی شد.',
                                  ),
                                ),
                              );
                            }
                          },
                          icon: const Icon(Icons.restore, size: 18),
                          label: const Text('پیش‌فرض'),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'ظاهر برنامه (Theme)',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                  ),
                  const SizedBox(height: 10),
                  SegmentedButton<AppThemeMode>(
                    segments: const [
                      ButtonSegment<AppThemeMode>(
                        value: AppThemeMode.system,
                        icon: Icon(Icons.brightness_auto_outlined, size: 16),
                        label: Text('سیستم', style: TextStyle(fontSize: 12)),
                      ),
                      ButtonSegment<AppThemeMode>(
                        value: AppThemeMode.dark,
                        icon: Icon(Icons.dark_mode_outlined, size: 16),
                        label: Text('تیره', style: TextStyle(fontSize: 12)),
                      ),
                      ButtonSegment<AppThemeMode>(
                        value: AppThemeMode.light,
                        icon: Icon(Icons.light_mode_outlined, size: 16),
                        label: Text('روشن', style: TextStyle(fontSize: 12)),
                      ),
                    ],
                    selected: {settings.themeMode},
                    onSelectionChanged: (sel) {
                      ref
                          .read(settingsProvider.notifier)
                          .updateTheme(sel.first);
                    },
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 28),
          Center(
            child: Column(
              children: [
                Icon(
                  Icons.auto_stories_rounded,
                  size: 32,
                  color: colors.primary.withOpacity(0.75),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Holkimanyus • Project Hail Mary',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                ),
                const SizedBox(height: 4),
                Text(
                  'v2.0.3',
                  style: TextStyle(
                    color: colors.onSurfaceVariant,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _pickExportDirectory(BuildContext context, WidgetRef ref) async {
    try {
      final selected = await FilePicker.platform.getDirectoryPath(
        dialogTitle: 'انتخاب پوشه ذخیره فایل‌های خروجی',
      );
      if (selected != null && selected.trim().isNotEmpty) {
        await ref
            .read(exportDirectoryProvider.notifier)
            .setDirectory(selected.trim());
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'پوشه خروجی تنظیم شد: ${ExportStorageHelper.formatDisplayPath(selected.trim())}',
              ),
            ),
          );
        }
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('خطا در انتخاب پوشه: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }
}
