import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../config/app_branding.dart';
import '../models/app_settings.dart';
import '../models/smart_mode.dart';
import '../services/action_history_service.dart';
import '../services/focus_stats_service.dart';
import '../services/native_bridge.dart';
import '../theme/app_theme.dart';
import '../widgets/modemint_components.dart';
import 'action_history_screen.dart';
import 'app_profiles_screen.dart';
import 'diagnostics_screen.dart';
import 'help_fullscreen_guide.dart';
import 'permission_centre_screen.dart';
import 'onboarding_screen.dart';

class SettingsScreen extends StatefulWidget {
  final ThemeController themeController;

  const SettingsScreen({super.key, required this.themeController});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> with WidgetsBindingObserver {
  bool _chargingAlertEnabled = false;
  int _chargingTargetLevel = 90;
  bool _quickNotificationEnabled = true;
  bool _notificationsAllowed = true;
  bool _strictLockActive = false;
  bool _deviceAdminActive = false;
  int _historyRetentionDays = 30;
  Map<String, bool> _padConfig = {
    'showLock': true,
    'showPower': true,
    'showVolume': true,
    'showScreenshot': true,
    'showPaySafe': true,
    'showHide': true,
  };
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadSettings();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _loadSettings();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> _loadSettings() async {
    final charging = await NativeBridge.getChargingAlertConfig();
    final pad = await NativeBridge.getControlPadConfig();
    final strictCfg = await NativeBridge.getStrictLockConfig();
    final quickNotif = await NativeBridge.getQuickNotificationEnabled();
    final perms = await NativeBridge.checkPermissions();
    final retDays = await ActionHistoryService.getRetentionDays();
    if (mounted) {
      setState(() {
        _chargingAlertEnabled = (charging['enabled'] as bool?) ?? false;
        _chargingTargetLevel = (charging['targetLevel'] as int?) ?? 90;
        _quickNotificationEnabled = quickNotif;
        _notificationsAllowed = perms['notification'] ?? true;
        _strictLockActive = (strictCfg['isActive'] as bool?) ?? false;
        _deviceAdminActive = (strictCfg['deviceAdminActive'] as bool?) ?? false;
        _padConfig = pad;
        _historyRetentionDays = retDays;
        _loading = false;
      });
    }
  }

  Future<void> _exportBackup() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final shorts = await NativeBridge.getShortsConfig();
      final blocker = await NativeBridge.getAppBlockerConfig();
      final websites = await NativeBridge.getWebsiteBlockerConfig();
      final payment = await NativeBridge.getPaymentShieldConfig();
      final wp = await NativeBridge.getWallpaperConfig();
      final favorites = await SmartModeController.getFavoriteActions();
      final customMode = await SmartModeController.getCustomModeConfig();
      final appProfiles = await NativeBridge.getAppProfilesConfig();
      final retentionDays = await ActionHistoryService.getRetentionDays();
      final focusSection = await FocusStatsService.exportBackupSection();
      final appDailyLimits = await NativeBridge.getAppDailyLimits();
      final batteryAlerts = await NativeBridge.getBatteryAlertsConfig();
      final extraDim = await NativeBridge.getExtraDimSettings();
      final pinnedBench = await SmartModeController.getPinnedBenchTools();
      final overlaySettings = AppSettings();
      await overlaySettings.load();

      final backup = {
        'app': AppBranding.appName,
        'version': 5,
        'exportedAt': DateTime.now().toIso8601String(),
        'theme': widget.themeController.mode.name,
        'favoriteActions': favorites,
        'pinnedBenchTools': pinnedBench,
        'customMode': customMode,
        'appProfiles': appProfiles,
        'appDailyLimits': appDailyLimits,
        'batteryAlerts': batteryAlerts,
        'extraDim': extraDim,
        'focus': focusSection,
        'historyRetentionDays': retentionDays,
        'chargingAlert': {'enabled': _chargingAlertEnabled, 'targetLevel': _chargingTargetLevel},
        'controlPad': _padConfig,
        'shorts': shorts,
        'blocker': blocker,
        'websites': websites,
        'payment': payment,
        'wallpaperSettings': {
          'enabled': wp['enabled'] == true,
          'mode': wp['mode'],
          'source': wp['source'],
          'target': wp['target'],
          'intervalMinutes': wp['intervalMinutes'],
          'shuffleRandom': wp['shuffleRandom'],
        },
        'overlaySettings': {
          'hideInLandscape': overlaySettings.hideInLandscape,
          'autoDockIdle': overlaySettings.autoDockIdle,
          'dockOpacity': overlaySettings.dockOpacity,
          'activeOpacity': overlaySettings.activeOpacity,
          'pillSize': overlaySettings.pillSize,
          'pillPosition': overlaySettings.pillPosition,
          'navBottomMarginDp': overlaySettings.navBottomMarginDp,
          'edgeYPercent': overlaySettings.edgeYPercent,
          'doubleTapLock': overlaySettings.doubleTapLock,
          'swipeVolume': overlaySettings.swipeVolume,
          'hapticFeedback': overlaySettings.hapticFeedback,
          'persistentNotification': overlaySettings.persistentNotification,
        },
        'pillPosition': prefs.getString('pill_position') ?? overlaySettings.pillPosition,
        'pillSize': prefs.getString('pill_size') ?? overlaySettings.pillSize,
      };

      final ok = await NativeBridge.exportBackupJson(const JsonEncoder.withIndent('  ').convert(backup));
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(ok ? 'Backup exported cleanly.' : 'Backup export cancelled.')),
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not export backup.')),
        );
      }
    }
  }

  Future<void> _importBackup() async {
    if (_strictLockActive) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Backup restore is locked while Strict Focus Lock is active.'),
          ),
        );
      }
      return;
    }
    final raw = await NativeBridge.importBackupJson();
    if (raw == null || raw.isEmpty) return;

    try {
      final data = jsonDecode(raw) as Map<String, dynamic>;
      if (data['app'] != AppBranding.appName && data['app'] != 'Azovyn' && data['app'] != 'ModeMint') {
        throw FormatException('Not a valid ${AppBranding.appName} backup');
      }

      if (data['favoriteActions'] is List) {
        await SmartModeController.saveFavoriteActions(
          List<String>.from(data['favoriteActions'] as List),
        );
      }
      if (data['customMode'] is Map) {
        await SmartModeController.saveCustomModeConfig(
          Map<String, dynamic>.from(data['customMode'] as Map),
        );
      }
      if (data['controlPad'] is Map) {
        final pad = (data['controlPad'] as Map).map((k, v) => MapEntry(k.toString(), v == true));
        await NativeBridge.saveControlPadConfig(pad);
        setState(() => _padConfig = pad);
      }
      if (data['chargingAlert'] is Map) {
        final ca = data['chargingAlert'] as Map;
        final en = ca['enabled'] == true;
        final lvl = (ca['targetLevel'] as num?)?.toInt() ?? 90;
        await NativeBridge.saveChargingAlertConfig(enabled: en, targetLevel: lvl);
        setState(() {
          _chargingAlertEnabled = en;
          _chargingTargetLevel = lvl;
        });
      }
      if (data['shorts'] is Map) {
        final s = data['shorts'] as Map;
        await NativeBridge.saveShortsConfig(
          mode: (s['mode'] as String?) ?? 'off',
          dailyLimit: (s['dailyLimit'] as num?)?.toInt() ?? 10,
          youtubeShorts: s['youtubeShorts'] != false,
          instagramReels: s['instagramReels'] != false,
          facebookReels: s['facebookReels'] != false,
          snapchatSpotlight: s['snapchatSpotlight'] == true,
          dedicatedShortApps: s['dedicatedShortApps'] != false,
          customShortApps: List<String>.from((s['customShortApps'] as List?) ?? []),
        );
      }
      if (data['blocker'] is Map) {
        final b = data['blocker'] as Map;
        await NativeBridge.saveAppBlockerConfig(
          enabled: b['enabled'] == true,
          strictNow: b['strictNow'] == true,
          blockedPackages: List<String>.from((b['blockedPackages'] as List?) ?? []),
          schedules: List<Map<String, dynamic>>.from(
            ((b['schedules'] as List?) ?? []).map((e) => Map<String, dynamic>.from(e as Map)),
          ),
        );
      }
      if (data['websites'] is Map) {
        final w = data['websites'] as Map;
        await NativeBridge.saveWebsiteBlockerConfig(
          enabled: w['enabled'] == true,
          followSchedule: w['followSchedule'] == true,
          blockedWebsites: List<String>.from((w['blockedWebsites'] as List?) ?? []),
        );
      }
      if (data['payment'] is Map) {
        final p = data['payment'] as Map;
        await NativeBridge.savePaymentShieldConfig(
          autoHideOverlay: p['autoHideOverlay'] != false,
          autoPauseAccessibility: p['autoPauseAccessibility'] == true,
          customPackages: List<String>.from((p['customPackages'] as List?) ?? []),
        );
      }

      final settings = AppSettings();
      await settings.load();
      if (data['overlaySettings'] is Map) {
        final ov = data['overlaySettings'] as Map;
        if (ov['hideInLandscape'] is bool) settings.hideInLandscape = ov['hideInLandscape'] == true;
        if (ov['autoDockIdle'] is bool) settings.autoDockIdle = ov['autoDockIdle'] == true;
        if (ov['dockOpacity'] is num) settings.dockOpacity = (ov['dockOpacity'] as num).toDouble();
        if (ov['activeOpacity'] is num) settings.activeOpacity = (ov['activeOpacity'] as num).toDouble();
        if (ov['pillSize'] is String) settings.pillSize = ov['pillSize'] as String;
        if (ov['pillPosition'] is String) settings.pillPosition = ov['pillPosition'] as String;
        if (ov['navBottomMarginDp'] is num) settings.navBottomMarginDp = (ov['navBottomMarginDp'] as num).toInt();
        if (ov['edgeYPercent'] is num) settings.edgeYPercent = (ov['edgeYPercent'] as num).toDouble();
        if (ov['doubleTapLock'] is bool) settings.doubleTapLock = ov['doubleTapLock'] == true;
        if (ov['swipeVolume'] is bool) settings.swipeVolume = ov['swipeVolume'] == true;
        if (ov['hapticFeedback'] is bool) settings.hapticFeedback = ov['hapticFeedback'] == true;
        if (ov['persistentNotification'] is bool) {
          settings.persistentNotification = ov['persistentNotification'] == true;
          await NativeBridge.setQuickNotificationEnabled(settings.persistentNotification);
        }
      }
      if (data['pillPosition'] is String) settings.pillPosition = data['pillPosition'] as String;
      if (data['pillSize'] is String) settings.pillSize = data['pillSize'] as String;
      await settings.saveAndSync();

      if (data['theme'] is String) {
        final tMode = switch (data['theme']) {
          'dark' => ThemeMode.dark,
          'system' => ThemeMode.system,
          _ => ThemeMode.light,
        };
        await widget.themeController.setMode(tMode);
      }
      if (data['pinnedBenchTools'] is List) {
        await SmartModeController.savePinnedBenchTools(
          List<String>.from(data['pinnedBenchTools'] as List),
        );
      }
      if (data['wallpaperSettings'] is Map) {
        final ws = data['wallpaperSettings'] as Map;
        await NativeBridge.saveWallpaperConfig(
          enabled: ws['enabled'] == true,
          mode: (ws['mode'] as String?) ?? 'shuffle',
          source: (ws['source'] as String?) ?? 'gallery',
          target: (ws['target'] as String?) ?? 'both',
          intervalMinutes: (ws['intervalMinutes'] as num?)?.toInt() ?? 60,
          shuffleRandom: ws['shuffleRandom'] != false,
        );
      }
      if (data['appDailyLimits'] is Map) {
        final rawLimits = (data['appDailyLimits'] as Map).map(
          (k, v) => MapEntry(k.toString(), (v as num?)?.toInt() ?? 0),
        );
        await NativeBridge.saveAppDailyLimits(rawLimits);
      }
      if (data['batteryAlerts'] is Map) {
        final ba = data['batteryAlerts'] as Map;
        await NativeBridge.saveBatteryAlertsConfig(
          lowBatteryEnabled: ba['lowBatteryEnabled'] == true,
          overheatEnabled: ba['overheatEnabled'] == true,
        );
      }
      if (data['extraDim'] is Map) {
        final ed = data['extraDim'] as Map;
        await NativeBridge.setExtraDim(
          enable: ed['enabled'] == true,
          opacity: (ed['opacity'] as num?)?.toDouble() ?? 0.35,
          warmth: (ed['warmth'] as num?)?.toDouble() ?? 0.0,
        );
      }

      if (data['appProfiles'] is Map) {
        final ap = data['appProfiles'] as Map;
        if (ap['enabled'] is bool) {
          await NativeBridge.setContextProfilesEnabled(ap['enabled'] == true);
        }
        if (ap['defaultProfile'] is Map) {
          await NativeBridge.saveAppProfile(Map<String, dynamic>.from(ap['defaultProfile'] as Map));
        }
        if (ap['profiles'] is List) {
          for (final item in (ap['profiles'] as List)) {
            if (item is Map) {
              await NativeBridge.saveAppProfile(Map<String, dynamic>.from(item));
            }
          }
        }
      }
      if (data['historyRetentionDays'] is num) {
        await ActionHistoryService.setRetentionDays((data['historyRetentionDays'] as num).toInt());
      }
      if (data['focus'] is Map) {
        await FocusStatsService.restoreBackupSection(Map<String, dynamic>.from(data['focus'] as Map));
      }
      await ActionHistoryService.recordEvent(
        actionName: 'Settings Backup Restored',
        category: HistoryCategory.mode,
        triggerSource: TriggerSource.manual,
        relatedRule: 'JSON Backup',
      );
      await _loadSettings();

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('${AppBranding.appName} settings restored successfully.')),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Invalid or unreadable backup file.')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = AppTheme.of(context);

    return Scaffold(
      appBar: const ModeMintAppBar(
        title: 'Settings',
        subtitle: 'Appearance, backups & integrations',
      ),
      body: _loading
          ? Center(child: CircularProgressIndicator(color: c.mint))
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
              children: [
                const SectionHeader(title: 'Appearance'),
                const SizedBox(height: 10),
                DashboardCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Theme Mode', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: c.textPrimary)),
                      const SizedBox(height: 10),
                      SizedBox(
                        width: double.infinity,
                        child: SegmentedButton<ThemeMode>(
                          segments: const [
                            ButtonSegment(value: ThemeMode.dark, icon: Icon(Icons.dark_mode_outlined, size: 16), label: Text('Dark')),
                            ButtonSegment(value: ThemeMode.light, icon: Icon(Icons.light_mode_outlined, size: 16), label: Text('Light')),
                            ButtonSegment(value: ThemeMode.system, icon: Icon(Icons.brightness_auto_outlined, size: 16), label: Text('Auto')),
                          ],
                          selected: {widget.themeController.mode},
                          onSelectionChanged: (sel) => widget.themeController.setMode(sel.first),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),

                const SectionHeader(title: 'Customizable Floating Control Pad'),
                const SizedBox(height: 10),
                DashboardCard(
                  child: Column(
                    children: [
                      _padSwitch('Lock Screen button', 'showLock'),
                      _padSwitch('Power Menu button', 'showPower'),
                      _padSwitch('Volume (- / + / Mute) row', 'showVolume'),
                      _padSwitch('Screenshot button', 'showScreenshot'),
                      _padSwitch('Pay Safe (5 min) shortcut', 'showPaySafe'),
                      _padSwitch('Hide 30 min snooze', 'showHide'),
                    ],
                  ),
                ),
                const SizedBox(height: 18),

                const SectionHeader(title: 'Notifications'),
                const SizedBox(height: 10),
                if (!_notificationsAllowed) ...[
                  DashboardCard(
                    child: Row(
                      children: [
                        Icon(Icons.notifications_off_outlined, color: c.ochre, size: 20),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'Android notification permission is off. Quick controls, battery target & Focus alerts are muted until allowed.',
                            style: TextStyle(fontSize: 12, color: c.textSecondary, height: 1.35),
                          ),
                        ),
                        const SizedBox(width: 8),
                        TextButton(
                          onPressed: () async {
                            await Navigator.push(
                              context,
                              MaterialPageRoute(builder: (_) => const PermissionCentreScreen()),
                            );
                            await _loadSettings();
                          },
                          child: Text('Allow', style: TextStyle(color: c.ochre, fontWeight: FontWeight.w700)),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                ],
                DashboardCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text('Quick Controls Notification',
                            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: c.textPrimary)),
                        subtitle: Text(
                          _quickNotificationEnabled
                              ? 'Shows Vol -, Vol +, Lock, Power & Pay Safe in notification shade.'
                              : 'Hidden — floating button uses Accessibility overlay silently.',
                          style: TextStyle(fontSize: 12, color: c.textSecondary),
                        ),
                        value: _quickNotificationEnabled,
                        onChanged: (v) async {
                          setState(() => _quickNotificationEnabled = v);
                          await NativeBridge.setQuickNotificationEnabled(v);
                        },
                      ),
                      const Divider(),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text('Battery Target Notification',
                            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: c.textPrimary)),
                        subtitle: Text(
                          'Notifies while ${AppBranding.appName} service is active when battery reaches $_chargingTargetLevel%.',
                          style: TextStyle(fontSize: 12, color: c.textSecondary),
                        ),
                        value: _chargingAlertEnabled,
                        onChanged: (v) async {
                          setState(() => _chargingAlertEnabled = v);
                          await NativeBridge.saveChargingAlertConfig(
                            enabled: _chargingAlertEnabled,
                            targetLevel: _chargingTargetLevel,
                          );
                        },
                      ),
                      if (_chargingAlertEnabled) ...[
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 8,
                          children: [80, 85, 90, 95, 100].map((lvl) {
                            final selected = _chargingTargetLevel == lvl;
                            return ChoiceChip(
                              label: Text('$lvl%'),
                              selected: selected,
                              onSelected: (_) async {
                                setState(() => _chargingTargetLevel = lvl);
                                await NativeBridge.saveChargingAlertConfig(
                                  enabled: _chargingAlertEnabled,
                                  targetLevel: lvl,
                                );
                              },
                            );
                          }).toList(),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 18),

                const SectionHeader(title: 'System & Integrations'),
                const SizedBox(height: 10),
                DashboardCard(
                  child: Column(
                    children: [
                      SettingsTile(
                        icon: Icons.security_rounded,
                        title: 'Permission Centre',
                        subtitle: 'Review permissions & Accessibility disclosure',
                        trailing: Icon(Icons.chevron_right_rounded, color: c.textSecondary),
                        onTap: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(builder: (_) => const PermissionCentreScreen()),
                          );
                        },
                      ),
                      const Divider(),
                      SettingsTile(
                        icon: _deviceAdminActive ? Icons.verified_user_rounded : Icons.admin_panel_settings_outlined,
                        title: 'Uninstall Protection (Device Admin)',
                        subtitle: _strictLockActive
                            ? 'Locked while Strict Focus Lock is active'
                            : (_deviceAdminActive
                                ? 'Active — prevents accidental app uninstall'
                                : 'Enable OS-level uninstall protection for Strict Focus Lock'),
                        iconColor: _deviceAdminActive ? c.mint : c.warning,
                        trailing: Switch(
                          value: _deviceAdminActive,
                          onChanged: (v) async {
                            if (!v && _strictLockActive) {
                              if (mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text('Cannot disable Device Admin while Strict Focus Lock is active.'),
                                  ),
                                );
                              }
                              return;
                            }
                            if (v) {
                              await NativeBridge.requestDeviceAdmin();
                            } else {
                              await NativeBridge.removeDeviceAdmin();
                            }
                            await _loadSettings();
                          },
                        ),
                      ),
                      const Divider(),
                      SettingsTile(
                        icon: Icons.auto_awesome_outlined,
                        title: 'Setup Suite (Onboarding)',
                        subtitle: 'Replay initial permission & feature setup tour',
                        iconColor: c.violet,
                        trailing: Icon(Icons.chevron_right_rounded, color: c.textSecondary),
                        onTap: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(builder: (_) => const OnboardingScreen()),
                          );
                        },
                      ),
                      const Divider(),
                      SettingsTile(
                        icon: Icons.widgets_outlined,
                        title: 'Home-Screen Widget & Quick Tiles',
                        subtitle: 'Long-press launcher → Widgets → ${AppBranding.appName} Quick Controls, or add Lock/Power/Volume tiles in Quick Settings.',
                        iconColor: c.teal,
                      ),
                      const Divider(),
                      SettingsTile(
                        icon: Icons.sports_esports_outlined,
                        title: 'Fullscreen & Gaming Guide',
                        subtitle: 'Landscape auto-hide & edge docking tips',
                        trailing: Icon(Icons.chevron_right_rounded, color: c.textSecondary),
                        onTap: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(builder: (_) => const HelpFullscreenGuide()),
                          );
                        },
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),

                const SectionHeader(title: 'Local Backup & Restore'),
                const SizedBox(height: 10),
                DashboardCard(
                  child: Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: c.mint,
                            side: BorderSide(color: c.mint.withValues(alpha: 0.45)),
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                          icon: const Icon(Icons.upload_file_rounded, size: 18),
                          label: const Text('Export JSON', style: TextStyle(fontWeight: FontWeight.w700)),
                          onPressed: _exportBackup,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: c.teal,
                            side: BorderSide(color: c.teal.withValues(alpha: 0.45)),
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                          icon: const Icon(Icons.download_rounded, size: 18),
                          label: const Text('Restore JSON', style: TextStyle(fontWeight: FontWeight.w700)),
                          onPressed: _importBackup,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),

                const SectionHeader(title: 'Control System & Privacy'),
                const SizedBox(height: 10),
                DashboardCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SettingsTile(
                        icon: Icons.layers_outlined,
                        title: 'Context App Profiles',
                        subtitle: 'Customize floating controls & opacity per foreground app',
                        iconColor: c.signal,
                        trailing: Icon(Icons.chevron_right_rounded, color: c.textSecondary),
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(builder: (_) => const AppProfilesScreen()),
                        ),
                      ),
                      const Divider(),
                      SettingsTile(
                        icon: Icons.health_and_safety_outlined,
                        title: 'Device Reliability & Self-Check',
                        subtitle: 'Verify services, schedules, OEM guide & export diagnostics',
                        iconColor: c.sage,
                        trailing: Icon(Icons.chevron_right_rounded, color: c.textSecondary),
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(builder: (_) => const DiagnosticsScreen()),
                        ),
                      ),
                      const Divider(),
                      SettingsTile(
                        icon: Icons.history_rounded,
                        title: 'Action History & Safe Restore',
                        subtitle: 'Review changes, safely undo routines, or stop active modes',
                        iconColor: c.cobalt,
                        trailing: Icon(Icons.chevron_right_rounded, color: c.textSecondary),
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(builder: (_) => const ActionHistoryScreen()),
                        ),
                      ),
                      const Divider(),
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text('History Retention Window',
                                      style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: c.textPrimary)),
                                  Text('Auto-prunes local entries older than $_historyRetentionDays days',
                                      style: TextStyle(fontSize: 11.5, color: c.textSecondary)),
                                ],
                              ),
                            ),
                            DropdownButton<int>(
                              value: const [7, 30, 90, 365].contains(_historyRetentionDays)
                                  ? _historyRetentionDays
                                  : 30,
                              underline: const SizedBox.shrink(),
                              items: const [
                                DropdownMenuItem(value: 7, child: Text('7d')),
                                DropdownMenuItem(value: 30, child: Text('30d')),
                                DropdownMenuItem(value: 90, child: Text('90d')),
                                DropdownMenuItem(value: 365, child: Text('365d')),
                              ],
                              onChanged: (d) async {
                                if (d == null) return;
                                await ActionHistoryService.setRetentionDays(d);
                                if (mounted) setState(() => _historyRetentionDays = d);
                              },
                            ),
                          ],
                        ),
                      ),
                      const Divider(),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: () async {
                                final messenger = ScaffoldMessenger.of(context);
                                final ok = await ConfirmationBottomSheet.show(
                                  context,
                                  icon: Icons.delete_sweep_outlined,
                                  title: 'Clear Action History?',
                                  body: 'Clears timeline events locally while preserving active mode safety snapshots.',
                                  confirmLabel: 'Clear History',
                                );
                                if (!ok) return;
                                await ActionHistoryService.clearAllHistory();
                                messenger.showSnackBar(
                                  const SnackBar(content: Text('Action history cleared')),
                                );
                              },
                              icon: const Icon(Icons.history_toggle_off_rounded, size: 16),
                              label: const Text('Clear History'),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: () async {
                                final messenger = ScaffoldMessenger.of(context);
                                final ok = await ConfirmationBottomSheet.show(
                                  context,
                                  icon: Icons.cleaning_services_outlined,
                                  title: 'Clear Diagnostic Logs?',
                                  body: 'Removes local error logs without affecting permissions or app profiles.',
                                  confirmLabel: 'Clear Logs',
                                );
                                if (!ok) return;
                                await NativeBridge.clearDiagnosticLogs();
                                messenger.showSnackBar(
                                  const SnackBar(content: Text('Diagnostic error logs cleared')),
                                );
                              },
                              icon: const Icon(Icons.bug_report_outlined, size: 16),
                              label: const Text('Clear Logs'),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'All app profiles, history logs, and diagnostic checks are stored 100% locally on your device. No analytics SDKs, cloud uploads, or keystroke/screen-content scraping.',
                        style: TextStyle(fontSize: 11, color: c.textMuted, height: 1.35),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),

                const SectionHeader(title: 'About ${AppBranding.appName}'),
                const SizedBox(height: 10),
                DashboardCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const AzovynLogo(size: 40),
                          const SizedBox(width: 12),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(AppBranding.appName,
                                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: c.textPrimary)),
                              Text('${AppBranding.tagline} • v${AppBranding.version}',
                                  style: TextStyle(fontSize: 12, color: c.textSecondary)),
                            ],
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Text(
                        AppBranding.shortDescription,
                        style: TextStyle(fontSize: 12.5, color: c.textSecondary, height: 1.4),
                      ),
                      const SizedBox(height: 10),
                      const Divider(),
                      SettingsTile(
                        icon: Icons.privacy_tip_outlined,
                        title: 'Privacy Policy & Data Safety',
                        subtitle: 'On-device data handling & AccessibilityService disclosure',
                        iconColor: c.cobalt,
                        trailing: Icon(Icons.chevron_right_rounded, color: c.textSecondary),
                        onTap: () => _showPrivacyPolicySheet(c),
                      ),
                    ],
                  ),
                ),
              ],
            ),
    );
  }

  void _showPrivacyPolicySheet(KnurloColors c) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: c.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.72,
        maxChildSize: 0.92,
        minChildSize: 0.45,
        builder: (ctx, controller) => ListView(
          controller: controller,
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 28),
          children: [
            Center(
              child: Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(color: c.border, borderRadius: BorderRadius.circular(2)),
              ),
            ),
            const SizedBox(height: 14),
            Text('Privacy Policy & Data Safety', style: AppTheme.editorialDisplay(ctx, size: 22)),
            const SizedBox(height: 4),
            Text('100% On-Device Processing • Zero Cloud Collection',
                style: AppTheme.studioLabel(ctx, size: 10, color: c.cobalt)),
            const SizedBox(height: 14),
            _policyBlock(
              c,
              '1. Zero Data Collection or Sharing',
              '${AppBranding.appName} contains no analytics SDKs, ad networks, telemetry servers, or remote APIs. Your app profiles, schedules, focus timers, action history, and diagnostic logs are stored exclusively on your device.',
            ),
            _policyBlock(
              c,
              '2. AccessibilityService Disclosure',
              'Used strictly on-device when enabled by you to: perform virtual Lock Screen, Power Menu, and Screenshot actions; adapt per-app floating controls; auto-hide overlays over banking/UPI apps; and enforce your App Blocker, specific Website Blocker rules, and Short-Video Guard. ${AppBranding.appName} never captures passwords, keystrokes, messages, or payment information.',
            ),
            _policyBlock(
              c,
              '3. Usage Access & Overlays',
              'Usage Access (PACKAGE_USAGE_STATS) reads local device screen-time summaries for the Digital Wellbeing tab. Display Over Other Apps shows the floating hardware console and calibrated Extra Dim filter.',
            ),
            _policyBlock(
              c,
              '4. Optional Device Administrator',
              'Used strictly when you activate a timed Strict Focus Lock to prevent accidental uninstallation until your chosen timer expires automatically.',
            ),
            _policyBlock(
              c,
              '5. Developer Contact',
              'For privacy questions or support, email technorchid.dev@gmail.com.',
            ),
          ],
        ),
      ),
    );
  }

  Widget _policyBlock(KnurloColors c, String title, String body) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: StudioSheet(
        padding: const EdgeInsets.all(13),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: c.textPrimary)),
            const SizedBox(height: 5),
            Text(body, style: TextStyle(fontSize: 12, color: c.textSecondary, height: 1.4)),
          ],
        ),
      ),
    );
  }

  Widget _padSwitch(String label, String key) {
    final c = AppTheme.of(context);
    return SwitchListTile(
      contentPadding: EdgeInsets.zero,
      dense: true,
      title: Text(label, style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: c.textPrimary)),
      value: _padConfig[key] ?? true,
      onChanged: (v) async {
        setState(() => _padConfig[key] = v);
        await NativeBridge.saveControlPadConfig(_padConfig);
      },
    );
  }
}
