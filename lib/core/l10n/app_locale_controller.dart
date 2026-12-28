import 'dart:ui';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/languages.dart';
import '../services/workspace_prefs_provider.dart' show sharedPreferencesProvider;

/// Metadata for a supported application UI language.
class AppUiLanguage {
  final String code;
  final String nativeName;
  final String englishName;
  final bool isRtl;

  const AppUiLanguage({
    required this.code,
    required this.nativeName,
    required this.englishName,
    required this.isRtl,
  });

  String get displayLabel =>
      nativeName == englishName ? nativeName : '$nativeName ($englishName)';
}

/// Immutable UI locale & first-launch onboarding state.
class AppLocaleState {
  final String languageCode;
  final bool hasSeenOnboarding;

  const AppLocaleState({
    this.languageCode = 'en',
    this.hasSeenOnboarding = false,
  });

  Locale get locale => Locale(languageCode);

  bool get isRtl => AppLocaleController.isRtlLanguage(languageCode);

  TextDirection get textDirection =>
      isRtl ? TextDirection.rtl : TextDirection.ltr;

  AppUiLanguage get activeLanguage =>
      AppLocaleController.languageByCode(languageCode);

  AppLocaleState copyWith({
    String? languageCode,
    bool? hasSeenOnboarding,
  }) {
    return AppLocaleState(
      languageCode: languageCode ?? this.languageCode,
      hasSeenOnboarding: hasSeenOnboarding ?? this.hasSeenOnboarding,
    );
  }
}

/// SharedPreferences-backed controller for global app UI language (i18n),
/// RTL/LTR directionality, and one-time onboarding state (`has_seen_onboarding`).
///
/// Deliberately isolated from [WorkspacePrefsNotifier] and translation checkpoints
/// so switching UI language never touches API keys, custom prompts, or job progress.
class AppLocaleController extends StateNotifier<AppLocaleState> {
  static const String prefsLocaleKey = 'app_ui_locale';
  static const String prefsOnboardingKey = 'has_seen_onboarding';

  static const List<AppUiLanguage> supportedLanguages = [
    AppUiLanguage(
      code: 'en',
      nativeName: 'English',
      englishName: 'English',
      isRtl: false,
    ),
    AppUiLanguage(
      code: 'fa',
      nativeName: 'فارسی',
      englishName: 'Persian',
      isRtl: true,
    ),
    AppUiLanguage(
      code: 'ar',
      nativeName: 'العربية',
      englishName: 'Arabic',
      isRtl: true,
    ),
    AppUiLanguage(
      code: 'de',
      nativeName: 'Deutsch',
      englishName: 'German',
      isRtl: false,
    ),
    AppUiLanguage(
      code: 'fr',
      nativeName: 'Français',
      englishName: 'French',
      isRtl: false,
    ),
    AppUiLanguage(
      code: 'es',
      nativeName: 'Español',
      englishName: 'Spanish',
      isRtl: false,
    ),
    AppUiLanguage(
      code: 'zh',
      nativeName: '中文',
      englishName: 'Chinese',
      isRtl: false,
    ),
    AppUiLanguage(
      code: 'ja',
      nativeName: '日本語',
      englishName: 'Japanese',
      isRtl: false,
    ),
    AppUiLanguage(
      code: 'ko',
      nativeName: '한국어',
      englishName: 'Korean',
      isRtl: false,
    ),
    AppUiLanguage(
      code: 'ru',
      nativeName: 'Русский',
      englishName: 'Russian',
      isRtl: false,
    ),
  ];

  SharedPreferences? _prefs;
  final Locale? _overrideDeviceLocale;
  bool _localeOverriddenByUser = false;
  bool _onboardingOverriddenByUser = false;

