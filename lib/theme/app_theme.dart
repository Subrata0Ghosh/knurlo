import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Semantic color tokens for ModeMint, supporting both Dark and Light themes.
@immutable
class ModeMintColors extends ThemeExtension<ModeMintColors> {
  final Color background;
  final Color surface;
  final Color surfaceElevated;
  final Color mint;
  final Color teal;
  final Color violet;
  final Color textPrimary;
  final Color textSecondary;
  final Color textMuted;
  final Color border;
  final Color warning;
  final Color danger;

  const ModeMintColors({
    required this.background,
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

  static const dark = ModeMintColors(
    background: Color(0xFF091326),
    surface: Color(0xFF111D30),
    surfaceElevated: Color(0xFF18243A),
    mint: Color(0xFF35DDAA),
    teal: Color(0xFF20BFC6),
    violet: Color(0xFF8B5CF6),
    textPrimary: Color(0xFFF4F7FB),
    textSecondary: Color(0xFF9BAAC0),
    textMuted: Color(0xFF6A7D99),
    border: Color(0xFF24344E),
    warning: Color(0xFFF59E0B),
    danger: Color(0xFFE05260),
  );

  static const light = ModeMintColors(
    background: Color(0xFFF4F7FB),
    surface: Color(0xFFFFFFFF),
    surfaceElevated: Color(0xFFEAF0F7),
    mint: Color(0xFF0D9F78),
    teal: Color(0xFF0E8C93),
    violet: Color(0xFF6D28D9),
    textPrimary: Color(0xFF0E1B2E),
    textSecondary: Color(0xFF52647D),
    textMuted: Color(0xFF7B8CA4),
    border: Color(0xFFD6E1EE),
    warning: Color(0xFFD97706),
    danger: Color(0xFFD94854),
  );

  @override
  ModeMintColors copyWith({
    Color? background,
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

/// Centralized ModeMint design tokens and Material 3 ThemeData definitions.
class AppTheme {
  static const String appName = 'ModeMint';
  static const String tagline = 'Your phone. Your rules.';

  // Dark palette constants (for static fallbacks & compatibility)
  static const Color background = Color(0xFF091326);
  static const Color surface = Color(0xFF111D30);
  static const Color surfaceElevated = Color(0xFF18243A);
  static const Color border = Color(0xFF24344E);

  static const Color primaryMint = Color(0xFF35DDAA);
  static const Color secondaryTeal = Color(0xFF20BFC6);
  static const Color primaryPower = Color(0xFFE05260);
  static const Color primaryPowerGlow = Color(0x24E05260);
  static const Color primaryVolume = primaryMint;
  static const Color primaryVolumeGlow = Color(0x2435DDAA);
  static const Color accentSuccess = primaryMint;
  static const Color accentWarning = Color(0xFFF59E0B);
  static const Color accentPrimary = secondaryTeal;
  static const Color cardBackground = surface;
  static const Color divider = border;
  static const Color accentDanger = Color(0xFFE05260);

  static const Color textPrimary = Color(0xFFF4F7FB);
  static const Color textSecondary = Color(0xFF9BAAC0);
  static const Color textTertiary = Color(0xFF6A7D99);
  static const Color textMuted = textTertiary;

  // 8-pt spacing tokens
  static const double spaceXs = 8;
  static const double spaceSm = 12;
  static const double spaceMd = 16;
  static const double spaceLg = 24;
  static const double radiusCard = 18;
  static const double radiusControl = 14;

  static ModeMintColors of(BuildContext context) {
    return Theme.of(context).extension<ModeMintColors>() ?? ModeMintColors.dark;
  }

  static BoxDecoration cardDecoration({Color? borderColor, Color? color, BuildContext? context}) {
    final c = context != null ? of(context) : ModeMintColors.dark;
    return BoxDecoration(
      color: color ?? c.surface,
      borderRadius: BorderRadius.circular(radiusCard),
      border: Border.all(color: borderColor ?? c.border, width: 1),
    );
  }

  static ThemeData get darkTheme => _buildTheme(Brightness.dark, ModeMintColors.dark);

  static ThemeData get lightTheme => _buildTheme(Brightness.light, ModeMintColors.light);

  static ThemeData _buildTheme(Brightness brightness, ModeMintColors c) {
    final isDark = brightness == Brightness.dark;
    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      scaffoldBackgroundColor: c.background,
      extensions: [c],
      colorScheme: ColorScheme(
        brightness: brightness,
        primary: c.mint,
        onPrimary: isDark ? const Color(0xFF062018) : Colors.white,
        secondary: c.teal,
        onSecondary: isDark ? const Color(0xFF061E24) : Colors.white,
        error: c.danger,
        onError: Colors.white,
        surface: c.surface,
        onSurface: c.textPrimary,
      ),
      cardTheme: CardThemeData(
        color: c.surface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radiusCard),
          side: BorderSide(color: c.border, width: 1),
        ),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: c.background,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        centerTitle: false,
        iconTheme: IconThemeData(color: c.textPrimary),
        titleTextStyle: TextStyle(
          color: c.textPrimary,
          fontSize: 19,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.4,
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: c.surface,
        surfaceTintColor: Colors.transparent,
        indicatorColor: c.mint.withValues(alpha: isDark ? 0.16 : 0.14),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            fontSize: 11.5,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected ? c.mint : c.textSecondary,
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return IconThemeData(
            color: selected ? c.mint : c.textSecondary,
            size: 22,
          );
        }),
      ),
      sliderTheme: SliderThemeData(
        activeTrackColor: c.mint,
        inactiveTrackColor: c.surfaceElevated,
        thumbColor: c.mint,
        overlayColor: c.mint.withValues(alpha: 0.2),
        trackHeight: 5,
        thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 8),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return isDark ? const Color(0xFF062018) : Colors.white;
          }
          return c.textSecondary;
        }),
        trackColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return c.mint;
          return c.surfaceElevated;
        }),
        trackOutlineColor: WidgetStateProperty.all(Colors.transparent),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          backgroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.selected)) {
              return c.mint.withValues(alpha: 0.18);
            }
            return c.surfaceElevated;
          }),
          foregroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.selected)) return c.mint;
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
