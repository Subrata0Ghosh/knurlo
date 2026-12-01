import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../config/app_branding.dart';

/// Semantic design tokens for the **Knurlo — Pocket Utility Studio** theme.
///
/// Daylight uses warm alabaster paper (#F4F0E7) paired with architectural ink
/// (#161714) and functional hardware accents. Dark Bench uses matte anodized
/// graphite (#121311) paired with warm bone typography (#F0ECE1) and tempered
/// instrument colors — zero neon glows or pure black voids.
@immutable
class KnurloColors extends ThemeExtension<KnurloColors> {
  final Color background;
  final Color secondaryBackground;
  final Color surface;
  final Color surfaceElevated;
  final Color signal; // Safety Orange — hardware actions, toggles, CTAs
  final Color sage; // Botanical Sage — focus timer, wellbeing, calm
  final Color cobalt; // Cobalt Blue — Payment Shield, privacy & trust
  final Color ochre; // Warm Ochre — battery telemetry, cautions
  final Color plum; // Muted Plum — display, wallpaper & shorts guard
  final Color crimson; // Instrument Crimson — Strict Focus Lock & errors
  final Color textPrimary;
  final Color textSecondary;
  final Color textMuted;
  final Color border;

  const KnurloColors({
    required this.background,
    required this.secondaryBackground,
    required this.surface,
    required this.surfaceElevated,
    required this.signal,
    required this.sage,
    required this.cobalt,
    required this.ochre,
    required this.plum,
    required this.crimson,
    required this.textPrimary,
    required this.textSecondary,
    required this.textMuted,
    required this.border,
  });

  // Semantic aliases so callers transitioning cleanly have zero ambiguity.
  Color get mint => sage;
  Color get teal => signal;
  Color get violet => plum;
  Color get cyan => cobalt;
  Color get warning => ochre;
  Color get danger => crimson;
  Color get ink => textPrimary;
  Color get rule => border;
  Color get well => surfaceElevated;

  /// Warm Daylight Studio — Paper, Charcoal Ink & Safety Orange
  static const light = KnurloColors(
    background: Color(0xFFF4F0E7),
    secondaryBackground: Color(0xFFEAE4D7),
    surface: Color(0xFFFCFBF7),
    surfaceElevated: Color(0xFFE7E1D4),
    signal: Color(0xFFD6491E),
    sage: Color(0xFF34624E),
    cobalt: Color(0xFF1F4B94),
    ochre: Color(0xFFA56B0E),
    plum: Color(0xFF743C57),
    crimson: Color(0xFFB92D26),
    textPrimary: Color(0xFF161714),
    textSecondary: Color(0xFF56544C),
    textMuted: Color(0xFF8A867B),
    border: Color(0xFFD5CFC1),
  );

  /// Anodized Graphite Studio — Matte Dark Chassis & Warm Brass/Ink
  static const dark = KnurloColors(
    background: Color(0xFF121311),
    secondaryBackground: Color(0xFF181A17),
    surface: Color(0xFF1D1F1B),
    surfaceElevated: Color(0xFF252822),
    signal: Color(0xFFEC6A3C),
    sage: Color(0xFF74AE94),
    cobalt: Color(0xFF6C9CF2),
    ochre: Color(0xFFE0AC46),
    plum: Color(0xFFC781A2),
    crimson: Color(0xFFEB5A51),
    textPrimary: Color(0xFFF0ECE1),
    textSecondary: Color(0xFFA6A194),
    textMuted: Color(0xFF726F64),
    border: Color(0xFF2E312B),
  );

  @override
  KnurloColors copyWith({
    Color? background,
    Color? secondaryBackground,
    Color? surface,
    Color? surfaceElevated,
    Color? signal,
    Color? sage,
    Color? cobalt,
    Color? ochre,
    Color? plum,
    Color? crimson,
    Color? textPrimary,
    Color? textSecondary,
    Color? textMuted,
    Color? border,
  }) {
    return KnurloColors(
      background: background ?? this.background,
      secondaryBackground: secondaryBackground ?? this.secondaryBackground,
      surface: surface ?? this.surface,
      surfaceElevated: surfaceElevated ?? this.surfaceElevated,
      signal: signal ?? this.signal,
      sage: sage ?? this.sage,
      cobalt: cobalt ?? this.cobalt,
      ochre: ochre ?? this.ochre,
      plum: plum ?? this.plum,
      crimson: crimson ?? this.crimson,
      textPrimary: textPrimary ?? this.textPrimary,
      textSecondary: textSecondary ?? this.textSecondary,
      textMuted: textMuted ?? this.textMuted,
      border: border ?? this.border,
    );
  }

  @override
  KnurloColors lerp(ThemeExtension<KnurloColors>? other, double t) {
    if (other is! KnurloColors) return this;
    return KnurloColors(
      background: Color.lerp(background, other.background, t)!,
      secondaryBackground: Color.lerp(secondaryBackground, other.secondaryBackground, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      surfaceElevated: Color.lerp(surfaceElevated, other.surfaceElevated, t)!,
      signal: Color.lerp(signal, other.signal, t)!,
      sage: Color.lerp(sage, other.sage, t)!,
      cobalt: Color.lerp(cobalt, other.cobalt, t)!,
      ochre: Color.lerp(ochre, other.ochre, t)!,
      plum: Color.lerp(plum, other.plum, t)!,
      crimson: Color.lerp(crimson, other.crimson, t)!,
      textPrimary: Color.lerp(textPrimary, other.textPrimary, t)!,
      textSecondary: Color.lerp(textSecondary, other.textSecondary, t)!,
      textMuted: Color.lerp(textMuted, other.textMuted, t)!,
      border: Color.lerp(border, other.border, t)!,
    );
  }
}

typedef ModeMintColors = KnurloColors;

class AppTheme {
  static const String appName = AppBranding.appName;
  static const String tagline = AppBranding.tagline;

