import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../config/app_branding.dart';
import '../services/native_bridge.dart';
import '../theme/app_theme.dart';
import '../widgets/modemint_components.dart';

class PermissionCentreScreen extends StatefulWidget {
  const PermissionCentreScreen({super.key});

  @override
  State<PermissionCentreScreen> createState() => _PermissionCentreScreenState();
}

class _PermissionCentreScreenState extends State<PermissionCentreScreen> with WidgetsBindingObserver {
  static const String _keyA11yDisclosureAccepted = 'modemint_a11y_disclosure_accepted';

  Map<String, bool> _permissions = {};
  bool _a11yConsentAccepted = false;
  bool _loading = true;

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
        _permissions = perms;
        _a11yConsentAccepted = consented;
        _loading = false;
      });
    }
  }

  Future<void> _handleEnableAccessibility() async {
    if (!_a11yConsentAccepted) {
      final agreed = await ConfirmationBottomSheet.show(
        context,
        icon: Icons.accessibility_new_rounded,
        title: 'Accessibility Service Disclosure',
        body: '${AppBranding.appName} uses Android AccessibilityService strictly on-device for:\n'
            '• Virtual Lock Screen, Power Menu, and Screenshot actions.\n'
            '• Detecting PhonePe, Paytm, GPay & banking apps so overlays hide automatically.\n'
            '• Enforcing your App Blocker schedules, Website Blocker & Short-Video Guard.\n\n'
            'What ${AppBranding.appName} accesses: Active foreground app package name, blocked browser URL bar domain when Website Blocker is enabled, and short-video player view IDs when blocking is enabled. Payment apps are never inspected.\n'
            'Data sharing: None. No screen text, passwords, or personal data are collected, recorded, or transmitted.',
        confirmLabel: 'I Agree & Open Settings',
      );
      if (!agreed) return;
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_keyA11yDisclosureAccepted, true);
      if (mounted) setState(() => _a11yConsentAccepted = true);
    }
    await NativeBridge.openAccessibilitySettings();
  }

  @override
  Widget build(BuildContext context) {
    final c = AppTheme.of(context);
    final a11y = _permissions['accessibility'] ?? false;
    final overlay = _permissions['overlay'] ?? false;
    final notif = _permissions['notification'] ?? false;
    final usage = _permissions['usageStats'] ?? false;
    final battery = _permissions['batteryOptimization'] ?? false;
    final dnd = _permissions['dndAccess'] ?? false;
    final grantedCount = [a11y, overlay, notif, usage, battery, dnd].where((e) => e).length;

    return Scaffold(
      appBar: const ModeMintAppBar(
        title: 'Permission Centre',
        subtitle: 'Manage system access & privacy disclosures',
      ),
      body: _loading
          ? Center(child: CircularProgressIndicator(color: c.mint))
          : RefreshIndicator(
              onRefresh: _refresh,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                children: [
                  FeatureStatusCard(
                    icon: grantedCount == 6 ? Icons.verified_user_rounded : Icons.security_rounded,
                    title: 'System Permissions',
                    subtitle: grantedCount == 6
                        ? 'All permissions are granted and ready.'
                        : 'Grant only the permissions needed for the features you use.',
                    statusText: '$grantedCount / 6',
                    isActive: grantedCount == 6,
                    activeColor: grantedCount == 6 ? c.mint : c.warning,
                  ),
                  const SizedBox(height: 16),

                  // Prominent Accessibility Disclosure Card
                  DashboardCard(
                    borderColor: c.teal.withValues(alpha: 0.45),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(Icons.privacy_tip_outlined, color: c.teal, size: 20),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'AccessibilityService Disclosure',
                                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: c.textPrimary),
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: (_a11yConsentAccepted || a11y ? c.mint : c.warning).withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                _a11yConsentAccepted || a11y ? 'Consent Given' : 'Consent Needed',
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w700,
                                  color: _a11yConsentAccepted || a11y ? c.mint : c.warning,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Text(
                          '• Accessed data: Foreground app package name, browser URL bar domain (when Website Blocker is on), and short-video player view IDs (skipped immediately on payment & banking apps).\n'
                          '• Purpose: Lock Screen, Power Menu, Screenshot, Payment Shield auto-hide, App & Website Blocker, and Short-Video Guard.\n'
                          '• Storage & sharing: All processing runs locally on your phone; nothing is recorded or transmitted.',
                          style: TextStyle(fontSize: 12.5, color: c.textSecondary, height: 1.45),
                        ),
                        if (!_a11yConsentAccepted && !a11y) ...[
                          const SizedBox(height: 12),
                          SizedBox(
                            width: double.infinity,
                            child: FilledButton(
                              style: FilledButton.styleFrom(
                                backgroundColor: c.mint,
                                foregroundColor: const Color(0xFF062018),
                              ),
                              onPressed: _handleEnableAccessibility,
                              child: const Text('Review Consent & Enable Accessibility',
                                  style: TextStyle(fontWeight: FontWeight.w700)),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),

                  PermissionStatusCard(
                    title: 'Accessibility Service',
                    dependentFeature: 'Virtual Lock/Power/Screenshot, Payment Shield, App/Website Blocker & Shorts Guard',
                    reason: 'Executes system key actions without root and detects foreground apps/browser domains safely. If denied: lock/power shortcuts and automatic blockers remain paused.',
                    isGranted: a11y,
                    onAction: _handleEnableAccessibility,
                    manualTip:
                        'If Accessibility is greyed out on Android 13+, open Settings → Apps → ${AppBranding.appName} → ⋮ menu → "Allow restricted settings", then return to Accessibility.',
                  ),
                  const SizedBox(height: 12),

                  PermissionStatusCard(
                    title: 'Display Over Other Apps',
                    dependentFeature: 'Floating Pill & Extra Dim Screen Filter',
                    reason: 'Allows the assistive pill and night dim overlay to appear above other apps (auto-hides during payments). If denied: floating capsule and Extra Dim stay off; in-app buttons still work.',
                    isGranted: overlay,
                    onAction: NativeBridge.openOverlaySettings,
                    manualTip: 'Find ${AppBranding.appName} in "Appear on top" / "Display over other apps" and toggle it ON.',
                  ),
                  const SizedBox(height: 12),

                  PermissionStatusCard(
                    title: 'Notifications',
                    dependentFeature: 'Persistent Quick Controls, Payment Resume & Charging Alerts',
                    reason: 'Keeps quick volume/lock buttons in the shade and notifies you to resume after UPI payments. If denied: charging and resume notifications will not appear.',
                    isGranted: notif,
                    onAction: NativeBridge.openNotificationSettings,
                    manualTip: 'If previously denied permanently, enable Notifications in Android App Info → Notifications.',
                  ),
                  const SizedBox(height: 12),

                  PermissionStatusCard(
                    title: 'Usage Access',
                    dependentFeature: 'Screen Time, Unlock Counter & Weekly Wellbeing Insights',
                    reason: 'Reads daily and 7-day app usage statistics from Android Digital Wellbeing. If denied: screen-time charts and unlock counts stay hidden.',
                    isGranted: usage,
                    onAction: NativeBridge.openUsageSettings,
                    manualTip: 'Locate ${AppBranding.appName} in Usage Data Access and toggle "Permit usage access".',
                  ),
                  const SizedBox(height: 12),

                  PermissionStatusCard(
                    title: 'Battery Optimization Exemption',
                    dependentFeature: 'Background Floating Controls & Scheduled Wallpapers',
                    reason: 'Prevents aggressive OEM battery savers from stopping your virtual buttons. If denied: background floating controls or wallpaper alarms may be delayed by OS doze.',
                    isGranted: battery,
                    onAction: NativeBridge.requestBatteryOptimization,
                    manualTip: 'Select "Allow" or set Battery usage to "Unrestricted" for reliable background controls.',
                  ),
                  const SizedBox(height: 12),

                  PermissionStatusCard(
                    title: 'Do Not Disturb Access',
                    dependentFeature: 'Silent Ringer Mode & Sleep Smart Mode',
                    reason: 'Android requires DND policy access before any app can switch the ringer to Silent. If denied: Sleep/Focus modes cannot silence the phone automatically.',
                    isGranted: dnd,
                    onAction: NativeBridge.openDndSettings,
                    manualTip: 'Open Do Not Disturb Access and toggle ON for ${AppBranding.appName}.',
                  ),
                ],
              ),
            ),
    );
  }
}
