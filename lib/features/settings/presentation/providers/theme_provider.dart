import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Theme mode enum
enum AppThemeMode {
  light,
  dark,
  system,
}

/// Theme service for managing app theme
class ThemeService {
  static const String _themeModeKey = 'theme_mode';
  
  /// Get current theme mode from storage
  AppThemeMode getThemeMode() {
    // In a real app, this would read from shared preferences or Hive
    return AppThemeMode.system;
  }

  /// Save theme mode to storage
  Future<void> saveThemeMode(AppThemeMode mode) async {
    // In a real app, this would save to shared preferences or Hive
  }

  /// Get app brightness based on theme mode
  Brightness getBrightness() {
    final mode = getThemeMode();
    if (mode == AppThemeMode.dark) return Brightness.dark;
    if (mode == AppThemeMode.light) return Brightness.light;
    // System mode - will be determined by Flutter
    return Brightness.light;
  }

  /// Create light theme
  ThemeData getLightTheme() {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      colorScheme: ColorScheme.fromSeed(
        seedColor: const Color(0xFF2196F3),
        brightness: Brightness.light,
      ),
      appBarTheme: const AppBarTheme(
        centerTitle: true,
        elevation: 0,
      ),
      cardTheme: const CardThemeData(
        elevation: 2,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(12)),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
        ),
        filled: true,
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        indicatorShape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
      ),
    );
  }

  /// Create dark theme
  ThemeData getDarkTheme() {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: ColorScheme.fromSeed(
        seedColor: const Color(0xFF2196F3),
        brightness: Brightness.dark,
      ),
      appBarTheme: const AppBarTheme(
        centerTitle: true,
        elevation: 0,
      ),
      cardTheme: const CardThemeData(
        elevation: 2,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(12)),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
        ),
        filled: true,
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
    );
  }

  /// Get theme data based on current mode
  ThemeData getThemeData(bool isDark) {
    return isDark ? getDarkTheme() : getLightTheme();
  }
}

/// Theme notifier for Riverpod
class ThemeNotifier extends StateNotifier<AppThemeMode> {
  final ThemeService _themeService;

  ThemeNotifier(ThemeService themeService)
      : _themeService = themeService,
        super(themeService.getThemeMode()) {
    _loadTheme();
  }

  ThemeNotifier.defaults() : _themeService = ThemeService(), super(AppThemeMode.system) {
    _loadTheme();
  }

  Future<void> _loadTheme() async {
    state = _themeService.getThemeMode();
  }

  Future<void> setThemeMode(AppThemeMode mode) async {
    state = mode;
    await _themeService.saveThemeMode(mode);
  }

  Future<void> toggleTheme() async {
    final newMode = state == AppThemeMode.dark 
        ? AppThemeMode.light 
        : AppThemeMode.dark;
    await setThemeMode(newMode);
  }
}

/// Riverpod provider for theme
final themeModeProvider = StateNotifierProvider<ThemeNotifier, AppThemeMode>(
  (ref) => ThemeNotifier.defaults(),
);

/// Provider for current theme data
final themeDataProvider = Provider<ThemeData>((ref) {
  final themeMode = ref.watch(themeModeProvider);
  final themeService = ThemeService();
  
  switch (themeMode) {
    case AppThemeMode.dark:
      return themeService.getDarkTheme();
    case AppThemeMode.light:
      return themeService.getLightTheme();
    case AppThemeMode.system:
      // Will be handled by MaterialApp
      return themeService.getLightTheme();
  }
});