  static const double radiusCard = 10;
  static const double radiusControl = 8;
  static const double radiusKey = 6;

  static const Color background = Color(0xFF121311);
  static const Color secondaryBackground = Color(0xFF181A17);
  static const Color cardColor = Color(0xFF1D1F1B);
  static const Color surfaceElevated = Color(0xFF252822);
  static const Color signalOrange = Color(0xFFD6491E);
  static const Color sageGreen = Color(0xFF34624E);
  static const Color cobaltInk = Color(0xFF1F4B94);

  // Typography helpers for crisp Editorial + Instrument Studio hierarchy
  static TextStyle editorialDisplay(
    BuildContext context, {
    double size = 26,
    FontWeight weight = FontWeight.w700,
    Color? color,
  }) {
    final c = of(context);
    return TextStyle(
      fontFamily: 'serif',
      fontSize: size,
      fontWeight: weight,
      letterSpacing: -0.5,
      height: 1.12,
      color: color ?? c.textPrimary,
    );
  }

  static TextStyle monoReadout(
    BuildContext context, {
    double size = 20,
    FontWeight weight = FontWeight.w700,
    Color? color,
  }) {
    final c = of(context);
    return TextStyle(
      fontFamily: 'monospace',
      fontSize: size,
      fontWeight: weight,
      letterSpacing: -0.6,
      fontFeatures: const [FontFeature.tabularFigures()],
      color: color ?? c.textPrimary,
    );
  }

  static TextStyle studioLabel(
    BuildContext context, {
    double size = 10.5,
    Color? color,
  }) {
    final c = of(context);
    return TextStyle(
      fontSize: size,
      fontWeight: FontWeight.w700,
      letterSpacing: 1.25,
      color: color ?? c.textSecondary,
    );
  }

  static KnurloColors of(BuildContext context) {
    return Theme.of(context).extension<KnurloColors>() ??
        (Theme.of(context).brightness == Brightness.dark ? KnurloColors.dark : KnurloColors.light);
  }

  static ThemeData get lightTheme => _buildTheme(Brightness.light, KnurloColors.light);
  static ThemeData get darkTheme => _buildTheme(Brightness.dark, KnurloColors.dark);

  static ThemeData _buildTheme(Brightness brightness, KnurloColors c) {
    final isDark = brightness == Brightness.dark;
    final colorScheme = ColorScheme(
      brightness: brightness,
      primary: c.signal,
      onPrimary: Colors.white,
      secondary: c.sage,
      onSecondary: isDark ? const Color(0xFF0E1813) : Colors.white,
      tertiary: c.cobalt,
      onTertiary: Colors.white,
      error: c.crimson,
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
        backgroundColor: c.background,
        surfaceTintColor: Colors.transparent,
        scrolledUnderElevation: 0,
        elevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          color: c.textPrimary,
          fontSize: 18,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.3,
        ),
        iconTheme: IconThemeData(color: c.textPrimary),
      ),
      cardTheme: CardThemeData(
        color: c.surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radiusCard),
          side: BorderSide(color: c.border, width: 1),
        ),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return Colors.white;
          return isDark ? c.textSecondary : c.surface;
        }),
        trackColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return c.signal;
          return c.surfaceElevated;
        }),
        trackOutlineColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return Colors.transparent;
          return c.border;
        }),
      ),
      sliderTheme: SliderThemeData(
        activeTrackColor: c.signal,
        inactiveTrackColor: c.surfaceElevated,
        thumbColor: c.textPrimary,
        overlayColor: c.signal.withValues(alpha: 0.14),
        trackHeight: 4,
      ),
      chipTheme: ChipThemeData(
        backgroundColor: c.surface,
        selectedColor: c.signal.withValues(alpha: isDark ? 0.22 : 0.12),
        labelStyle: TextStyle(color: c.textPrimary, fontSize: 12, fontWeight: FontWeight.w600),
        side: BorderSide(color: c.border),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(radiusKey)),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          shape: WidgetStateProperty.all(
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(radiusControl)),
          ),
          backgroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.selected)) return c.textPrimary;
            return c.surface;
          }),
          foregroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.selected)) return c.surface;
            return c.textSecondary;
          }),
          side: WidgetStateProperty.all(BorderSide(color: c.border)),
        ),
      ),
      dividerTheme: DividerThemeData(color: c.border, thickness: 1, space: 1),
    );
  }
}

/// Manages persisted Light / Dark / System studio mode across the app.
/// Defaults cleanly to warm Daylight Studio (Light) or Dark Bench as saved.
class ThemeController extends ChangeNotifier {
  static const String _prefKey = 'modemint_theme_mode';
  ThemeMode _mode = ThemeMode.light;

  ThemeMode get mode => _mode;

  Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(_prefKey) ?? 'light';
      _mode = switch (saved) {
        'dark' => ThemeMode.dark,
        'system' => ThemeMode.system,
        _ => ThemeMode.light,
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
