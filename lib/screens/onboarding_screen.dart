import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../config/app_branding.dart';
import '../services/native_bridge.dart';
import '../theme/app_theme.dart';
import '../widgets/modemint_components.dart';

class OnboardingScreen extends StatefulWidget {
  final VoidCallback? onCompleted;

  const OnboardingScreen({super.key, this.onCompleted});

  static const String prefKeyOnboardingDone = 'modemint_onboarding_done';
  static const String _keyA11yDisclosureAccepted = 'modemint_a11y_disclosure_accepted';

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> with WidgetsBindingObserver {
  final PageController _pageController = PageController();
  int _pageIndex = 0;
  Map<String, bool> _permissions = {};
  bool _a11yConsented = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refreshPermissions();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _pageController.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _refreshPermissions();
    }
  }

  Future<void> _refreshPermissions() async {
    final perms = await NativeBridge.checkPermissions();
    final prefs = await SharedPreferences.getInstance();
    final consented = prefs.getBool(OnboardingScreen._keyA11yDisclosureAccepted) ?? false;
    if (mounted) {
      setState(() {
        _permissions = perms;
        _a11yConsented = consented;
      });
    }
  }

  Future<void> _handleAccessibilityTap() async {
    if (!_a11yConsented) {
      final agreed = await ConfirmationBottomSheet.show(
        context,
        icon: Icons.accessibility_new_rounded,
        title: 'Accessibility Service Disclosure',
        body: '${AppBranding.appName} uses Android AccessibilityService strictly on-device for:\n'
            '• Virtual Lock Screen, Power Menu, and Screenshot actions.\n'
            '• Detecting PhonePe, Paytm, GPay & banking apps so overlays hide automatically.\n'
            '• Enforcing your App Blocker schedules, Website Blocker & Short-Video Guard.\n\n'
            'What ${AppBranding.appName} accesses: Active foreground app package name, browser URL bar domain (when Website Blocker is enabled), and short-video player view IDs when blocking is enabled. Payment apps are never inspected.\n'
            'Data sharing: None. No screen text, passwords, or personal data are collected, recorded, or transmitted.',
        confirmLabel: 'I Agree & Open Settings',
      );
      if (!agreed) return;
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(OnboardingScreen._keyA11yDisclosureAccepted, true);
      if (mounted) setState(() => _a11yConsented = true);
    }
    await NativeBridge.openAccessibilitySettings();
  }

  Future<void> _finishOnboarding() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(OnboardingScreen.prefKeyOnboardingDone, true);
    if (!mounted) return;
    if (widget.onCompleted != null) {
      widget.onCompleted!();
    } else {
      Navigator.of(context).pop(true);
    }
  }

  Future<void> _nextOrFinish() async {
    if (_pageIndex < 2) {
      await _pageController.nextPage(
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
      );
    } else {
      await _finishOnboarding();
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = AppTheme.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: isDark
                ? [
                    c.background,
                    Color.alphaBlend(c.teal.withValues(alpha: 0.06), c.background),
                    c.background,
                  ]
                : [
                    c.background,
                    Color.alphaBlend(c.mint.withValues(alpha: 0.05), c.background),
                    c.background,
                  ],
          ),
        ),
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        const ModeMintLogo(size: 26),
                        const SizedBox(width: 8),
                        Text(
                          AppTheme.appName,
                          style: TextStyle(
                            color: c.textPrimary,
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.3,
                          ),
                        ),
                      ],
                    ),
                    TextButton(
                      onPressed: _finishOnboarding,
                      child: Text(
                        'Skip',
                        style: TextStyle(
                          color: c.textSecondary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: PageView(
                  controller: _pageController,
                  onPageChanged: (index) => setState(() => _pageIndex = index),
                  children: [
                    _buildPermissionsSlide(c),
                    _buildControlsAndPaymentSlide(c),
                    _buildBlockerAndWallpaperSlide(c),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: List.generate(3, (i) {
                        final active = i == _pageIndex;
                        return AnimatedContainer(
                          duration: const Duration(milliseconds: 220),
                          margin: const EdgeInsets.symmetric(horizontal: 4),
                          height: 7,
                          width: active ? 24 : 7,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(999),
                            gradient: active
                                ? LinearGradient(colors: [c.mint, c.violet])
                                : null,
                            color: active ? null : c.border,
                          ),
                        );
                      }),
                    ),
                    const SizedBox(height: 18),
                    GradientPillButton(
                      label: _pageIndex < 2 ? 'Continue' : 'Start Using ${AppBranding.appName}',
                      icon: _pageIndex < 2 ? Icons.arrow_forward_rounded : Icons.check_rounded,
                      onPressed: _nextOrFinish,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeroHalo(ModeMintColors c, {required Widget child, Color? glowColor}) {
    final glow = glowColor ?? c.teal;
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(
          colors: [
            glow.withValues(alpha: 0.24),
            c.violet.withValues(alpha: 0.08),
            Colors.transparent,
          ],
        ),
      ),
      child: child,
    );
  }

  Widget _buildPermissionsSlide(ModeMintColors c) {
    final a11yGranted = _permissions['accessibility'] ?? false;
    final overlayGranted = _permissions['overlay'] ?? false;

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
      child: Column(
        children: [
          _buildHeroHalo(
            c,
            glowColor: c.mint,
            child: const ModeMintLogo(size: 86),
          ),
          const SizedBox(height: 12),
          Text(
            'Setup Suite',
            style: TextStyle(
              color: c.textPrimary,
              fontSize: 26,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.5,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Your phone. Your rules.\nEnable core Android permissions so virtual hardware buttons, Payment Shield, and focus guards work reliably.',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: c.textSecondary,
              fontSize: 13.5,
              height: 1.45,
            ),
          ),
          const SizedBox(height: 22),
          _SetupPermissionPill(
            icon: Icons.accessibility_new_rounded,
            title: 'Accessibility Service',
            subtitle: a11yGranted
                ? 'Active for hardware actions & shields'
                : 'Required for lock, screenshot, shorts & payment shield',
            granted: a11yGranted,
            accentColor: c.teal,
            onTap: _handleAccessibilityTap,
          ),
          const SizedBox(height: 12),
          _SetupPermissionPill(
            icon: Icons.layers_rounded,
            title: 'Display Over Apps (Overlays)',
            subtitle: overlayGranted
                ? 'Active for floating assistant pill'
                : 'Optional: lets the floating pill stay visible across apps',
            granted: overlayGranted,
            accentColor: c.violet,
            onTap: () => NativeBridge.openOverlaySettings(),
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: c.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: c.border),
            ),
            child: Row(
              children: [
                Icon(Icons.verified_user_outlined, size: 18, color: c.mint),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'All controls run 100% on-device. You can adjust permissions anytime in Permission Centre.',
                    style: TextStyle(color: c.textSecondary, fontSize: 12, height: 1.35),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildControlsAndPaymentSlide(ModeMintColors c) {
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
      child: Column(
        children: [
          _buildHeroHalo(
            c,
            glowColor: c.mint,
            child: Container(
              width: 86,
              height: 86,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: c.surfaceElevated,
                border: Border.all(color: c.mint.withValues(alpha: 0.45), width: 1.5),
              ),
              child: Icon(Icons.security_rounded, size: 42, color: c.mint),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            'Payment Shield & Controls',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: c.textPrimary,
              fontSize: 24,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.5,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Protect sensitive UPI & banking flows while keeping one-tap hardware controls at your fingertips.',
            textAlign: TextAlign.center,
            style: TextStyle(color: c.textSecondary, fontSize: 13.5, height: 1.45),
          ),
          const SizedBox(height: 22),
          _OnboardingFeatureItem(
            icon: Icons.touch_app_rounded,
            color: c.teal,
            title: 'Floating Pill & Edge Gestures',
            subtitle: 'Place the pill along left/right edges or beside your navigation bar. Customize tap, double tap, and swipe actions.',
          ),
          const SizedBox(height: 12),
          _OnboardingFeatureItem(
            icon: Icons.account_balance_wallet_outlined,
            color: c.mint,
            title: 'Payment Shield (PhonePe, Paytm, GPay)',
            subtitle: 'Automatically hides overlays and pauses blockers the moment you open a UPI or banking app.',
          ),
          const SizedBox(height: 12),
          _OnboardingFeatureItem(
            icon: Icons.auto_awesome_rounded,
            color: c.violet,
            title: 'Smart Modes',
            subtitle: 'Switch between Study, Work, Sleep, Travel, Payment, and Custom presets tailored to real device controls.',
          ),
        ],
      ),
    );
  }

  Widget _buildBlockerAndWallpaperSlide(ModeMintColors c) {
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
      child: Column(
        children: [
          _buildHeroHalo(
            c,
            glowColor: c.violet,
            child: Container(
              width: 86,
              height: 86,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: c.surfaceElevated,
                border: Border.all(color: c.violet.withValues(alpha: 0.45), width: 1.5),
              ),
              child: Icon(Icons.timelapse_rounded, size: 42, color: c.violet),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            'Focus, Blocker & Wallpaper',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: c.textPrimary,
              fontSize: 24,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.5,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Stay distraction-free without blocking the apps you actually need for learning or work.',
            textAlign: TextAlign.center,
            style: TextStyle(color: c.textSecondary, fontSize: 13.5, height: 1.45),
          ),
          const SizedBox(height: 22),
          _OnboardingFeatureItem(
            icon: Icons.play_disabled_rounded,
            color: c.violet,
            title: 'Short-Video Guard (All Apps)',
            subtitle: 'Block YouTube Shorts, Instagram Reels, FB Reels, Spotlight, or set a daily clip limit while keeping study videos accessible.',
          ),
          const SizedBox(height: 12),
          _OnboardingFeatureItem(
            icon: Icons.schedule_rounded,
            color: c.teal,
            title: 'Scheduled App Blocker & Focus Timer',
            subtitle: 'Schedule app blocks by weekday & time window, run Pomodoro focus sessions, and track 7-day screen time.',
          ),
          const SizedBox(height: 12),
          _OnboardingFeatureItem(
            icon: Icons.wallpaper_rounded,
            color: c.mint,
            title: 'Auto Wallpaper Engine',
            subtitle: 'Shuffle curated gallery images, whole folders, or schedule day-by-day wallpapers for Home & Lock screens.',
          ),
        ],
      ),
    );
  }
}

class _SetupPermissionPill extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final bool granted;
  final Color accentColor;
  final VoidCallback onTap;

  const _SetupPermissionPill({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.granted,
    required this.accentColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = AppTheme.of(context);
    final statusColor = granted ? c.mint : accentColor;
    return Material(
      color: c.surface,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: granted ? c.mint.withValues(alpha: 0.45) : c.border,
              width: granted ? 1.3 : 1,
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: statusColor, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        color: c.textPrimary,
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: TextStyle(
                        color: c.textSecondary,
                        fontSize: 12,
                        height: 1.3,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: statusColor.withValues(alpha: 0.4)),
                ),
                child: Text(
                  granted ? 'Active' : 'Enable',
                  style: TextStyle(
                    color: statusColor,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _OnboardingFeatureItem extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;

  const _OnboardingFeatureItem({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    final c = AppTheme.of(context);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: c.border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(11),
            ),
            child: Icon(icon, color: color, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    color: c.textPrimary,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  subtitle,
                  style: TextStyle(
                    color: c.textSecondary,
                    fontSize: 12.2,
                    height: 1.38,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
