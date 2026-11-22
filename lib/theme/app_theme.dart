import 'package:flutter/material.dart';

/// Minimalist, high-contrast, modern slate & dark theme
class AppTheme {
  static const Color background = Color(0xFF0F172A); // Slate 900
  static const Color surface = Color(0xFF1E293B); // Slate 800
  static const Color surfaceElevated = Color(0xFF334155); // Slate 700
  static const Color border = Color(0xFF334155);
  
  static const Color primaryPower = Color(0xFFF43F5E); // Rose Red
  static const Color primaryPowerGlow = Color(0x33F43F5E);
  static const Color primaryVolume = Color(0xFF38BDF8); // Sky Cyan
  static const Color primaryVolumeGlow = Color(0x3338BDF8);
  static const Color accentSuccess = Color(0xFF10B981); // Emerald
  static const Color accentWarning = Color(0xFFF59E0B); // Amber
  static const Color accentPrimary = primaryVolume;
  static const Color cardBackground = surface;
  static const Color divider = border;
  static const Color accentDanger = primaryPower;

  static const Color textPrimary = Color(0xFFF8FAFC);
  static const Color textSecondary = Color(0xFF94A3B8);
  static const Color textTertiary = Color(0xFF64748B);
  static const Color textMuted = textTertiary;

  static ThemeData get darkTheme {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      scaffoldBackgroundColor: background,
      colorScheme: const ColorScheme.dark(
        primary: primaryVolume,
        secondary: primaryPower,
        surface: surface,
      ),
      cardTheme: CardThemeData(
        color: surface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: border, width: 1),
        ),
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: background,
        elevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          color: textPrimary,
          fontSize: 20,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.5,
        ),
      ),
      sliderTheme: SliderThemeData(
        activeTrackColor: primaryVolume,
        inactiveTrackColor: surfaceElevated,
        thumbColor: primaryVolume,
        overlayColor: primaryVolumeGlow,
        trackHeight: 6,
        thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 10),
      ),
    );
  }
}
