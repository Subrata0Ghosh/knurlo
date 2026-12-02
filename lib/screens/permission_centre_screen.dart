import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../config/app_branding.dart';
import '../services/native_bridge.dart';
import '../theme/app_theme.dart';
import '../widgets/modemint_components.dart';
import 'diagnostics_screen.dart';

class PermissionCentreScreen extends StatefulWidget {
  const PermissionCentreScreen({super.key});

  @override
  State<PermissionCentreScreen> createState() => _PermissionCentreScreenState();
}

class _PermissionCentreScreenState extends State<PermissionCentreScreen> with WidgetsBindingObserver {
  static const String _keyA11yDisclosureAccepted = 'modemint_a11y_disclosure_accepted';

  Map<String, bool> _perms = {};
  bool _loading = true;
  bool _a11yConsented = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _refresh();
    }
  }

  Future<void> _refresh() async {
    final perms = await NativeBridge.checkPermissions();
    final prefs = await SharedPreferences.getInstance();
    final consented = prefs.getBool(_keyA11yDisclosureAccepted) ?? false;
    if (mounted) {
      setState(() {
        _perms = perms;
        _a11yConsented = consented;
        _loading = false;
      });
    }
  }

  Future<void> _handleEnableAccessibility() async {
    if (!_a11yConsented || _perms['accessibility'] != true) {
      final agreed = await ConfirmationBottomSheet.show(
        context,
        icon: Icons.accessibility_new_rounded,
        title: 'Accessibility Service Disclosure',
        body: '${AppBranding.appName} uses Android AccessibilityService strictly on-device for:\n'
            '• Virtual hardware actions (Screen Lock, Power Menu, Screenshot).\n'
            '• Short-video (Reels/Shorts) limiting & specific domain/app blocking.\n'
            '• Detecting UPI payment screens to auto-hide overlays for safety.\n\n'
            'What ${AppBranding.appName} inspects: Active foreground package name, browser URL bar domain (only when Website Blocker is enabled), and short-video player view IDs when blocking is active. Banking & UPI inputs are never inspected.\n'
            'No keystrokes, passwords, notifications, or personal data leave your device.',
        confirmLabel: 'I Agree & Open Settings',
      );
      if (agreed != true) return;
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_keyA11yDisclosureAccepted, true);
      if (mounted) setState(() => _a11yConsented = true);
    }
    await NativeBridge.openAccessibilitySettings();
  }

  @override
  Widget build(BuildContext context) {
    final c = AppTheme.of(context);
    final a11yGranted = _perms['accessibility'] ?? false;
    final a11yRunning = _perms['accessibilityRunning'] ?? false;
    final overlayGranted = _perms['overlay'] ?? false;
    final notifGranted = _perms['notification'] ?? false;
    final usageGranted = _perms['usageStats'] ?? false;
    final batteryGranted = _perms['batteryOptimization'] ?? false;
    final dndGranted = _perms['dndAccess'] ?? false;

    final grantedCount = [
      a11yGranted,
      overlayGranted,
      notifGranted,
      usageGranted,
      batteryGranted,
      dndGranted,
    ].where((e) => e).length;

    return Scaffold(
      appBar: ModeMintAppBar(
        title: 'Permission Centre',
        subtitle: 'Android system capabilities & diagnostics',
        accentIndicator: c.cobalt,
        actions: [
          IconButton(
            tooltip: 'Refresh status',
            icon: Icon(Icons.refresh_rounded, color: c.textSecondary),
            onPressed: _refresh,
          ),
        ],
      ),
      body: _loading
          ? Center(child: CircularProgressIndicator(color: c.cobalt))
          : RefreshIndicator(
              onRefresh: _refresh,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 36),
                children: [
                  StudioSheet(
                    leftAccent: c.cobalt,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text('PERMISSION LEDGER',
                                style: AppTheme.studioLabel(context, size: 10, color: c.cobalt)),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: c.cobalt.withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(5),
                                border: Border.all(color: c.cobalt.withValues(alpha: 0.4)),
                              ),
                              child: Text(
                                '$grantedCount / 6 READY',
                                style: AppTheme.monoReadout(
                                  context,
                                  size: 11,
                                  weight: FontWeight.w700,
                                  color: c.cobalt,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'On-Device Permission Control',
                          style: AppTheme.editorialDisplay(context, size: 19),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Every capability runs strictly locally. Enable only the permissions needed for the tools you use.',
                          style: TextStyle(fontSize: 12.5, color: c.textSecondary, height: 1.4),
                        ),
                        const SizedBox(height: 12),
                        StudioMeterBar(
                          progress: (grantedCount / 6).clamp(0.0, 1.0),
                          color: grantedCount >= 4 ? c.sage : c.cobalt,
                          height: 6,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),

                  StudioSectionLabel(index: '01', title: 'Core Controls & Safety', accentColor: c.signal),
                  const SizedBox(height: 8),
                  if (!_a11yConsented) ...[
                    StudioSheet(
                      leftAccent: c.cobalt,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                'AccessibilityService Disclosure',
                                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: c.ink),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(
                                  color: c.ochre.withValues(alpha: 0.14),
                                  borderRadius: BorderRadius.circular(5),
                                  border: Border.all(color: c.ochre.withValues(alpha: 0.45)),
                                ),
                                child: Text(
                                  'Consent Needed',
                                  style: AppTheme.studioLabel(context, size: 9.5, color: c.ochre),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Review how AccessibilityService inspects foreground window state strictly on-device before enabling.',
                            style: TextStyle(fontSize: 12, color: c.textSecondary, height: 1.38),
                          ),
                          const SizedBox(height: 10),
                          OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: c.cobalt,
                              side: BorderSide(color: c.cobalt),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                            ),
                            onPressed: _handleEnableAccessibility,
                            icon: const Icon(Icons.verified_user_outlined, size: 16),
                            label: const Text('Review Consent & Enable Accessibility',
                                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                  ],
                  PermissionStatusCard(
                    title: 'Accessibility Service',
                    dependentFeature: 'Lock Screen, Power Menu, Blocker & Payment Shield',
                    reason: !a11yGranted
                        ? 'Required for system hardware actions, blocking Shorts/apps, and detecting UPI payment screens.'
                        : (a11yRunning
                            ? 'Accessibility service is active and responding.'
                            : 'Enabled in settings — tap to verify service connection.'),
                    isGranted: a11yGranted && a11yRunning,
                    onAction: _handleEnableAccessibility,
                    manualTip:
                        'If Accessibility is greyed out on Android 13+, open Settings → Apps → ${AppBranding.appName} → ⋮ menu → "Allow restricted settings", then return to Accessibility.',
                  ),
                  const SizedBox(height: 10),
                  PermissionStatusCard(
                    title: 'Display Over Other Apps',
                    dependentFeature: 'Floating Assistant Pill & Extra Dim Filter',
                    reason: 'Allows the hardware button capsule to float neatly at the edge of other apps.',
                    isGranted: overlayGranted,
                    onAction: NativeBridge.openOverlaySettings,
                    manualTip:
                        'Find ${AppBranding.appName} in "Appear on top" / "Display over other apps" and toggle it ON.',
                  ),
                  const SizedBox(height: 20),

                  StudioSectionLabel(index: '02', title: 'Telemetry, Sound & Alerts', accentColor: c.sage),
                  const SizedBox(height: 8),
                  PermissionStatusCard(
                    title: 'Post Notifications',
                    dependentFeature: 'Quick Control Bar & Battery Charge Alert',
                    reason: 'Optional quick-controls notification bar and battery charge alerts when active.',
                    isGranted: notifGranted,
                    onAction: NativeBridge.openNotificationSettings,
                  ),
                  const SizedBox(height: 10),
                  PermissionStatusCard(
                    title: 'Usage Access',
                    dependentFeature: 'Screen Time & 7-Day Digital Wellbeing',
                    reason: 'Reads on-device foreground app duration statistics for daily/weekly focus insights.',
                    isGranted: usageGranted,
                    onAction: NativeBridge.openUsageSettings,
                    manualTip:
                        'Locate ${AppBranding.appName} in Usage Data Access and toggle "Permit usage access".',
                  ),
                  const SizedBox(height: 10),
                  PermissionStatusCard(
                    title: 'Ignore Battery Optimizations',
                    dependentFeature: 'Reliable Floating Controls & Auto-Wallpaper',
                    reason: 'Prevents Android Doze from killing the floating control bar or wallpaper schedule.',
                    isGranted: batteryGranted,
                    onAction: NativeBridge.requestBatteryOptimization,
                  ),
                  const SizedBox(height: 10),
                  PermissionStatusCard(
                    title: 'Do Not Disturb Access',
                    dependentFeature: 'Silent Profile Toggle & Auto-DND Focus Mode',
                    reason: 'Allows Smart Modes and Focus Timer to silence your phone or toggle ringer mode.',
                    isGranted: dndGranted,
                    onAction: NativeBridge.openDndSettings,
                    manualTip:
                        'Open Do Not Disturb Access and toggle ON for ${AppBranding.appName}.',
                  ),
                  const SizedBox(height: 18),
                  FeatureStatusCard(
                    icon: Icons.health_and_safety_outlined,
                    title: 'Device Reliability & Self-Check',
                    subtitle: 'Verify live services, scheduled tasks & OEM battery settings',
                    statusText: 'CHECK',
                    isActive: true,
                    activeColor: c.sage,
                    trailing: Icon(Icons.chevron_right_rounded, color: c.textSecondary),
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const DiagnosticsScreen()),
                    ).then((_) => _refresh()),
                  ),
                ],
              ),
            ),
    );
  }
}
