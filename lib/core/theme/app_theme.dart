import 'package:flutter/material.dart';

/// Holkimanyus Antique Library Theme
/// Dark walnut wood, leather, parchment, brass, warm lighting.
class AppTheme {
  AppTheme._();

  // ── Brand Colors ──
  static const Color primary = Color(0xFF3B2617);      // Dark walnut
  static const Color secondary = Color(0xFF7B5A39);     // Leather brown
  static const Color accent = Color(0xFFC89B4A);        // Brass gold
  static const Color paper = Color(0xFFF2E6D3);         // Parchment
  static const Color ivory = Color(0xFFFFF8F0);         // Warm ivory
  static const Color leather = Color(0xFF5C3A1E);       // Dark leather
  static const Color leatherLight = Color(0xFF8B6B4A);  // Light leather
  static const Color wood = Color(0xFF2A1A0E);          // Dark wood bg
  static const Color woodLight = Color(0xFF4A3425);     // Lighter wood
  static const Color brass = Color(0xFFD4A853);         // Bright brass
  static const Color brassDark = Color(0xFFA07830);     // Dark brass
  static const Color parchment = Color(0xFFF5ECD7);     // Card bg
  static const Color parchmentDark = Color(0xFFE8D5B8); // Darker parchment
  static const Color textPrimary = Color(0xFFF2E6D3);   // Warm ivory text
  static const Color textSecondary = Color(0xFFBFA97A); // Muted gold text
  static const Color textDark = Color(0xFF2A1A0E);      // Dark text on parchment
  static const Color divider = Color(0xFF5C3A1E);       // Leather divider
  static const Color shadow = Color(0x40000000);        // Shadow

  // ── Book Colors (for bookshelf) ──
  static const List<Color> bookSpines = [
    Color(0xFF8B2500), // Dark red leather
    Color(0xFF1B4332), // Dark green
    Color(0xFF1A1A5C), // Navy blue
    Color(0xFF5C1A1A), // Burgundy
    Color(0xFF3B2617), // Walnut brown
    Color(0xFF2C1810), // Dark brown
    Color(0xFF4A1942), // Deep purple
    Color(0xFF0D3B66), // Royal blue
    Color(0xFF6B4226), // Russet
    Color(0xFF2D4A22), // Forest green
  ];

  // ── Typography ──
  static const String serifFont = 'Playfair Display';
  static const String bodyFont = 'Lora';

  static TextStyle headingStyle({double size = 24, Color? color}) => TextStyle(
    fontFamily: serifFont,
    fontSize: size,
    fontWeight: FontWeight.w700,
    color: color ?? textPrimary,
    letterSpacing: 0.5,
    height: 1.3,
  );

  static TextStyle titleStyle({double size = 18, Color? color}) => TextStyle(
    fontFamily: serifFont,
    fontSize: size,
    fontWeight: FontWeight.w600,
    color: color ?? textPrimary,
    letterSpacing: 0.3,
  );

  static TextStyle bodyStyle({double size = 14, Color? color}) => TextStyle(
    fontFamily: bodyFont,
    fontSize: size,
    fontWeight: FontWeight.w400,
    color: color ?? textPrimary,
    height: 1.6,
  );

  static TextStyle captionStyle({double size = 12, Color? color}) => TextStyle(
    fontFamily: bodyFont,
    fontSize: size,
    fontWeight: FontWeight.w400,
    color: color ?? textSecondary,
    letterSpacing: 0.2,
  );

  // ── Full Theme ──
  static ThemeData get theme => ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    scaffoldBackgroundColor: wood,
    colorScheme: const ColorScheme.dark(
      primary: accent,
      secondary: secondary,
      surface: woodLight,
      onPrimary: wood,
      onSecondary: ivory,
      onSurface: textPrimary,
      error: Color(0xFFCF6679),
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: primary,
      foregroundColor: textPrimary,
      elevation: 4,
      shadowColor: shadow,
      titleTextStyle: headingStyle(size: 20),
      iconTheme: const IconThemeData(color: brass),
    ),
    cardTheme: CardThemeData(
      color: parchment,
      elevation: 6,
      shadowColor: shadow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: leatherLight, width: 1),
      ),
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: leather,
        foregroundColor: textPrimary,
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: const BorderSide(color: brassDark, width: 1),
        ),
        textStyle: bodyStyle(size: 14, color: textPrimary),
        elevation: 4,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: accent,
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
        ),
        side: const BorderSide(color: brass, width: 1.5),
        textStyle: bodyStyle(size: 14, color: accent),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: accent,
        textStyle: bodyStyle(size: 14, color: accent),
      ),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: leather,
      selectedColor: secondary,
      labelStyle: bodyStyle(size: 12, color: textPrimary),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: const BorderSide(color: brassDark, width: 0.5),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: woodLight,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: leather),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: leatherLight),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: accent, width: 2),
      ),
      labelStyle: bodyStyle(size: 14, color: textSecondary),
      hintStyle: bodyStyle(size: 14, color: textSecondary),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: parchment,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: brassDark, width: 2),
      ),
      titleTextStyle: headingStyle(size: 20, color: textDark),
      contentTextStyle: bodyStyle(size: 14, color: textDark),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: leather,
      contentTextStyle: bodyStyle(size: 14, color: textPrimary),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      behavior: SnackBarBehavior.floating,
    ),
    dividerTheme: const DividerThemeData(
      color: divider,
      thickness: 1,
      space: 1,
    ),
    bottomNavigationBarTheme: BottomNavigationBarThemeData(
      backgroundColor: primary,
      selectedItemColor: accent,
      unselectedItemColor: textSecondary,
      type: BottomNavigationBarType.fixed,
      elevation: 8,
      selectedLabelStyle: bodyStyle(size: 11),
      unselectedLabelStyle: bodyStyle(size: 11),
    ),
    iconTheme: const IconThemeData(color: brass),
    sliderTheme: SliderThemeData(
      activeTrackColor: accent,
      inactiveTrackColor: leatherLight,
      thumbColor: brass,
      overlayColor: accent.withValues(alpha: 0.2),
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(
      color: accent,
      linearTrackColor: leatherLight,
    ),
  );
}
