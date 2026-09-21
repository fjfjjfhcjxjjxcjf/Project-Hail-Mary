import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/library_widgets.dart';
import '../../../translation/presentation/providers/ai_providers_provider.dart';
import '../../../translation/domain/entities/ai_provider.dart';
import '../providers/settings_provider.dart';
import '../../domain/entities/app_settings.dart';

/// Settings screen with antique library visual theme.
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);

    return Scaffold(
      backgroundColor: AppTheme.wood,
      appBar: AppBar(
        title: Text('Library Settings', style: AppTheme.titleStyle(size: 20)),
        backgroundColor: AppTheme.primary,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios, color: AppTheme.brass),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // ── Providers Section ──
          _SectionHeader(title: 'Translation Providers'),
          ParchmentCard(
            child: Column(
              children: [
                _SettingsTile(
                  icon: Icons.cloud,
                  title: 'Provider Management',
                  subtitle: 'Add, remove, or reorder AI providers',
                  onTap: () => context.push('/providers'),
                ),
                const Divider(color: AppTheme.parchmentDark),
                _SettingsTile(
                  icon: Icons.tune,
                  title: 'Translation Profile',
                  subtitle: settings.translationProfile.toUpperCase(),
                  onTap: () => _showProfilePicker(context, ref),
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
                const Divider(color: AppTheme.parchmentDark),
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
                  title: Text(
                    'Auto OCR',
                    style: AppTheme.bodyStyle(
                      size: 14,
                      color: AppTheme.textDark,
                    ),
                  ),
                  subtitle: Text(
                    'Automatically run OCR on scanned pages',
                    style: AppTheme.captionStyle(
                      size: 11,
                      color: AppTheme.textSecondary,
                    ),
                  ),
                  value: settings.autoOcr,
                  onChanged: (v) =>
                      ref.read(settingsProvider.notifier).toggleAutoOcr(v),
                  activeColor: AppTheme.accent,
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
                Icon(
                  Icons.auto_stories,
                  size: 32,
                  color: AppTheme.brass.withOpacity(0.6),
                ),
                const SizedBox(height: 8),
                Text(
                  'Holkimanyus',
                  style: AppTheme.headingStyle(size: 18, color: AppTheme.brass),
                ),
                Text(
                  'v6.13.0',
                  style: AppTheme.captionStyle(
                    size: 12,
                    color: AppTheme.textSecondary,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Your Private Library',
                  style: AppTheme.captionStyle(
                    size: 11,
                    color: AppTheme.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 32),
        ],
      ),
    );
  }

  void _showProfilePicker(BuildContext context, WidgetRef ref) {
    final profiles = [
      'casual',
      'balanced',
      'formal',
      'academic',
      'literary',
      'manga',
    ];
    showModalBottomSheet(
      context: context,
      backgroundColor: AppTheme.parchment,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 12),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: AppTheme.leatherLight,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Translation Profile',
              style: AppTheme.titleStyle(size: 18, color: AppTheme.textDark),
            ),
            const SizedBox(height: 8),
            ...profiles.map(
              (p) => ListTile(
                title: Text(
                  p.toUpperCase(),
                  style: AppTheme.bodyStyle(size: 14, color: AppTheme.textDark),
                ),
                onTap: () {
                  ref
                      .read(settingsProvider.notifier)
                      .updateTranslationProfile(p);
                  Navigator.pop(ctx);
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showThemePicker(BuildContext context, WidgetRef ref) {
    showModalBottomSheet(
      context: context,
      backgroundColor: AppTheme.parchment,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 12),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: AppTheme.leatherLight,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Theme',
              style: AppTheme.titleStyle(size: 18, color: AppTheme.textDark),
            ),
            ...AppThemeMode.values.map(
              (m) => ListTile(
                title: Text(
                  m.name.toUpperCase(),
                  style: AppTheme.bodyStyle(size: 14, color: AppTheme.textDark),
                ),
                onTap: () {
                  ref.read(settingsProvider.notifier).updateTheme(m);
                  Navigator.pop(ctx);
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showFontPicker(BuildContext context, WidgetRef ref) {
    final fonts = [
      'NotoSans',
      'NotoSerif',
      'OpenSans',
      'Roboto',
      'Lato',
      'ComicNeue',
    ];
    showModalBottomSheet(
      context: context,
      backgroundColor: AppTheme.parchment,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 12),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: AppTheme.leatherLight,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Manga Font',
              style: AppTheme.titleStyle(size: 18, color: AppTheme.textDark),
            ),
            ...fonts.map(
              (f) => ListTile(
                title: Text(
                  f,
                  style: AppTheme.bodyStyle(size: 14, color: AppTheme.textDark),
                ),
                onTap: () {
                  ref.read(settingsProvider.notifier).updateMangaFont(f);
                  Navigator.pop(ctx);
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showTargetLanguagePicker(BuildContext context, WidgetRef ref) {
    final languages = [
      ('English', 'en'),
      ('العربية', 'ar'),
      ('فارسی', 'fa'),
      ('French', 'fr'),
      ('German', 'de'),
      ('Japanese', 'ja'),
      ('Korean', 'ko'),
      ('Chinese (Simplified)', 'zh'),
      ('Russian', 'ru'),
      ('Spanish', 'es'),
    ];
    final currentLang = ref.read(settingsProvider).targetLanguage;
    showModalBottomSheet(
      context: context,
      backgroundColor: AppTheme.parchment,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 12),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: AppTheme.leatherLight,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Target Language',
              style: AppTheme.titleStyle(size: 18, color: AppTheme.textDark),
            ),
            ...languages.map(
              (l) => ListTile(
                title: Text(
                  l.$1,
                  style: AppTheme.bodyStyle(size: 14, color: AppTheme.textDark),
                ),
                trailing: l.$2 == currentLang
                    ? Icon(Icons.check, color: AppTheme.accent)
                    : null,
                onTap: () {
                  ref
                      .read(settingsProvider.notifier)
                      .updateTargetLanguage(l.$2);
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
      child: Text(
        title,
        style: AppTheme.titleStyle(size: 14, color: AppTheme.brass),
      ),
    );
  }
}

class _SettingsTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback? onTap;

  const _SettingsTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      leading: Icon(icon, color: AppTheme.accent, size: 22),
      title: Text(
        title,
        style: AppTheme.bodyStyle(size: 14, color: AppTheme.textDark),
      ),
      subtitle: Text(
        subtitle,
        style: AppTheme.captionStyle(size: 11, color: AppTheme.textSecondary),
      ),
      trailing: const Icon(
        Icons.chevron_right,
        color: AppTheme.leatherLight,
        size: 20,
      ),
      onTap: onTap,
    );
  }
}
