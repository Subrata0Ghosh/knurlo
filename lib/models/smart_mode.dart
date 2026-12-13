import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../services/action_history_service.dart';
import '../services/native_bridge.dart';

enum SmartModeId { study, work, sleep, travel, payment, custom }

class SmartModeResult {
  final List<String> applied;
  final List<String> missingPermissions;

  const SmartModeResult({required this.applied, required this.missingPermissions});
}

class SmartModePreviewItem {
  final String label;
  final String changeDescription;
  final bool reversible;
  final String? missingPermission;

  const SmartModePreviewItem({
    required this.label,
    required this.changeDescription,
    this.reversible = true,
    this.missingPermission,
  });
}

class SmartModePreview {
  final SmartModeId mode;
  final List<SmartModePreviewItem> items;
  final List<String> missingPermissions;

  const SmartModePreview({
    required this.mode,
    required this.items,
    required this.missingPermissions,
  });
}

class EmergencyStopResult {
  final List<String> stopped;
  final List<String> lockedNotices;
  final List<String> preservedManual;

  const EmergencyStopResult({
    required this.stopped,
    required this.lockedNotices,
    required this.preservedManual,
  });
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
  static const String _keyPinnedBenchTools = 'modemint_pinned_bench_tools';
  static const String _keyRecentTools = 'modemint_recent_tools';

  static const List<String> defaultQuickActionIds = [
    'lock',
    'screenshot',
    'torch',
    'volume',
    'power',
    'awake',
  ];

  static const List<String> allQuickActionIds = [
    'lock',
    'screenshot',
    'torch',
    'volume',
    'power',
    'awake',
    'dim',
    'pay_safe',
    'notif',
  ];

  static const List<String> defaultPinnedBenchTools = [
    'Torch',
    'Keep Awake',
    'Extra Dim',
    'Mute Ring',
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
    if (list == null || list.isEmpty) return List<String>.from(defaultQuickActionIds);
    final valid = list.where((id) => allQuickActionIds.contains(id)).toList();
    return valid.isEmpty ? List<String>.from(defaultQuickActionIds) : valid;
  }

