import '../../../../core/l10n/smart_matter_strings.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/app_locale_controller.dart';
import '../../../../core/l10n/app_strings.dart';
import '../../../../core/services/export_storage_helper.dart';
import '../../domain/entities/app_settings.dart';
import '../providers/settings_provider.dart';

/// Top-bar ⚙️ Settings Screen: App Language, Export Folder & Theme.
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final localeState = ref.watch(appLocaleControllerProvider);
    final s = AppStrings(localeState.languageCode);
    final customExportDir = ref.watch(exportDirectoryProvider);
    final displayExportDir = (customExportDir != null &&
            customExportDir.isNotEmpty)
        ? ExportStorageHelper.formatDisplayPath(customExportDir)
        : ExportStorageHelper.formatDisplayPath(
            ExportStorageHelper.defaultPublicDirPath,
          );
    final colors = Theme.of(context).colorScheme;

    return Directionality(
      textDirection: localeState.textDirection,
      child: Scaffold(
        appBar: AppBar(
          title: Text(s.settingsTitle),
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
                    Text(
                      s.appLanguageTitle,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      s.appLanguageSubtitle,
                      style: TextStyle(
                        color: colors.onSurfaceVariant,
                        fontSize: 12.5,
                      ),
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      value: localeState.languageCode,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        prefixIcon: Icon(Icons.language_rounded, size: 19),
                        isDense: true,
                      ),
                      items: AppLocaleController.supportedLanguages
                          .map(
                            (lang) => DropdownMenuItem<String>(
                              value: lang.code,
                              child: Text(
                                lang.displayLabel,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          )
                          .toList(),
                      onChanged: (code) {
                        if (code != null) {
                          ref
                              .read(appLocaleControllerProvider.notifier)
                              .setLanguage(code);
                        }
                      },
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
                    Text(
                      s.exportFolderTitle,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                      ),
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
                            onPressed: () =>
                                _pickExportDirectory(context, ref, s),
                            icon: const Icon(
                              Icons.folder_open_outlined,
                              size: 18,
                            ),
                            label: Text(s.changeExportFolder),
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
                                  SnackBar(
                                    content: Text(s.defaultFolderResetMsg),
                                  ),
                                );
                              }
                            },
                            icon: const Icon(Icons.restore, size: 18),
                            label: Text(s.defaultBtn),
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
                    Text(
                      s.themeTitle,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                      ),
                    ),
                    const SizedBox(height: 10),
                    SegmentedButton<AppThemeMode>(
                      segments: [
                        ButtonSegment<AppThemeMode>(
                          value: AppThemeMode.system,
                          icon: const Icon(
                            Icons.brightness_auto_outlined,
                            size: 16,
                          ),
                          label: Text(
                            s.themeSystem,
                            style: const TextStyle(fontSize: 12),
                          ),
                        ),
                        ButtonSegment<AppThemeMode>(
                          value: AppThemeMode.dark,
                          icon: const Icon(Icons.dark_mode_outlined, size: 16),
                          label: Text(
                            s.themeDark,
                            style: const TextStyle(fontSize: 12),
                          ),
                        ),
                        ButtonSegment<AppThemeMode>(
                          value: AppThemeMode.light,
                          icon: const Icon(Icons.light_mode_outlined, size: 16),
                          label: Text(
                            s.themeLight,
                            style: const TextStyle(fontSize: 12),
                          ),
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

          Builder(
            builder: (context) {
              final ms = SmartMatterStrings.of(Localizations.localeOf(context).languageCode);
              return Card(
                margin: const EdgeInsets.symmetric(vertical: 8),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        ms.secondaryKeyTitle,
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        ms.secondaryKeyDesc,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        initialValue: settings.secondaryProviderId,
                        decoration: InputDecoration(
                          labelText: ms.secondaryKeyTitle,
                          border: const OutlineInputBorder(),
                          isDense: true,
                        ),
                        onChanged: (val) => ref
                            .read(settingsProvider.notifier)
                            .updateSecondaryProviderId(val.trim()),
                      ),
                      const Divider(height: 24),
                      Text(
                        ms.extrasSectionTitle,
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                      ),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(ms.includeTranslatorNoteLabel),
                        value: settings.includeTranslatorNote,
                        onChanged: (v) => ref
                            .read(settingsProvider.notifier)
                            .toggleIncludeTranslatorNote(v),
                      ),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(ms.includeLiteraryAnalysisLabel),
                        value: settings.includeLiteraryAnalysis,
                        onChanged: (v) => ref
                            .read(settingsProvider.notifier)
                            .toggleIncludeLiteraryAnalysis(v),
                      ),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(ms.includeGlossaryLabel),
                        value: settings.includeGlossary,
                        onChanged: (v) => ref
                            .read(settingsProvider.notifier)
                            .toggleIncludeGlossary(v),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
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
                    'v1.0.2',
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
      ),
    );
  }

  Future<void> _pickExportDirectory(
    BuildContext context,
    WidgetRef ref,
    AppStrings s,
  ) async {
    try {
      final selected = await FilePicker.platform.getDirectoryPath(
        dialogTitle: s.pickFolderDialogTitle,
      );
      if (selected != null && selected.trim().isNotEmpty) {
        await ref
            .read(exportDirectoryProvider.notifier)
            .setDirectory(selected.trim());
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                '${s.exportFolderSetPrefix} ${ExportStorageHelper.formatDisplayPath(selected.trim())}',
              ),
            ),
          );
        }
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('${s.exportFolderErrorPrefix} $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }
}