  AppLocaleController([
    SharedPreferences? initialPrefs,
    Locale? deviceLocale,
  ])  : _prefs = initialPrefs,
        _overrideDeviceLocale = deviceLocale,
        super(
          AppLocaleState(
            languageCode: detectDeviceLanguageCode(deviceLocale),
            hasSeenOnboarding: false,
          ),
        ) {
    if (_prefs != null) {
      _loadFromPrefs(_prefs!);
    } else {
      _initAsync();
    }
  }

  /// Returns `true` when [code] uses right-to-left UI layout (`fa`, `ar`, `ur`, `he`, `ps`, `ku`).
  static bool isRtlLanguage(String code) => Languages.isRtlCode(code);

  /// Normalizes any locale/code string to a supported UI code, defaulting to `'en'`.
  static String normalizeSupportedCode(String? rawCode) {
    final clean = (rawCode ?? '').trim().toLowerCase();
    if (clean.isEmpty) return 'en';
    final base = clean.split(RegExp(r'[-_]')).first;
    for (final lang in supportedLanguages) {
      if (lang.code == base) return lang.code;
    }
    return 'en';
  }

  /// Detects initial UI language from [overrideLocale] or platform locale,
  /// falling back cleanly to `'en'` for unsupported locales.
  static String detectDeviceLanguageCode([Locale? overrideLocale]) {
    try {
      final locale = overrideLocale ?? PlatformDispatcher.instance.locale;
      return normalizeSupportedCode(locale.languageCode);
    } catch (_) {
      return 'en';
    }
  }

  static AppUiLanguage languageByCode(String code) {
    final norm = normalizeSupportedCode(code);
    return supportedLanguages.firstWhere(
      (l) => l.code == norm,
      orElse: () => supportedLanguages.first,
    );
  }

  Future<void> _initAsync() async {
    final prefs = await SharedPreferences.getInstance();
    _prefs = prefs;
    _loadFromPrefs(prefs);
  }

  Future<SharedPreferences> _ensurePrefs() async {
    return _prefs ??= await SharedPreferences.getInstance();
  }

  void _loadFromPrefs(SharedPreferences prefs) {
    final savedCode = prefs.getString(prefsLocaleKey);
    final nextCode = _localeOverriddenByUser
        ? state.languageCode
        : (savedCode != null && savedCode.trim().isNotEmpty
            ? normalizeSupportedCode(savedCode)
            : detectDeviceLanguageCode(_overrideDeviceLocale));

    final nextSeen = _onboardingOverriddenByUser
        ? state.hasSeenOnboarding
        : (() {
          final raw = prefs.get(prefsOnboardingKey);
          if (raw is bool) return raw;
          if (raw is String) return raw.toLowerCase() == 'true';
          return false;
        })();

    state = AppLocaleState(
      languageCode: nextCode,
      hasSeenOnboarding: nextSeen,
    );
  }

  /// Immediately switches the active UI language & directionality and persists it.
  Future<void> setLanguage(String code) async {
    final normalized = normalizeSupportedCode(code);
    _localeOverriddenByUser = true;
    state = state.copyWith(languageCode: normalized);
    final prefs = await _ensurePrefs();
    await prefs.setString(prefsLocaleKey, normalized);
  }

  /// Marks first-launch onboarding complete so subsequent launches skip it.
  Future<void> completeOnboarding() async {
    _onboardingOverriddenByUser = true;
    state = state.copyWith(hasSeenOnboarding: true);
    final prefs = await _ensurePrefs();
    await prefs.setBool(prefsOnboardingKey, true);
  }

  /// Resets onboarding flag (useful if user replays intro from Settings or tests).
  Future<void> resetOnboarding() async {
    _onboardingOverriddenByUser = true;
    state = state.copyWith(hasSeenOnboarding: false);
    final prefs = await _ensurePrefs();
    await prefs.setBool(prefsOnboardingKey, false);
  }
}

final appLocaleControllerProvider =
    StateNotifierProvider<AppLocaleController, AppLocaleState>((ref) {
  final prefs = ref.watch(sharedPreferencesProvider);
  return AppLocaleController(prefs);
});