  static Future<void> saveFavoriteActions(List<String> actions) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_keyFavoriteActions, actions);
  }

  static Future<List<String>> getPinnedBenchTools() async {
    final prefs = await SharedPreferences.getInstance();
    final list = prefs.getStringList(_keyPinnedBenchTools);
    if (list == null || list.isEmpty) return List<String>.from(defaultPinnedBenchTools);
    return list;
  }

  static Future<void> savePinnedBenchTools(List<String> tools) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_keyPinnedBenchTools, tools);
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

  /// Preview what changes a Smart Mode will apply before activating.
  static Future<SmartModePreview> previewModeChanges(SmartModeId mode) async {
    final perms = await NativeBridge.checkPermissions();
    final a11y = perms['accessibility'] ?? false;
    final overlay = perms['overlay'] ?? false;
    final dnd = perms['dndAccess'] ?? false;

    final items = <SmartModePreviewItem>[];
    final missing = <String>[];

    switch (mode) {
      case SmartModeId.study:
        items.add(SmartModePreviewItem(
          label: 'Short-Video Guard',
          changeDescription: 'Blocks Shorts & Reels while allowing long videos',
          missingPermission: a11y ? null : 'Accessibility Service',
        ));
        items.add(SmartModePreviewItem(
          label: 'App Blocker',
          changeDescription: 'Enables distraction app blocker rules',
          missingPermission: a11y ? null : 'Accessibility Service',
        ));
        if (!a11y) missing.add('Accessibility Service');
        items.add(const SmartModePreviewItem(
          label: 'Keep Screen Awake',
          changeDescription: 'Turns ON cross-app Keep Screen Awake',
        ));
        items.add(const SmartModePreviewItem(
          label: 'Ringer Mode',
          changeDescription: 'Sets phone ringer to Vibrate',
        ));
        break;

      case SmartModeId.work:
        items.add(SmartModePreviewItem(
          label: 'Scheduled Blocker & Shorts Limit',
          changeDescription: 'Enables App Blocker + daily Shorts allowance',
          missingPermission: a11y ? null : 'Accessibility Service',
        ));
        if (!a11y) missing.add('Accessibility Service');
        items.add(SmartModePreviewItem(
          label: 'Floating Console',
          changeDescription: 'Ensures Floating Assistant overlay is active',
          missingPermission: (overlay || a11y) ? null : 'Overlay / Accessibility',
        ));
        if (!overlay && !a11y) missing.add('Display Over Other Apps');
        break;

      case SmartModeId.sleep:
        items.add(SmartModePreviewItem(
          label: 'Extra Dim Comfort Filter',
          changeDescription: 'Applies 45% low-light screen attenuation',
          missingPermission: overlay ? null : 'Display Over Other Apps',
        ));
        if (!overlay) missing.add('Display Over Other Apps');
        items.add(SmartModePreviewItem(
          label: 'Strict App Blocker',
          changeDescription: 'Blocks distracting apps during night wind-down',
          missingPermission: a11y ? null : 'Accessibility Service',
        ));
        if (!a11y) missing.add('Accessibility Service');
        items.add(SmartModePreviewItem(
          label: 'Silent Ringer',
          changeDescription: 'Switches ringer to Silent',
          missingPermission: dnd ? null : 'Do Not Disturb Access',
        ));
        if (!dnd) missing.add('Do Not Disturb Access');
        break;

      case SmartModeId.travel:
        items.add(const SmartModePreviewItem(
          label: 'Display & Ringer Reset',
          changeDescription: 'Sets Ringer Normal, turns off Extra Dim & Keep Awake',
        ));
        items.add(SmartModePreviewItem(
          label: 'Floating Console',
          changeDescription: 'Activates one-hand navigation & screenshot capsule',
          missingPermission: (overlay || a11y) ? null : 'Overlay / Accessibility',
        ));
        if (!overlay && !a11y) missing.add('Display Over Other Apps');
        break;

      case SmartModeId.payment:
        items.add(const SmartModePreviewItem(
          label: 'Payment Shield (5m)',
          changeDescription: 'Enables UPI/bank auto-hide & pauses overlays for 5 minutes',
          reversible: false,
        ));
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
          items.add(SmartModePreviewItem(
            label: 'Blocker & Shorts ($sMode)',
            changeDescription: 'App Blocker ${useBlocker ? "ON" : "OFF"}, Shorts=$sMode',
            missingPermission: a11y ? null : 'Accessibility Service',
          ));
          if (!a11y) missing.add('Accessibility Service');
        }
        items.add(SmartModePreviewItem(
          label: 'Extra Dim',
          changeDescription: useDim ? 'Turns ON (35%)' : 'Turns OFF',
          missingPermission: (useDim && !overlay) ? 'Display Over Other Apps' : null,
        ));
        if (useDim && !overlay) missing.add('Display Over Other Apps');
        items.add(SmartModePreviewItem(
          label: 'Keep Screen Awake',
          changeDescription: useAwake ? 'Turns ON' : 'Turns OFF',
        ));
        items.add(SmartModePreviewItem(
          label: 'Ringer Mode',
          changeDescription: 'Sets ringer to ${ringer == 0 ? "Silent" : (ringer == 1 ? "Vibrate" : "Normal")}',
          missingPermission: (ringer == 0 && !dnd) ? 'Do Not Disturb Access' : null,
        ));
        if (ringer == 0 && !dnd) missing.add('Do Not Disturb Access');
        if (paySafe) {
          items.add(const SmartModePreviewItem(
            label: 'Payment Pause (5m)',
            changeDescription: 'Hides floating overlays for 5 minutes',
            reversible: false,
          ));
        }
        break;
    }

    return SmartModePreview(
      mode: mode,
      items: items,
      missingPermissions: missing,
    );
  }

  /// Deactivates the current Smart Mode using compare-and-restore so manual user edits are kept.
  static Future<SafeRestoreReport?> deactivateActiveMode({
    String triggerSource = TriggerSource.manual,
  }) async {
    final active = await getActiveMode();
    if (active == null) return null;

    final pending = await ActionHistoryService.getLatestPendingModeSnapshot(active.name);
    await clearActiveMode();

    if (pending != null) {
      return ActionHistoryService.restoreSnapshotById(
        pending.id,
        triggerSource: triggerSource,
      );
    }

    final desc = modes.firstWhere((m) => m.id == active);
    await ActionHistoryService.recordEvent(
      actionName: 'Deactivated ${desc.name} Mode',
      category: HistoryCategory.mode,
      triggerSource: triggerSource,
      relatedRule: '${desc.name} Mode',
      details: 'Mode cleared (no reversible snapshot recorded)',
    );
    return null;
  }

  /// Emergency stop for active routines (respects Strict Focus Lock if currently active).
  static Future<EmergencyStopResult> stopAllActiveRoutines() async {
    final stopped = <String>[];
    final locked = <String>[];
    final preserved = <String>[];

    final active = await getActiveMode();
    if (active != null) {
      final desc = modes.firstWhere((m) => m.id == active);
      final report = await deactivateActiveMode(triggerSource: TriggerSource.manual);
      if (report != null) {
        if (report.restored.isNotEmpty) {
          stopped.add('${desc.name} Mode (${report.restored.join(", ")})');
        } else {
          stopped.add('${desc.name} Mode cleared');
        }
        preserved.addAll(report.skippedManual);
      } else {
        stopped.add('${desc.name} Mode cleared');
      }
    }

    if (await NativeBridge.getKeepScreenOnState()) {
      await NativeBridge.setKeepScreenOn(false);
      stopped.add('Keep Screen Awake OFF');
    }

    final dimCfg = await NativeBridge.getExtraDimSettings();
    if ((dimCfg['enabled'] as bool?) == true) {
      await NativeBridge.setExtraDim(
        enable: false,
        opacity: ((dimCfg['opacity'] as num?) ?? 0.35).toDouble(),
      );
      stopped.add('Extra Dim OFF');
    }

    final payCfg = await NativeBridge.getPaymentShieldConfig();
    if ((payCfg['isManualPaused'] as bool?) == true) {
      await NativeBridge.resumeFromPayment();
      stopped.add('Manual Pay Safe pause resumed');
    }

    final strictCfg = await NativeBridge.getStrictLockConfig();
    final strictActive = (strictCfg['isActive'] as bool?) ?? false;
    final strictSec = (strictCfg['remainingSeconds'] as int?) ?? 0;

    final blocker = await NativeBridge.getAppBlockerConfig();
    final blockerOn = (blocker['enabled'] as bool?) ?? false;
    final strictNow = (blocker['strictNow'] as bool?) ?? false;

    if (blockerOn || strictNow) {
      if (strictActive) {
        final mins = (strictSec / 60).ceil();
        locked.add('Strict Focus Lock active (~${mins}m left): App/Website Blocker stays enforced until expiration.');
      } else {
        await NativeBridge.saveAppBlockerConfig(
          enabled: false,
          strictNow: false,
          blockedPackages: List<String>.from((blocker['blockedPackages'] as List?) ?? []),
          schedules: List<Map<String, dynamic>>.from(
            ((blocker['schedules'] as List?) ?? []).map((e) => Map<String, dynamic>.from(e as Map)),
          ),
        );
        stopped.add('App Blocker turned OFF');
      }
    }

    await ActionHistoryService.recordEvent(
      actionName: 'Stop Active Routines',
      category: HistoryCategory.mode,
      triggerSource: TriggerSource.manual,
      relatedRule: 'Emergency Control',
      result: locked.isNotEmpty ? 'partial' : 'success',
      details: [
        if (stopped.isNotEmpty) 'Stopped: ${stopped.join("; ")}',
        if (locked.isNotEmpty) 'Protected: ${locked.join("; ")}',
      ].join(' • '),
    );

    return EmergencyStopResult(
      stopped: stopped,
      lockedNotices: locked,
      preservedManual: preserved,
    );
  }

  /// Applies only genuine native actions that have their required permissions granted,
  /// capturing a pre-activation baseline snapshot for compare-and-restore deactivation.
  static Future<SmartModeResult> activateMode(SmartModeId mode) async {
    final activeBefore = await getActiveMode();
    if (activeBefore != null && activeBefore != mode) {
      await deactivateActiveMode(triggerSource: TriggerSource.smartMode);
    }

    final baseline = await ActionHistoryService.captureSystemBaseline();
    final perms = await NativeBridge.checkPermissions();
    final a11y = perms['accessibility'] ?? false;
    final overlay = perms['overlay'] ?? false;
    final dnd = perms['dndAccess'] ?? false;
    final strictCfg = await NativeBridge.getStrictLockConfig();
    final strictActive = (strictCfg['isActive'] as bool?) ?? false;

    final applied = <String>[];
    final missing = <String>[];
    final snapItems = <SettingSnapshotItem>[];

    final shorts = await NativeBridge.getShortsConfig();
    final blocker = await NativeBridge.getAppBlockerConfig();

    void trackItem(String key, String label, dynamic appliedVal, {bool canVerify = true}) {
      snapItems.add(SettingSnapshotItem(
        key: key,
        label: label,
        originalValue: baseline[key],
        appliedValue: appliedVal,
        canVerify: canVerify,
      ));
    }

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
          trackItem('shortsMode', 'Short-Video Guard', 'block');
          await NativeBridge.saveAppBlockerConfig(
            enabled: true,
            strictNow: strictActive ? true : false,
            blockedPackages: List<String>.from((blocker['blockedPackages'] as List?) ?? []),
            schedules: List<Map<String, dynamic>>.from(
              ((blocker['schedules'] as List?) ?? []).map((e) => Map<String, dynamic>.from(e as Map)),
            ),
          );
          trackItem('appBlockerEnabled', 'App Blocker', true);
          applied.add('Shorts blocked & App Blocker enabled');
        } else {
          missing.add('Accessibility Service (for Shorts & App Blocker)');
        }
        await NativeBridge.setKeepScreenOn(true);
        trackItem('keepAwake', 'Keep Screen Awake', true);
        applied.add('Keep Screen Awake ON');
        await NativeBridge.setRingerMode(1);
        trackItem('ringerMode', 'Ringer Mode', 1);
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
          trackItem('shortsMode', 'Short-Video Guard', 'limit');
          await NativeBridge.saveAppBlockerConfig(
            enabled: true,
            strictNow: strictActive ? true : false,
            blockedPackages: List<String>.from((blocker['blockedPackages'] as List?) ?? []),
            schedules: List<Map<String, dynamic>>.from(
              ((blocker['schedules'] as List?) ?? []).map((e) => Map<String, dynamic>.from(e as Map)),
            ),
          );
          trackItem('appBlockerEnabled', 'App Blocker', true);
          applied.add('Scheduled App Blocker & Daily Shorts Limit active');
        } else {
          missing.add('Accessibility Service (for App Blocker)');
        }
        if (overlay && a11y) {
          await NativeBridge.setOverlayServiceEnabled(true);
          trackItem('overlayEnabled', 'Floating Controls', true);
          applied.add('Floating Controls ON');
        } else if (!overlay && !a11y) {
          missing.add('Display Over Other Apps (for Floating Controls)');
        }
        break;

      case SmartModeId.sleep:
        if (overlay) {
          await NativeBridge.setExtraDim(enable: true, opacity: 0.45);
          trackItem('extraDimEnabled', 'Extra Dim', true);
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
          trackItem('appBlockerEnabled', 'App Blocker', true);
          trackItem('appBlockerStrictNow', 'Strict Blocker Window', true);
          applied.add('Strict App Blocker ON');
        } else {
          missing.add('Accessibility Service (for App Blocker)');
        }
        if (dnd) {
          await NativeBridge.setRingerMode(0);
          trackItem('ringerMode', 'Ringer Mode', 0);
          applied.add('Ringer set to Silent');
        } else {
          missing.add('Do Not Disturb Access (for Silent mode)');
        }
        await NativeBridge.setKeepScreenOn(false);
        trackItem('keepAwake', 'Keep Screen Awake', false);
        break;

      case SmartModeId.travel:
        await NativeBridge.setExtraDim(enable: false, opacity: 0.35);
        trackItem('extraDimEnabled', 'Extra Dim', false);
        await NativeBridge.setKeepScreenOn(false);
        trackItem('keepAwake', 'Keep Screen Awake', false);
        final ringerOk = await NativeBridge.setRingerMode(2);
        if (ringerOk) {
          trackItem('ringerMode', 'Ringer Mode', 2);
          applied.add('Ringer Normal, Extra Dim OFF');
        } else {
          missing.add('Do Not Disturb Access (to exit Silent mode)');
          applied.add('Extra Dim OFF');
        }
        if (overlay && a11y) {
          await NativeBridge.setOverlayServiceEnabled(true);
          trackItem('overlayEnabled', 'Floating Controls', true);
          applied.add('Floating Controls ON');
        } else if (!overlay && !a11y) {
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
        trackItem('paymentAutoHide', 'Payment Shield Auto-Hide', true);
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
            trackItem('shortsMode', 'Short-Video Guard', sMode);
            if (!strictActive || useBlocker) {
              await NativeBridge.saveAppBlockerConfig(
                enabled: useBlocker,
                strictNow: strictActive ? true : false,
                blockedPackages: List<String>.from((blocker['blockedPackages'] as List?) ?? []),
                schedules: List<Map<String, dynamic>>.from(
                  ((blocker['schedules'] as List?) ?? []).map((e) => Map<String, dynamic>.from(e as Map)),
                ),
              );
              trackItem('appBlockerEnabled', 'App Blocker', useBlocker);
            }
            applied.add('Blocker & Shorts rules updated');
          } else {
            missing.add('Accessibility Service (for Blocker & Shorts)');
          }
        }
        if (useDim) {
          if (overlay) {
            await NativeBridge.setExtraDim(enable: true, opacity: 0.35);
            trackItem('extraDimEnabled', 'Extra Dim', true);
            applied.add('Extra Dim ON');
          } else {
            missing.add('Display Over Other Apps (for Extra Dim)');
          }
        } else {
          await NativeBridge.setExtraDim(enable: false, opacity: 0.35);
          trackItem('extraDimEnabled', 'Extra Dim', false);
        }
        await NativeBridge.setKeepScreenOn(useAwake);
        trackItem('keepAwake', 'Keep Screen Awake', useAwake);
        if (ringer == 0 && !dnd) {
          missing.add('Do Not Disturb Access (for Silent mode)');
        } else {
          await NativeBridge.setRingerMode(ringer);
          trackItem('ringerMode', 'Ringer Mode', ringer);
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
    final desc = modes.firstWhere((m) => m.id == mode);
    await recordToolUsage('Mode: ${desc.name}');

    String? snapId;
    if (snapItems.isNotEmpty) {
      snapId = await ActionHistoryService.saveRestoreSnapshot(
        kind: 'smart_mode',
        label: '${desc.name} Mode',
        items: snapItems,
        activeModeName: mode.name,
      );
    }

    await ActionHistoryService.recordEvent(
      actionName: 'Activated ${desc.name} Mode',
      category: HistoryCategory.mode,
      triggerSource: TriggerSource.smartMode,
      relatedRule: '${desc.name} Mode',
      result: missing.isNotEmpty ? (applied.isEmpty ? 'failed' : 'partial') : 'success',
      details: applied.isEmpty
          ? 'Missing permissions: ${missing.join(", ")}'
          : applied.join(' • '),
      reversible: snapId != null,
      undoSnapshotId: snapId,
    );

    return SmartModeResult(applied: applied, missingPermissions: missing);
  }
}
