import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/storage/local_storage_service.dart';
import '../../../../core/providers/storage_provider.dart';
import '../../domain/entities/app_settings.dart';

class SettingsNotifier extends StateNotifier<AppSettings> {
  final LocalStorageService _storage;

  SettingsNotifier(this._storage) : super(_storage.getSettings());

  Future<void> updateTheme(AppThemeMode mode) async {
    state = state.copyWith(themeMode: mode);
    await _storage.saveSettings(state);
  }

  Future<void> updateLocale(String locale) async {
    state = state.copyWith(locale: locale);
    await _storage.saveSettings(state);
  }

  Future<void> updateTranslationProfile(String profile) async {
    state = state.copyWith(translationProfile: profile);
    await _storage.saveSettings(state);
  }

  Future<void> updateChunkSize(int size) async {
    state = state.copyWith(chunkSize: size);
    await _storage.saveSettings(state);
  }

  Future<void> updateTemperature(double temp) async {
    state = state.copyWith(temperature: temp);
    await _storage.saveSettings(state);
  }

  Future<void> updateProviderPriority(List<String> priority) async {
    state = state.copyWith(providerPriority: priority);
    await _storage.saveSettings(state);
  }

  Future<void> toggleAutoSave(bool value) async {
    state = state.copyWith(autoSave: value);
    await _storage.saveSettings(state);
  }

  Future<void> toggleNotifications(bool value) async {
    state = state.copyWith(notifications: value);
    await _storage.saveSettings(state);
  }

  Future<void> toggleAutoOcr(bool value) async {
    state = state.copyWith(autoOcr: value);
    await _storage.saveSettings(state);
  }

  /// Marks onboarding as completed so user bypasses it next time
  Future<void> completeOnboarding() async {
    state = state.copyWith(onboardingCompleted: true);
    await _storage.saveSettings(state);
  }

  Future<void> toggleBackgroundTranslation(bool value) async {
    state = state.copyWith(backgroundTranslation: value);
    await _storage.saveSettings(state);
  }

  Future<void> updateDefaultExportFormat(String format) async {
    state = state.copyWith(defaultExportFormat: format);
    await _storage.saveSettings(state);
  }

  Future<void> updateSourceLanguage(String code) async {
    state = state.copyWith(sourceLanguage: code);
    await _storage.saveSettings(state);
  }

  Future<void> updateTargetLanguage(String code) async {
    state = state.copyWith(targetLanguage: code);
    await _storage.saveSettings(state);
  }

  Future<void> updateMangaFont(String font) async {
    state = state.copyWith(mangaFont: font);
    await _storage.saveSettings(state);
  }

  Future<void> updateLanguages(String source, String target) async {
    state = state.copyWith(sourceLanguage: source, targetLanguage: target);
    await _storage.saveSettings(state);
  }

  Future<void> updateGlobalSystemPrompt(String prompt) async {
    state = state.copyWith(globalSystemPrompt: prompt);
    await _storage.saveSettings(state);
  }

  Future<void> updateSecondaryProviderType(String type) async {
    state = state.copyWith(secondaryProviderType: type);
    await _storage.saveSettings(state);
  }

  Future<void> updateSecondaryApiKey(String key) async {
    state = state.copyWith(secondaryApiKey: key);
    await _storage.saveSettings(state);
  }

  Future<void> updateSecondaryModelId(String model) async {
    state = state.copyWith(secondaryModelId: model);
    await _storage.saveSettings(state);
  }

  Future<void> updateSecondaryBaseUrl(String url) async {
    state = state.copyWith(secondaryBaseUrl: url);
    await _storage.saveSettings(state);
  }

  Future<void> updateSecondaryProviderId(String id) async {
    state = state.copyWith(secondaryProviderId: id);
    await _storage.saveSettings(state);
  }

  Future<void> toggleIncludeTranslatorNote(bool value) async {
    state = state.copyWith(includeTranslatorNote: value);
    await _storage.saveSettings(state);
  }

  Future<void> toggleIncludeLiteraryAnalysis(bool value) async {
    state = state.copyWith(includeLiteraryAnalysis: value);
    await _storage.saveSettings(state);
  }

  Future<void> toggleIncludeGlossary(bool value) async {
    state = state.copyWith(includeGlossary: value);
    await _storage.saveSettings(state);
  }

  Future<void> reset() async {
    const defaults = AppSettings();
    state = defaults;
    await _storage.saveSettings(defaults);
  }
}

final settingsProvider = StateNotifierProvider<SettingsNotifier, AppSettings>((
  ref,
) {
  final storage = ref.watch(localStorageServiceProvider);
  return SettingsNotifier(storage);
});

/// Persisted custom directory for exported translations (optional override).
class ExportDirectoryNotifier extends StateNotifier<String?> {
  static const String _storageKey = 'custom_export_dir';
  final LocalStorageService _storage;

  ExportDirectoryNotifier(this._storage) : super(_loadInitial(_storage));

  static String? _loadInitial(LocalStorageService storage) {
    final val = storage.getString(_storageKey)?.trim();
    return (val == null || val.isEmpty) ? null : val;
  }

  Future<void> setDirectory(String? path) async {
    final cleaned = path?.trim();
    if (cleaned == null || cleaned.isEmpty) {
      state = null;
      await _storage.setString(_storageKey, '');
    } else {
      state = cleaned;
      await _storage.setString(_storageKey, cleaned);
    }
  }
}

final exportDirectoryProvider =
    StateNotifierProvider<ExportDirectoryNotifier, String?>((ref) {
  final storage = ref.watch(localStorageServiceProvider);
  return ExportDirectoryNotifier(storage);
});
