import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:file_picker/file_picker.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/services/export_storage_helper.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/library_widgets.dart';
import '../../../translation/presentation/providers/ai_providers_provider.dart';
import '../../../translation/domain/entities/ai_provider.dart';
import '../providers/settings_provider.dart';
import '../../domain/entities/app_settings.dart';
import '../../../../main.dart'; // For navigationIndexProvider

/// Settings screen — modern dark theme with AppTheme colors throughout.
/// All tile onTap handlers are wired to their respective route/state updates.
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final customExportDir = ref.watch(exportDirectoryProvider);
    final displayExportDir = (customExportDir != null && customExportDir.isNotEmpty)
        ? ExportStorageHelper.formatDisplayPath(customExportDir)
        : ExportStorageHelper.formatDisplayPath(ExportStorageHelper.defaultPublicDirPath);

    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        title: Text('Library Settings', style: AppTheme.titleStyle(size: 20)),
        backgroundColor: AppTheme.background,
        foregroundColor: AppTheme.textPrimary,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios, color: AppTheme.accent),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // ── Translation Settings Section ──
          _SectionHeader(title: 'Translation Settings'),
          ParchmentCard(
            child: Column(
              children: [
                _SettingsTile(
                  icon: Icons.cloud,
                  title: 'Provider Management',
                  subtitle: 'Add, remove, or reorder AI providers',
                  onTap: () => ref.read(navigationIndexProvider.notifier).setState(2),
                ),
                const Divider(color: AppTheme.borderSubtle),
                ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                  leading: Icon(Icons.edit_note, color: AppTheme.accent, size: 22),
                  title: Text('Global System Prompt', style: AppTheme.bodyStyle(size: 14, color: AppTheme.textPrimary)),
                  subtitle: Text(
                    settings.globalSystemPrompt.isNotEmpty
                        ? (settings.globalSystemPrompt.length > 30
                            ? '${settings.globalSystemPrompt.substring(0, 30)}...'
                            : settings.globalSystemPrompt)
                        : 'Not set — click to configure',
                    style: AppTheme.captionStyle(size: 11, color: AppTheme.textSecondary),
                  ),
                  onTap: () => _showGlobalSystemPromptEditor(context, ref),
                  trailing: const Icon(Icons.chevron_right, color: AppTheme.textMuted),
                ),
              ],
            ),
          ),

          const SizedBox(height: 16),

          // ── Appearance Section ──
          _SectionHeader(title: 'Appearance'),
          ParchmentCard(
            child: Column(
              children: [
                _SettingsTile(
                  icon: Icons.dark_mode,
                  title: 'Theme',
                  subtitle: settings.themeMode.name.toUpperCase(),
                  onTap: () => _showThemePicker(context, ref),
                ),
                const Divider(color: AppTheme.borderSubtle),
                _SettingsTile(
                  icon: Icons.translate,
                  title: 'Target Language',
                  subtitle: settings.targetLanguage.toUpperCase(),
                  onTap: () => _showTargetLanguagePicker(context, ref),
                ),
              ],
            ),
          ),

          const SizedBox(height: 16),

          // ── Document Processing Section ──
          _SectionHeader(title: 'Document Processing'),
          ParchmentCard(
            child: Column(
              children: [
                SwitchListTile(
                  title: Text('Auto OCR', style: AppTheme.bodyStyle(size: 14, color: AppTheme.textPrimary)),
                  subtitle: Text('Automatically run OCR on scanned pages', style: AppTheme.captionStyle(size: 11, color: AppTheme.textSecondary)),
                  value: settings.autoOcr,
                  onChanged: (v) => ref.read(settingsProvider.notifier).toggleAutoOcr(v),
                  activeColor: AppTheme.accent,
                ),
                const Divider(color: AppTheme.borderSubtle),
                ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                  leading: Icon(Icons.folder_outlined, color: AppTheme.accent, size: 22),
                  title: Text(
                    'مسیر ذخیره فایل‌های خروجی (Export Directory)',
                    style: AppTheme.bodyStyle(size: 14, color: AppTheme.textPrimary),
                  ),
                  subtitle: Text(
                    displayExportDir,
                    style: AppTheme.captionStyle(size: 11, color: AppTheme.textSecondary),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (customExportDir != null && customExportDir.isNotEmpty)
                        IconButton(
                          icon: const Icon(Icons.restore, color: AppTheme.textMuted, size: 18),
                          tooltip: 'بازگشت به مسیر پیش‌فرض',
                          onPressed: () async {
                            await ref.read(exportDirectoryProvider.notifier).setDirectory(null);
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text('مسیر ذخیره به Download/HailMary_Translations بازگردانده شد'),
                                ),
                              );
                            }
                          },
                        ),
                      const Icon(Icons.chevron_right, color: AppTheme.textMuted, size: 20),
                    ],
                  ),
                  onTap: () => _pickExportDirectory(context, ref),
                ),
              ],
            ),
          ),

          const SizedBox(height: 16),

          // ── Manga Section ──
          _SectionHeader(title: 'Manga / Image'),
          ParchmentCard(
            child: Column(
              children: [
                _SettingsTile(
                  icon: Icons.font_download,
                  title: 'Manga Font',
                  subtitle: settings.mangaFont,
                  onTap: () => _showFontPicker(context, ref),
                ),
              ],
            ),
          ),

          const SizedBox(height: 16),

          // ── About ──
          const BrassOrnament(),
          const SizedBox(height: 12),
          Center(
            child: Column(
              children: [
                Icon(Icons.auto_stories, size: 32, color: AppTheme.accent.withOpacity(0.6)),
                const SizedBox(height: 8),
                Text('Holkimanyus', style: AppTheme.headingStyle(size: 18, color: AppTheme.accent)),
                Text('v1.0.27', style: AppTheme.captionStyle(size: 12, color: AppTheme.textSecondary)),
                const SizedBox(height: 4),
                Text('Your Private Library', style: AppTheme.captionStyle(size: 11, color: AppTheme.textSecondary)),
              ],
            ),
          ),
          const SizedBox(height: 32),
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
        await ref.read(exportDirectoryProvider.notifier).setDirectory(selected.trim());
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'مسیر ذخیره به‌روزرسانی شد: ${ExportStorageHelper.formatDisplayPath(selected.trim())}',
              ),
              backgroundColor: const Color(0xFF2E7D32),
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

  void _showGlobalSystemPromptEditor(BuildContext context, WidgetRef ref) {
    final currentSettings = ref.read(settingsProvider);
    final controller = TextEditingController(text: currentSettings.globalSystemPrompt);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.surface,
        title: Text('Global System Prompt', style: AppTheme.titleStyle(size: 16)),
        content: TextField(
          controller: controller,
          maxLines: 8,
          decoration: const InputDecoration(
            hintText: 'e.g., You are a professional translator...',
            alignLabelWithHint: true,
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            onPressed: () {
              ref.read(settingsProvider.notifier).updateGlobalSystemPrompt(controller.text.trim());
              Navigator.pop(ctx);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  void _showProfilePicker(BuildContext context, WidgetRef ref) {
    final profiles = ['casual', 'balanced', 'formal', 'academic', 'literary', 'manga'];
    showModalBottomSheet(
      context: context,
      backgroundColor: AppTheme.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 12),
            Container(width: 40, height: 4, decoration: BoxDecoration(color: AppTheme.border, borderRadius: BorderRadius.circular(2))),
            const SizedBox(height: 16),
            Text('Translation Profile', style: AppTheme.titleStyle(size: 18, color: AppTheme.textPrimary)),
            const SizedBox(height: 8),
            ...profiles.map((p) => ListTile(
              title: Text(p.toUpperCase(), style: AppTheme.bodyStyle(size: 14, color: AppTheme.textPrimary)),
              onTap: () {
                ref.read(settingsProvider.notifier).updateTranslationProfile(p);
                Navigator.pop(ctx);
              },
            )),
          ],
        ),
      ),
    );
  }

  void _showThemePicker(BuildContext context, WidgetRef ref) {
    showModalBottomSheet(
      context: context,
      backgroundColor: AppTheme.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 12),
            Container(width: 40, height: 4, decoration: BoxDecoration(color: AppTheme.border, borderRadius: BorderRadius.circular(2))),
            const SizedBox(height: 16),
            Text('Theme', style: AppTheme.titleStyle(size: 18, color: AppTheme.textPrimary)),
            ...AppThemeMode.values.map((m) => ListTile(
              title: Text(m.name.toUpperCase(), style: AppTheme.bodyStyle(size: 14, color: AppTheme.textPrimary)),
              onTap: () {
                ref.read(settingsProvider.notifier).updateTheme(m);
                Navigator.pop(ctx);
              },
            )),
          ],
        ),
      ),
    );
  }

  void _showFontPicker(BuildContext context, WidgetRef ref) {
    final fonts = ['NotoSans', 'NotoSerif', 'OpenSans', 'Roboto', 'Lato', 'ComicNeue'];
    showModalBottomSheet(
      context: context,
      backgroundColor: AppTheme.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 12),
            Container(width: 40, height: 4, decoration: BoxDecoration(color: AppTheme.border, borderRadius: BorderRadius.circular(2))),
            const SizedBox(height: 16),
            Text('Manga Font', style: AppTheme.titleStyle(size: 18, color: AppTheme.textPrimary)),
            const SizedBox(height: 8),
            ...fonts.map((f) => ListTile(
              title: Text(f, style: AppTheme.bodyStyle(size: 14, color: AppTheme.textPrimary)),
              onTap: () {
                ref.read(settingsProvider.notifier).updateMangaFont(f);
                Navigator.pop(ctx);
              },
            )),
          ],
        ),
      ),
    );
  }

  void _showTargetLanguagePicker(BuildContext context, WidgetRef ref) {
    final languages = [
      ('English', 'en'), ('العربية', 'ar'), ('فارسی', 'fa'),
      ('French', 'fr'), ('German', 'de'), ('Japanese', 'ja'),
      ('Korean', 'ko'), ('Chinese (Simplified)', 'zh'),
      ('Russian', 'ru'), ('Spanish', 'es'),
    ];
    final currentLang = ref.read(settingsProvider).targetLanguage;
    showModalBottomSheet(
      context: context,
      backgroundColor: AppTheme.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 12),
            Container(width: 40, height: 4, decoration: BoxDecoration(color: AppTheme.border, borderRadius: BorderRadius.circular(2))),
            const SizedBox(height: 16),
            Text('Target Language', style: AppTheme.titleStyle(size: 18, color: AppTheme.textPrimary)),
            const SizedBox(height: 8),
            ...languages.map(
              (l) => ListTile(
                title: Text(l.$1, style: AppTheme.bodyStyle(size: 14, color: AppTheme.textPrimary)),
                trailing: l.$2 == currentLang ? Icon(Icons.check, color: AppTheme.accent) : null,
                onTap: () {
                  ref.read(settingsProvider.notifier).updateTargetLanguage(l.$2);
                  Navigator.pop(ctx);
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final String title;
  const _SectionHeader({required this.title});
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 8),
      child: Text(title, style: AppTheme.titleStyle(size: 14, color: AppTheme.accent)),
    );
  }
}

class _SettingsTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback? onTap;
  const _SettingsTile({required this.icon, required this.title, required this.subtitle, this.onTap});
  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      leading: Icon(icon, color: AppTheme.accent, size: 22),
      title: Text(title, style: AppTheme.bodyStyle(size: 14, color: AppTheme.textPrimary)),
      subtitle: Text(subtitle, style: AppTheme.captionStyle(size: 11, color: AppTheme.textSecondary)),
      trailing: const Icon(Icons.chevron_right, color: AppTheme.textMuted, size: 20),
      onTap: onTap,
    );
  }
}
