import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../services/native_bridge.dart';

enum SmartModeId { study, work, sleep, travel, payment, custom }

class SmartModeResult {
  final List<String> applied;
  final List<String> missingPermissions;

  const SmartModeResult({required this.applied, required this.missingPermissions});
}

class SmartModeDescriptor {
  final SmartModeId id;
  final String name;
  final String subtitle;
  final IconData icon;
  final List<String> actionsSummary;

  const SmartModeDescriptor({
    required this.id,
    required this.name,
    required this.subtitle,
    required this.icon,
    required this.actionsSummary,
  });
}

/// Manages Smart Modes (Study, Work, Sleep, Travel, Payment, Custom),
/// Favorite Quick Actions, and Recently Used Tools.
class SmartModeController {
  static const String _keyActiveMode = 'modemint_active_mode';
  static const String _keyCustomConfig = 'modemint_custom_mode_cfg';
  static const String _keyFavoriteActions = 'modemint_favorite_actions';
  static const String _keyRecentTools = 'modemint_recent_tools';

  static const List<String> allQuickActionIds = [
    'lock',
    'screenshot',
    'torch',
    'volume',
    'power',
    'awake',
  ];

  static const List<SmartModeDescriptor> modes = [
    SmartModeDescriptor(
      id: SmartModeId.study,
      name: 'Study',
      subtitle: 'Block Shorts/Reels, keep screen awake & vibrate',
      icon: Icons.menu_book_rounded,
      actionsSummary: ['Block Shorts & Reels', 'Enable App Blocker', 'Keep Screen Awake', 'Ringer: Vibrate'],
    ),
    SmartModeDescriptor(
      id: SmartModeId.work,
      name: 'Work',
      subtitle: 'Scheduled distraction block & floating controls',
      icon: Icons.work_outline_rounded,
      actionsSummary: ['Enable App Blocker', 'Short-Video Daily Limit', 'Floating Controls ON'],
    ),
    SmartModeDescriptor(
      id: SmartModeId.sleep,
      name: 'Sleep',
      subtitle: 'Extra Dim filter, strict block & silent ringer',
      icon: Icons.bedtime_outlined,
      actionsSummary: ['Extra Dim (45%)', 'Strict App Blocker', 'Ringer: Silent', 'Screen Awake OFF'],
    ),
    SmartModeDescriptor(
      id: SmartModeId.travel,
      name: 'Travel',
      subtitle: 'Normal ringer, bright screen & quick edge keys',
      icon: Icons.explore_outlined,
      actionsSummary: ['Ringer: Normal', 'Extra Dim OFF', 'Floating Controls ON'],
    ),
    SmartModeDescriptor(
      id: SmartModeId.payment,
      name: 'Payment',
      subtitle: 'Pause overlays for 5m & enable Payment Shield',
      icon: Icons.account_balance_wallet_outlined,
      actionsSummary: ['Auto-Hide Overlays ON', 'Pause Overlays (5 min)'],
    ),
    SmartModeDescriptor(
      id: SmartModeId.custom,
      name: 'Custom',
      subtitle: 'Your personalized combination of real actions',
      icon: Icons.tune_rounded,
      actionsSummary: ['Configurable real device & blocker actions'],
    ),
  ];

