import 'package:flutter/material.dart';

/// Holkimanyus Modern Minimalist Dark Theme
/// Clean slate surfaces, subtle borders, high-contrast typography, and electric indigo accents.
class AppTheme {
  AppTheme._();

  // ── Palette ──
  static const Color background = Color(0xFF0B0D13);
  static const Color surface = Color(0xFF131620);
  static const Color surfaceElevated = Color(0xFF1B1F2D);
  static const Color border = Color(0xFF232838);
  static const Color borderSubtle = Color(0xFF1A1E2B);
  
  static const Color accent = Color(0xFF6366F1); // Indigo
  static const Color accentHover = Color(0xFF4F46E5);
  static const Color accentMuted = Color(0x266366F1);

  static const Color textPrimary = Color(0xFFF1F5F9);
  static const Color textSecondary = Color(0xFF94A3B8);
  static const Color textMuted = Color(0xFF64748B);

  static const Color success = Color(0xFF10B981);
  static const Color warning = Color(0xFFF59E0B);
  static const Color error = Color(0xFFEF4444);

  // ── Backward Compatibility Aliases (deprecated — other screens still reference these) ──
  // These are const so they can be used in const expressions throughout the codebase
  static const Color wood = background;
  static const Color woodLight = surfaceElevated;
  static const Color leather = surfaceElevated;
  static const Color leatherLight = border;
  static const Color brass = accent;
  static const Color brassDark = accentHover;
  static const Color parchment = surface;
  static const Color parchmentDark = surfaceElevated;
  static const Color primary = accent;
  static const Color secondary = border;
  static const Color textDark = textPrimary;
  static const Color divider = borderSubtle;
  static const Color shadow = Color(0xFF26000000);
  static const List<Color> bookSpines = [accent, accentHover, success, warning, error, border, surfaceElevated, surface, background, textMuted];

  // ── Typography ──
  static TextStyle headingStyle({double size = 20, Color? color, FontWeight weight = FontWeight.w600}) => TextStyle(
    fontSize: size,
    fontWeight: weight,
    color: color ?? textPrimary,
    letterSpacing: -0.5,
    height: 1.25,
  );

  static TextStyle titleStyle({double size = 15, Color? color, FontWeight weight = FontWeight.w500}) => TextStyle(
    fontSize: size,
    fontWeight: weight,
    color: color ?? textPrimary,
    letterSpacing: -0.2,
  );

  static TextStyle bodyStyle({double size = 13, Color? color, FontWeight weight = FontWeight.w400}) => TextStyle(
    fontSize: size,
    fontWeight: weight,
    color: color ?? textSecondary,
    height: 1.5,
  );

  static TextStyle captionStyle({double size = 11, Color? color}) => TextStyle(
    fontSize: size,
    fontWeight: FontWeight.w400,
    color: color ?? textMuted,
    letterSpacing: 0.1,
  );

  // ── Full ThemeData ──
  static ThemeData get theme => ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    scaffoldBackgroundColor: background,
    colorScheme: const ColorScheme.dark(
      primary: accent,
      surface: surface,
      onPrimary: Colors.white,
      onSurface: textPrimary,
      error: error,
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: background,
      foregroundColor: textPrimary,
      elevation: 0,
      centerTitle: false,
    ),
    cardTheme: CardThemeData(
      color: surface,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: border, width: 1),
      ),
      margin: EdgeInsets.zero,
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: accent,
        foregroundColor: Colors.white,
        elevation: 0,
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: surfaceElevated,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: accent, width: 1.5),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
    ),
    dividerTheme: const DividerThemeData(
      color: borderSubtle,
      thickness: 1,
      space: 1,
    ),
  );
}
