import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../config/app_branding.dart';

/// Design tokens for the **Midnight Aurora — Premium Control Experience** palette.
@immutable
class ModeMintColors extends ThemeExtension<ModeMintColors> {
  final Color background;
  final Color secondaryBackground;
  final Color surface;
  final Color surfaceElevated;
  final Color mint;
  final Color teal; // Electric cyan (#35DDF5 dark / #0284C7 light)
  final Color violet;
  final Color textPrimary;
  final Color textSecondary;
  final Color textMuted;
  final Color border;
  final Color warning;
  final Color danger;

  const ModeMintColors({
    required this.background,
    required this.secondaryBackground,
    required this.surface,
    required this.surfaceElevated,
    required this.mint,
    required this.teal,
    required this.violet,
    required this.textPrimary,
    required this.textSecondary,
    required this.textMuted,
    required this.border,
    required this.warning,
    required this.danger,
  });

  /// Alias matching the prompt's Electric Cyan token name.
  Color get cyan => teal;

  /// Primary Dark Theme — Midnight Aurora
  static const dark = ModeMintColors(
    background: Color(0xFF080D1B),
    secondaryBackground: Color(0xFF0D1628),
    surface: Color(0xFF121F34),
    surfaceElevated: Color(0xFF192941),
    mint: Color(0xFF45E6B0),
    teal: Color(0xFF35DDF5),
    violet: Color(0xFFA78BFA),
    textPrimary: Color(0xFFF5F7FF),
    textSecondary: Color(0xFFA6B3C8),
    textMuted: Color(0xFF6B7B96),
    border: Color(0xFF233552),
    warning: Color(0xFFFFCA72),
    danger: Color(0xFFFF6B79),
  );

  /// Intentional Light Theme — Crisp Aurora Daylight
  static const light = ModeMintColors(
    background: Color(0xFFF3F7FC),
    secondaryBackground: Color(0xFFE9F1FA),
    surface: Color(0xFFFFFFFF),
    surfaceElevated: Color(0xFFE7F0FA),
    mint: Color(0xFF0D9468),
    teal: Color(0xFF0284C7),
    violet: Color(0xFF7C3AED),
    textPrimary: Color(0xFF0B1528),
    textSecondary: Color(0xFF475A77),
    textMuted: Color(0xFF7A8BA3),
    border: Color(0xFFD7E2EF),
    warning: Color(0xFFB45309),
    danger: Color(0xFFDC2626),
  );

  @override
  ModeMintColors copyWith({
    Color? background,
    Color? secondaryBackground,
    Color? surface,
    Color? surfaceElevated,
    Color? mint,
    Color? teal,
    Color? violet,
    Color? textPrimary,
    Color? textSecondary,
    Color? textMuted,
    Color? border,
    Color? warning,
    Color? danger,
  }) {
    return ModeMintColors(
      background: background ?? this.background,
      secondaryBackground: secondaryBackground ?? this.secondaryBackground,
      surface: surface ?? this.surface,
      surfaceElevated: surfaceElevated ?? this.surfaceElevated,
      mint: mint ?? this.mint,
      teal: teal ?? this.teal,
      violet: violet ?? this.violet,
      textPrimary: textPrimary ?? this.textPrimary,
      textSecondary: textSecondary ?? this.textSecondary,
      textMuted: textMuted ?? this.textMuted,
      border: border ?? this.border,
      warning: warning ?? this.warning,
      danger: danger ?? this.danger,
    );
  }

  @override
  ModeMintColors lerp(ThemeExtension<ModeMintColors>? other, double t) {
    if (other is! ModeMintColors) return this;
    return ModeMintColors(
      background: Color.lerp(background, other.background, t)!,
      secondaryBackground: Color.lerp(secondaryBackground, other.secondaryBackground, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      surfaceElevated: Color.lerp(surfaceElevated, other.surfaceElevated, t)!,
      mint: Color.lerp(mint, other.mint, t)!,
      teal: Color.lerp(teal, other.teal, t)!,
      violet: Color.lerp(violet, other.violet, t)!,
      textPrimary: Color.lerp(textPrimary, other.textPrimary, t)!,
      textSecondary: Color.lerp(textSecondary, other.textSecondary, t)!,
      textMuted: Color.lerp(textMuted, other.textMuted, t)!,
      border: Color.lerp(border, other.border, t)!,
      warning: Color.lerp(warning, other.warning, t)!,
      danger: Color.lerp(danger, other.danger, t)!,
    );
  }
}

class AppTheme {
  static const String appName = AppBranding.appName;
  static const String tagline = AppBranding.tagline;