  static Future<SmartModeId?> getActiveMode() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_keyActiveMode);
    if (raw == null || raw.isEmpty) return null;
    for (final m in SmartModeId.values) {
      if (m.name == raw) return m;
    }
    return null;
  }

  static Future<void> clearActiveMode() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_keyActiveMode);
  }

  static Future<Map<String, dynamic>> getCustomModeConfig() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_keyCustomConfig);
    if (raw == null) {
      return {
        'shortsMode': 'block',
        'appBlocker': true,
        'extraDim': false,
        'keepAwake': false,
        'ringerMode': 1, // 0 silent, 1 vibrate, 2 normal
        'paySafe': false,
      };
    }
    try {
      return Map<String, dynamic>.from(jsonDecode(raw) as Map);
    } catch (_) {
      return {
        'shortsMode': 'block',
        'appBlocker': true,
        'extraDim': false,
        'keepAwake': false,
        'ringerMode': 1,
        'paySafe': false,
      };
    }
  }

  static Future<void> saveCustomModeConfig(Map<String, dynamic> config) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyCustomConfig, jsonEncode(config));
  }

  static Future<List<String>> getFavoriteActions() async {
    final prefs = await SharedPreferences.getInstance();
    final list = prefs.getStringList(_keyFavoriteActions);
    if (list == null || list.isEmpty) return List<String>.from(allQuickActionIds);
    return list;
  }

  static Future<void> saveFavoriteActions(List<String> actions) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_keyFavoriteActions, actions);
  }

  static Future<List<String>> getRecentTools() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getStringList(_keyRecentTools) ?? [];
  }

  static Future<void> recordToolUsage(String toolName) async {
    final prefs = await SharedPreferences.getInstance();
    final current = prefs.getStringList(_keyRecentTools) ?? [];
    final updated = [toolName, ...current.where((t) => t != toolName)].take(6).toList();
    await prefs.setStringList(_keyRecentTools, updated);
  }

  /// Applies only genuine native actions that have their required permissions granted.
  static Future<SmartModeResult> activateMode(SmartModeId mode) async {
    final perms = await NativeBridge.checkPermissions();
    final a11y = perms['accessibility'] ?? false;
    final overlay = perms['overlay'] ?? false;
    final dnd = perms['dndAccess'] ?? false;

    final applied = <String>[];
    final missing = <String>[];

    final shorts = await NativeBridge.getShortsConfig();
    final blocker = await NativeBridge.getAppBlockerConfig();

    switch (mode) {
      case SmartModeId.study:
        if (a11y) {
          await NativeBridge.saveShortsConfig(
            mode: 'block',
            dailyLimit: (shorts['dailyLimit'] as int?) ?? 10,
            youtubeShorts: (shorts['youtubeShorts'] as bool?) ?? true,
            instagramReels: (shorts['instagramReels'] as bool?) ?? true,
            facebookReels: (shorts['facebookReels'] as bool?) ?? true,
            snapchatSpotlight: (shorts['snapchatSpotlight'] as bool?) ?? false,
            dedicatedShortApps: (shorts['dedicatedShortApps'] as bool?) ?? true,
            customShortApps: List<String>.from((shorts['customShortApps'] as List?) ?? []),
          );
          await NativeBridge.saveAppBlockerConfig(
            enabled: true,
            strictNow: false,
            blockedPackages: List<String>.from((blocker['blockedPackages'] as List?) ?? []),
            schedules: List<Map<String, dynamic>>.from(
              ((blocker['schedules'] as List?) ?? []).map((e) => Map<String, dynamic>.from(e as Map)),
            ),
          );
          applied.add('Shorts blocked & App Blocker enabled');
        } else {
          missing.add('Accessibility Service (for Shorts & App Blocker)');
        }
        await NativeBridge.setKeepScreenOn(true);
        applied.add('Keep Screen Awake ON');
        await NativeBridge.setRingerMode(1);
        applied.add('Ringer set to Vibrate');
        break;

      case SmartModeId.work:
        if (a11y) {
          await NativeBridge.saveShortsConfig(
            mode: 'limit',
            dailyLimit: (shorts['dailyLimit'] as int?) ?? 10,
            youtubeShorts: (shorts['youtubeShorts'] as bool?) ?? true,
            instagramReels: (shorts['instagramReels'] as bool?) ?? true,
            facebookReels: (shorts['facebookReels'] as bool?) ?? true,
            snapchatSpotlight: (shorts['snapchatSpotlight'] as bool?) ?? false,
            dedicatedShortApps: (shorts['dedicatedShortApps'] as bool?) ?? true,
            customShortApps: List<String>.from((shorts['customShortApps'] as List?) ?? []),
          );
          await NativeBridge.saveAppBlockerConfig(
            enabled: true,
            strictNow: false,
            blockedPackages: List<String>.from((blocker['blockedPackages'] as List?) ?? []),
            schedules: List<Map<String, dynamic>>.from(
              ((blocker['schedules'] as List?) ?? []).map((e) => Map<String, dynamic>.from(e as Map)),
            ),
          );
          applied.add('Scheduled App Blocker & Daily Shorts Limit active');
        } else {
          missing.add('Accessibility Service (for App Blocker)');
        }
        if (overlay && a11y) {
          await NativeBridge.setOverlayServiceEnabled(true);
          applied.add('Floating Controls ON');
        } else if (!overlay) {
          missing.add('Display Over Other Apps (for Floating Controls)');
        }
        break;

      case SmartModeId.sleep:
        if (overlay) {
          await NativeBridge.setExtraDim(enable: true, opacity: 0.45);
          applied.add('Extra Dim (45%) ON');
        } else {
          missing.add('Display Over Other Apps (for Extra Dim)');
        }
        if (a11y) {
          await NativeBridge.saveAppBlockerConfig(
            enabled: true,
            strictNow: true,
            blockedPackages: List<String>.from((blocker['blockedPackages'] as List?) ?? []),
            schedules: List<Map<String, dynamic>>.from(
              ((blocker['schedules'] as List?) ?? []).map((e) => Map<String, dynamic>.from(e as Map)),
            ),
          );
          applied.add('Strict App Blocker ON');
        } else {
          missing.add('Accessibility Service (for App Blocker)');
        }
        if (dnd) {
          await NativeBridge.setRingerMode(0);
          applied.add('Ringer set to Silent');
        } else {
          missing.add('Do Not Disturb Access (for Silent mode)');
        }
        await NativeBridge.setKeepScreenOn(false);
        break;

      case SmartModeId.travel:
        await NativeBridge.setExtraDim(enable: false, opacity: 0.35);
        await NativeBridge.setKeepScreenOn(false);
        await NativeBridge.setRingerMode(2);
        applied.add('Ringer Normal, Extra Dim OFF');
        if (overlay && a11y) {
          await NativeBridge.setOverlayServiceEnabled(true);
          applied.add('Floating Controls ON');
        } else if (!overlay) {
          missing.add('Display Over Other Apps (for Floating Controls)');
        }
        break;

      case SmartModeId.payment:
        final payCfg = await NativeBridge.getPaymentShieldConfig();
        await NativeBridge.savePaymentShieldConfig(
          autoHideOverlay: true,
          autoPauseAccessibility: (payCfg['autoPauseAccessibility'] as bool?) ?? false,
          customPackages: List<String>.from((payCfg['customPackages'] as List?) ?? []),
        );
        await NativeBridge.pauseForPayment(minutes: 5);
        applied.add('Payment Shield ON & Overlays paused for 5 min');
        break;

      case SmartModeId.custom:
        final cfg = await getCustomModeConfig();
        final sMode = (cfg['shortsMode'] as String?) ?? 'off';
        final useBlocker = (cfg['appBlocker'] as bool?) ?? false;
        final useDim = (cfg['extraDim'] as bool?) ?? false;
        final useAwake = (cfg['keepAwake'] as bool?) ?? false;
        final ringer = (cfg['ringerMode'] as int?) ?? 2;
        final paySafe = (cfg['paySafe'] as bool?) ?? false;

        if (sMode != 'off' || useBlocker) {
          if (a11y) {
            await NativeBridge.saveShortsConfig(
              mode: sMode,
              dailyLimit: (shorts['dailyLimit'] as int?) ?? 10,
              youtubeShorts: (shorts['youtubeShorts'] as bool?) ?? true,
              instagramReels: (shorts['instagramReels'] as bool?) ?? true,
              facebookReels: (shorts['facebookReels'] as bool?) ?? true,
              snapchatSpotlight: (shorts['snapchatSpotlight'] as bool?) ?? false,
              dedicatedShortApps: (shorts['dedicatedShortApps'] as bool?) ?? true,
              customShortApps: List<String>.from((shorts['customShortApps'] as List?) ?? []),
            );
            await NativeBridge.saveAppBlockerConfig(
              enabled: useBlocker,
              strictNow: false,
              blockedPackages: List<String>.from((blocker['blockedPackages'] as List?) ?? []),
              schedules: List<Map<String, dynamic>>.from(
                ((blocker['schedules'] as List?) ?? []).map((e) => Map<String, dynamic>.from(e as Map)),
              ),
            );
            applied.add('Blocker & Shorts rules updated');
          } else {
            missing.add('Accessibility Service (for Blocker & Shorts)');
          }
        }
        if (useDim) {
          if (overlay) {
            await NativeBridge.setExtraDim(enable: true, opacity: 0.35);
            applied.add('Extra Dim ON');
          } else {
            missing.add('Display Over Other Apps (for Extra Dim)');
          }
        } else {
          await NativeBridge.setExtraDim(enable: false, opacity: 0.35);
        }
        await NativeBridge.setKeepScreenOn(useAwake);
        if (ringer == 0 && !dnd) {
          missing.add('Do Not Disturb Access (for Silent mode)');
        } else {
          await NativeBridge.setRingerMode(ringer);
          applied.add('Ringer mode updated');
        }
        if (paySafe) {
          await NativeBridge.pauseForPayment(minutes: 5);
          applied.add('Payment Safe (5m) active');
        }
        break;
    }

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyActiveMode, mode.name);
    await recordToolUsage('Mode: ${modes.firstWhere((m) => m.id == mode).name}');
    return SmartModeResult(applied: applied, missingPermissions: missing);
  }
}
