import 'package:flutter/material.dart';

/// Minimalist, OLED-friendly dark theme with clean hairline borders and crisp accents.
class AppTheme {
  static const Color background = Color(0xFF090D16);
  static const Color surface = Color(0xFF111827);
  static const Color surfaceElevated = Color(0xFF1A2234);
  static const Color border = Color(0xFF232E44);

  static const Color primaryPower = Color(0xFFF43F5E); // Coral Rose
  static const Color primaryPowerGlow = Color(0x28F43F5E);
  static const Color primaryVolume = Color(0xFF38BDF8); // Electric Cyan
  static const Color primaryVolumeGlow = Color(0x2838BDF8);
  static const Color accentSuccess = Color(0xFF10B981); // Emerald Mint
  static const Color accentWarning = Color(0xFFF59E0B); // Warm Amber
  static const Color accentPrimary = primaryVolume;
  static const Color cardBackground = surface;
  static const Color divider = border;
  static const Color accentDanger = primaryPower;

  static const Color textPrimary = Color(0xFFF8FAFC);
  static const Color textSecondary = Color(0xFF94A3B8);
  static const Color textTertiary = Color(0xFF64748B);
  static const Color textMuted = textTertiary;

  static BoxDecoration cardDecoration({Color? borderColor, Color? color}) {
    return BoxDecoration(
      color: color ?? surface,
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: borderColor ?? border, width: 1),
    );
  }

  static ThemeData get darkTheme {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      scaffoldBackgroundColor: background,
      colorScheme: const ColorScheme.dark(
        primary: primaryVolume,
        secondary: accentSuccess,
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
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          color: textPrimary,
          fontSize: 19,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.4,
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: surface,
        indicatorColor: primaryVolume.withValues(alpha: 0.16),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            fontSize: 11.5,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected ? textPrimary : textSecondary,
          );
        }),
      ),
      sliderTheme: SliderThemeData(
        activeTrackColor: primaryVolume,
        inactiveTrackColor: surfaceElevated,
        thumbColor: primaryVolume,
        overlayColor: primaryVolumeGlow,
        trackHeight: 5,
        thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 8),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return Colors.white;
          return textSecondary;
        }),
        trackColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return primaryVolume;
          return surfaceElevated;
        }),
        trackOutlineColor: WidgetStateProperty.all(Colors.transparent),
      ),
    );
  }
}