  static const double radiusCard = 18;
  static const double radiusControl = 14;

  static const Color background = Color(0xFF080D1B);
  static const Color secondaryBackground = Color(0xFF0D1628);
  static const Color cardColor = Color(0xFF121F34);
  static const Color surfaceElevated = Color(0xFF192941);
  static const Color electricCyan = Color(0xFF35DDF5);
  static const Color auroraMint = Color(0xFF45E6B0);
  static const Color violetAccent = Color(0xFFA78BFA);

  static ModeMintColors of(BuildContext context) {
    return Theme.of(context).extension<ModeMintColors>() ??
        (Theme.of(context).brightness == Brightness.dark
            ? ModeMintColors.dark
            : ModeMintColors.light);
  }

  static ThemeData get darkTheme => _buildTheme(Brightness.dark, ModeMintColors.dark);
  static ThemeData get lightTheme => _buildTheme(Brightness.light, ModeMintColors.light);

  static ThemeData _buildTheme(Brightness brightness, ModeMintColors c) {
    final isDark = brightness == Brightness.dark;
    final colorScheme = ColorScheme(
      brightness: brightness,
      primary: c.mint,
      onPrimary: isDark ? const Color(0xFF041C16) : Colors.white,
      secondary: c.teal,
      onSecondary: isDark ? const Color(0xFF041821) : Colors.white,
      tertiary: c.violet,
      onTertiary: isDark ? const Color(0xFF160E2E) : Colors.white,
      error: c.danger,
      onError: Colors.white,
      surface: c.surface,
      onSurface: c.textPrimary,
      surfaceContainerHighest: c.surfaceElevated,
      onSurfaceVariant: c.textSecondary,
      outline: c.border,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: c.background,
      extensions: [c],
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          color: c.textPrimary,
          fontSize: 20,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.4,
        ),
        iconTheme: IconThemeData(color: c.textPrimary),
      ),
      cardTheme: CardThemeData(
        color: c.surface,
        elevation: isDark ? 0 : 0.8,
        shadowColor: isDark ? Colors.transparent : const Color(0x140B1528),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: c.border, width: 1),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: c.secondaryBackground,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        height: 68,
        indicatorColor: c.teal.withValues(alpha: isDark ? 0.18 : 0.14),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return IconThemeData(color: c.teal, size: 22);
          }
          return IconThemeData(color: c.textSecondary, size: 22);
        }),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return TextStyle(color: c.teal, fontSize: 11.5, fontWeight: FontWeight.w700);
          }
          return TextStyle(color: c.textSecondary, fontSize: 11.5, fontWeight: FontWeight.w500);
        }),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return isDark ? const Color(0xFF041C16) : Colors.white;
          }
          return c.textSecondary;
        }),
        trackColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return c.mint;
          return c.surfaceElevated;
        }),
        trackOutlineColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return c.mint;
          return c.border;
        }),
      ),
      sliderTheme: SliderThemeData(
        activeTrackColor: c.teal,
        inactiveTrackColor: c.surfaceElevated,
        thumbColor: c.mint,
        overlayColor: c.teal.withValues(alpha: 0.16),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: c.surfaceElevated,
        selectedColor: c.teal.withValues(alpha: 0.18),
        labelStyle: TextStyle(color: c.textPrimary, fontSize: 12),
        side: BorderSide(color: c.border),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          backgroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.selected)) {
              return c.teal.withValues(alpha: 0.16);
            }
            return c.surfaceElevated;
          }),
          foregroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.selected)) return c.teal;
            return c.textSecondary;
          }),
          side: WidgetStateProperty.all(BorderSide(color: c.border)),
        ),
      ),
      dividerTheme: DividerThemeData(color: c.border, thickness: 1, space: 1),
    );
  }
}

/// Manages persisted Dark / Light / System theme mode across the app.
class ThemeController extends ChangeNotifier {
  static const String _prefKey = 'modemint_theme_mode';
  ThemeMode _mode = ThemeMode.dark;

  ThemeMode get mode => _mode;

  Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(_prefKey) ?? 'dark';
      _mode = switch (saved) {
        'light' => ThemeMode.light,
        'system' => ThemeMode.system,
        _ => ThemeMode.dark,
      };
      notifyListeners();
    } catch (_) {}
  }

  Future<void> setMode(ThemeMode newMode) async {
    _mode = newMode;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      final str = switch (newMode) {
        ThemeMode.light => 'light',
        ThemeMode.system => 'system',
        ThemeMode.dark => 'dark',
      };
      await prefs.setString(_prefKey, str);
    } catch (_) {}
  }
}
