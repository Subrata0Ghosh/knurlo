import 'package:flutter/material.dart';
import '../config/app_branding.dart';
import '../models/app_settings.dart';
import '../models/smart_mode.dart';
import '../services/focus_stats_service.dart';
import '../services/native_bridge.dart';
import '../theme/app_theme.dart';
import '../widgets/modemint_components.dart';
import 'action_history_screen.dart';
import 'app_profiles_screen.dart';
import 'blocker_screen.dart';
import 'control_screen.dart';
import 'diagnostics_screen.dart';
import 'focus_timer_screen.dart';
import 'permission_centre_screen.dart';
import 'power_tools_screen.dart';
import 'settings_screen.dart';
import 'wallpaper_screen.dart';

class HomeScreen extends StatefulWidget {
  final ThemeController? themeController;

  const HomeScreen({super.key, this.themeController});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  late final ThemeController _themeController;
  final AppSettings _settings = AppSettings();

  int _selectedTabIndex = 0;
  final Set<int> _visitedTabs = {0};

  Map<String, bool> _permissions = {};
  SmartModeId? _activeMode;
  List<String> _favoriteActions = List<String>.from(SmartModeController.allQuickActionIds);
  List<String> _recentTools = [];

  bool _isTorchOn = false;
  bool _isAwake = false;
  int _focusMinutesToday = 0;
  int _focusSessionsToday = 0;
  int _blockedAppsCount = 0;
  bool _blockerEnabled = false;
  String _shortsMode = 'off';
  int _shortsToday = 0;
  int _screenTimeMinutesToday = 0;
  int _unlocksToday = 0;
  bool _paymentAutoHide = true;
  bool _wallpaperEnabled = false;
  int _blockedWebsitesCount = 0;
  int _activeSchedulesCount = 0;
  int _batteryLevel = 100;
  bool _isBatteryCharging = false;
  int _contextProfilesCount = 0;
  bool _pillSnoozed = false;
  bool _strictLockActive = false;
  int _strictRemainingSeconds = 0;
  bool _focusRunning = false;
  int _focusRemainingSeconds = 0;
  bool _focusIsBreak = false;
  String _focusTag = 'Deep Work';
  final ValueNotifier<int> _tabRefreshSignal = ValueNotifier<int>(0);

  @override
  void initState() {
    super.initState();
    _themeController = widget.themeController ?? ThemeController();
    WidgetsBinding.instance.addObserver(this);
    NativeBridge.setTabOpenListener(_switchToTab);
    _initialize();
  }

  void _switchToTab(int idx) {
    if (!mounted || idx < 0 || idx > 3) return;
    setState(() {
      _selectedTabIndex = idx;
      _visitedTabs.add(idx);
    });
    _tabRefreshSignal.value++;
    if (idx == 0) _refreshDashboard();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _tabRefreshSignal.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _refreshDashboard();
    }
  }

  Future<void> _initialize() async {
    try {
      await _settings.load();
      await _refreshDashboard();
      final pendingTab = await NativeBridge.consumePendingTab();
      if (pendingTab >= 0) {
        _switchToTab(pendingTab);
      }
    } catch (_) {}
  }

  Future<void> _refreshDashboard() async {
    try {
      await FocusStatsService.reconcileBackgroundCompletion(queueDialogForFocusScreen: true);
      final focusData = await FocusStatsService.loadTodayStatsAndPrefs();
      final perms = await NativeBridge.checkPermissions();
      final activeMode = await SmartModeController.getActiveMode();
      final favs = await SmartModeController.getFavoriteActions();
      final recent = await SmartModeController.getRecentTools();
      final blocker = await NativeBridge.getAppBlockerConfig();
      final website = await NativeBridge.getWebsiteBlockerConfig();
      final shorts = await NativeBridge.getShortsConfig();
      final payCfg = await NativeBridge.getPaymentShieldConfig();
      final wallCfg = await NativeBridge.getWallpaperConfig();
      final bat = await NativeBridge.getBatteryInfo();
      final profilesCfg = await NativeBridge.getAppProfilesConfig();
      final torchOn = await NativeBridge.isTorchOn();
      final keepAwake = await NativeBridge.getKeepScreenOnState();
      final strictCfg = await NativeBridge.getStrictLockConfig();
      final focusState = await NativeBridge.getFocusTimerState();

      final focusMins = (focusData['minutesToday'] as int?) ?? 0;
      final focusSess = (focusData['sessionsToday'] as int?) ?? 0;

      int screenMins = 0;
      int unlocks = 0;
      if (perms['usageStats'] == true) {
        final usage = await NativeBridge.getTodayUsageStats();
        screenMins = usage.fold<int>(0, (s, e) => s + ((e['minutes'] as int?) ?? 0));
        unlocks = await NativeBridge.getDeviceUnlockCount();
      }

      if (mounted) {
        setState(() {
          _permissions = perms;
          _settings.overlayEnabled = perms['serviceRunning'] ?? false;
          _activeMode = activeMode;
          _favoriteActions = favs;
          _recentTools = recent;
          _blockerEnabled = (blocker['enabled'] as bool?) ?? false;
          _blockedAppsCount = ((blocker['blockedPackages'] as List?) ?? []).length;
          _activeSchedulesCount = ((blocker['schedules'] as List?) ?? [])
              .where((s) => (s as Map?)?['enabled'] == true)
              .length;
          _blockedWebsitesCount = (website['enabled'] == true)
              ? ((website['blockedWebsites'] as List?) ?? []).length
              : 0;
          _shortsMode = (shorts['mode'] as String?) ?? 'off';
          _shortsToday = (shorts['countToday'] as int?) ?? 0;
          _focusMinutesToday = focusMins;
          _focusSessionsToday = focusSess;
          _screenTimeMinutesToday = screenMins;
          _unlocksToday = unlocks;
          _paymentAutoHide = (payCfg['autoHideOverlay'] as bool?) ?? true;
          _wallpaperEnabled = (wallCfg['enabled'] as bool?) ?? false;
          _batteryLevel = (bat['level'] as int?) ?? 100;
          _isBatteryCharging = (bat['isCharging'] as bool?) ?? false;
          _contextProfilesCount = ((profilesCfg['profiles'] as List?) ?? []).length;
          _isTorchOn = torchOn;
          _isAwake = keepAwake;
          _pillSnoozed = perms['pillSnoozed'] ?? false;
          _strictLockActive = (strictCfg['isActive'] as bool?) ?? false;
          _strictRemainingSeconds = (strictCfg['remainingSeconds'] as int?) ?? 0;
          _focusRunning = (focusState['isRunning'] as bool?) ?? false;
          _focusRemainingSeconds = (focusState['remainingSeconds'] as int?) ?? 0;
          _focusIsBreak = (focusState['isBreak'] as bool?) ?? false;
          _focusTag = (focusState['tag'] as String?) ?? 'Deep Work';
        });
      }
    } catch (_) {}
  }

  String _greetingText() {
    final h = DateTime.now().hour;
    if (h < 12) return 'Good morning.';
    if (h < 17) return 'Good afternoon.';
    return 'Good evening.';
  }

  String _formattedDate() {
    final now = DateTime.now();
    const weekdays = ['MON', 'TUE', 'WED', 'THU', 'FRI', 'SAT', 'SUN'];
    const months = ['JAN', 'FEB', 'MAR', 'APR', 'MAY', 'JUN', 'JUL', 'AUG', 'SEP', 'OCT', 'NOV', 'DEC'];
    return '${weekdays[now.weekday - 1]} · ${months[now.month - 1]} ${now.day.toString().padLeft(2, '0')}';
  }

  String _formatDuration(int mins) {
    final h = mins ~/ 60;
    final m = mins % 60;
    return h > 0 ? '${h}h ${m}m' : '${m}m';
  }

  Future<void> _toggleAssistant(bool enable) async {
    final hasA11y = _permissions['accessibility'] ?? false;
    final hasOverlay = _permissions['overlay'] ?? false;
    if (enable && !hasA11y && !hasOverlay) {
      await Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const PermissionCentreScreen()),
      );
      await _refreshDashboard();
      return;
    }
    setState(() => _settings.overlayEnabled = enable);
    await NativeBridge.setOverlayServiceEnabled(enable);
    await _settings.saveAndSync();
    await _refreshDashboard();
  }

  Future<void> _deactivateActiveModeWithFeedback() async {
    final report = await SmartModeController.deactivateActiveMode();
    await _refreshDashboard();
    if (!mounted) return;
    if (report == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Active mode cleared'), duration: Duration(seconds: 2)),
      );
      return;
    }
    final summary = <String>[
      if (report.restored.isNotEmpty) 'Restored: ${report.restored.length}',
      if (report.skippedManual.isNotEmpty) 'Kept manual: ${report.skippedManual.length}',
    ].join(' • ');
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(summary.isEmpty ? 'Mode safely deactivated' : summary),
        duration: const Duration(seconds: 3),
      ),
    );
  }

  Future<bool> _showModePreviewSheet(SmartModeDescriptor desc) async {
    final preview = await SmartModeController.previewModeChanges(desc.id);
    if (!mounted) return false;
    final c = AppTheme.of(context);
    final accent = desc.id == SmartModeId.payment ? c.cobalt : c.signal;

    final confirmed = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: c.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(color: c.border, borderRadius: BorderRadius.circular(2)),
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Icon(desc.icon, color: accent, size: 22),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Activate ${desc.name} Mode?', style: AppTheme.editorialDisplay(ctx, size: 20)),
                      Text(desc.subtitle, style: TextStyle(fontSize: 12, color: c.textSecondary)),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: c.background,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: c.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('PLANNED CHANGES', style: AppTheme.studioLabel(ctx, size: 10, color: accent)),
                  const SizedBox(height: 8),
                  ...preview.items.map((item) => Padding(
                        padding: const EdgeInsets.only(bottom: 7),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(
                              item.missingPermission != null
                                  ? Icons.warning_amber_rounded
                                  : Icons.check_circle_outline_rounded,
                              size: 15,
                              color: item.missingPermission != null ? c.ochre : c.sage,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(item.label,
                                      style: TextStyle(
                                          fontSize: 12.5, fontWeight: FontWeight.w700, color: c.textPrimary)),
                                  Text(
                                    item.missingPermission != null
                                        ? '${item.changeDescription} (Needs ${item.missingPermission})'
                                        : item.changeDescription,
                                    style: TextStyle(fontSize: 11, color: c.textSecondary),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      )),
                  const Divider(height: 12),
                  Text(
                    'Safe Restore: Reverts unchanged settings when turned off while preserving any edits you make manually later.',
                    style: TextStyle(fontSize: 11, color: c.textMuted),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.pop(ctx, false),
                    child: const Text('Cancel'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 2,
                  child: GradientPillButton(
                    label: 'Activate ${desc.name}',
                    icon: Icons.play_arrow_rounded,
                    onPressed: () => Navigator.pop(ctx, true),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
    return confirmed ?? false;
  }

  Future<void> _onModeTapped(SmartModeDescriptor desc) async {
    if (_activeMode == desc.id) {
      await _deactivateActiveModeWithFeedback();
      return;
    }
    if (desc.id == SmartModeId.custom) {
      final shouldProceed = await _showCustomModeSheet();
      if (shouldProceed != true) return;
    } else {
      final shouldProceed = await _showModePreviewSheet(desc);
      if (!shouldProceed) return;
    }

    final result = await SmartModeController.activateMode(desc.id);
    await _refreshDashboard();
    if (!mounted) return;

    if (result.missingPermissions.isNotEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('${desc.name} Mode: missing ${result.missingPermissions.first}'),
          action: SnackBarAction(
            label: 'Permissions',
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const PermissionCentreScreen()),
            ).then((_) => _refreshDashboard()),
          ),
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('${desc.name} Mode active: ${result.applied.join(", ")}'),
          duration: const Duration(seconds: 2),
        ),
      );
    }
  }

  Future<bool?> _showCustomModeSheet() async {
    final cfg = await SmartModeController.getCustomModeConfig();
    if (!mounted) return null;
    String shortsMode = (cfg['shortsMode'] as String?) ?? 'block';
    bool appBlocker = (cfg['appBlocker'] as bool?) ?? true;
    bool extraDim = (cfg['extraDim'] as bool?) ?? false;
    bool keepAwake = (cfg['keepAwake'] as bool?) ?? false;
    int ringer = (cfg['ringerMode'] as int?) ?? 1;
    bool paySafe = (cfg['paySafe'] as bool?) ?? false;

    final c = AppTheme.of(context);
    return showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: c.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) => Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 3.5,
                  decoration: BoxDecoration(color: c.border, borderRadius: BorderRadius.circular(4)),
                ),
              ),
              const SizedBox(height: 16),
              Text('Configure Custom Mode', style: AppTheme.editorialDisplay(context, size: 20)),
              const SizedBox(height: 12),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Enable App Blocker'),
                value: appBlocker,
                onChanged: (v) => setModal(() => appBlocker = v),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Block Short Videos & Reels'),
                value: shortsMode == 'block',
                onChanged: (v) => setModal(() => shortsMode = v ? 'block' : 'off'),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Extra Dim Filter'),
                value: extraDim,
                onChanged: (v) => setModal(() => extraDim = v),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Keep Screen Awake'),
                value: keepAwake,
                onChanged: (v) => setModal(() => keepAwake = v),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Payment Safe Pause (5m)'),
                value: paySafe,
                onChanged: (v) => setModal(() => paySafe = v),
              ),
              const SizedBox(height: 8),
              SegmentedButton<int>(
                segments: const [
                  ButtonSegment(value: 2, label: Text('Normal')),
                  ButtonSegment(value: 1, label: Text('Vibrate')),
                  ButtonSegment(value: 0, label: Text('Silent')),
                ],
                selected: {ringer},
                onSelectionChanged: (s) => setModal(() => ringer = s.first),
              ),
              const SizedBox(height: 18),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: c.signal,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                  onPressed: () async {
                    await SmartModeController.saveCustomModeConfig({
                      'shortsMode': shortsMode,
                      'appBlocker': appBlocker,
                      'extraDim': extraDim,
                      'keepAwake': keepAwake,
                      'ringerMode': ringer,
                      'paySafe': paySafe,
                    });
                    if (ctx.mounted) Navigator.pop(ctx, true);
                  },
                  child: const Text('Save & Activate Custom Mode', style: TextStyle(fontWeight: FontWeight.w700)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = AppTheme.of(context);

    final tabPages = [
      _buildHomeTab(c),
      _visitedTabs.contains(1)
          ? ControlScreen(
              themeController: _themeController,
              onStateChanged: _refreshDashboard,
              refreshSignal: _tabRefreshSignal,
            )
          : const SizedBox.shrink(),
      _visitedTabs.contains(2)
          ? FocusTimerScreen(
              themeController: _themeController,
              refreshSignal: _tabRefreshSignal,
            )
          : const SizedBox.shrink(),
      _visitedTabs.contains(3)
          ? PowerToolsScreen(
              themeController: _themeController,
              refreshSignal: _tabRefreshSignal,
            )
          : const SizedBox.shrink(),
    ];

    return Scaffold(
      body: TweenAnimationBuilder<double>(
        key: ValueKey<int>(_selectedTabIndex),
        tween: Tween<double>(begin: 0.0, end: 1.0),
        duration: const Duration(milliseconds: 230),
        curve: Curves.easeOutCubic,
        builder: (context, t, child) {
          return Opacity(
            opacity: 0.55 + (0.45 * t),
            child: Transform.translate(
              offset: Offset((1.0 - t) * 14.0, 0),
              child: child,
            ),
          );
        },
        child: IndexedStack(
          index: _selectedTabIndex,
          children: tabPages,
        ),
      ),
      bottomNavigationBar: StudioBottomDock(
        selectedIndex: _selectedTabIndex,
        onSelected: (idx) {
          setState(() {
            _selectedTabIndex = idx;
            _visitedTabs.add(idx);
          });
          _tabRefreshSignal.value++;
          if (idx == 0) _refreshDashboard();
        },
        items: [
          (
            label: 'Home',
            icon: Icons.grid_goldenratio_outlined,
            activeIcon: Icons.grid_goldenratio_rounded,
            activeColor: c.signal,
          ),
          (
            label: 'Control',
            icon: Icons.tune_outlined,
            activeIcon: Icons.tune_rounded,
            activeColor: c.signal,
          ),
          (
            label: 'Focus',
            icon: Icons.timer_outlined,
            activeIcon: Icons.timer_rounded,
            activeColor: c.sage,
          ),
          (
            label: 'Tools',
            icon: Icons.handyman_outlined,
            activeIcon: Icons.handyman_rounded,
            activeColor: c.ochre,
          ),
        ],
      ),
    );
  }

  void _jumpToTab(int idx) {
    setState(() {
      _selectedTabIndex = idx;
      _visitedTabs.add(idx);
    });
  }

  Future<void> _openSearchLauncher() async {
    final c = AppTheme.of(context);
    final items = <(String, String, IconData, Color, VoidCallback)>[
      (
        'App Profiles (Context Console)',
        'Customize pill controls, opacity & Keep Awake per app',
        Icons.layers_outlined,
        c.signal,
        () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const AppProfilesScreen()),
            ).then((_) => _refreshDashboard()),
      ),
      (
        'Device Reliability & Self-Check',
        'Verify permissions, schedules & OEM battery guide',
        Icons.health_and_safety_outlined,
        c.sage,
        () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const DiagnosticsScreen()),
            ).then((_) => _refreshDashboard()),
      ),
      (
        'Action History & Safe Restore',
        'Undo routines safely & Emergency Stop',
        Icons.history_rounded,
        c.cobalt,
        () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const ActionHistoryScreen()),
            ).then((_) => _refreshDashboard()),
      ),
      (
        'Payment Shield',
        'Auto-hide overlays on UPI & bank apps',
        Icons.verified_user_outlined,
        c.cobalt,
        () => _jumpToTab(1),
      ),
      (
        'Floating Assistant & Keys',
        'Pill position, size, tap & swipe actions',
        Icons.touch_app_outlined,
        c.signal,
        () => _jumpToTab(1),
      ),
      (
        'Short-Video Guard',
        'Block Shorts & Reels across apps',
        Icons.play_disabled_outlined,
        c.plum,
        () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const BlockerScreen()),
            ).then((_) => _refreshDashboard()),
      ),
      (
        'Scheduled App Blocker',
        'Weekday rules & Strict Focus Lock',
        Icons.shield_outlined,
        c.signal,
        () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const BlockerScreen()),
            ).then((_) => _refreshDashboard()),
      ),
      (
        'Website Blocker',
        'Block only specific domains in mobile browsers',
        Icons.public_off_outlined,
        c.cobalt,
        () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const BlockerScreen()),
            ).then((_) => _refreshDashboard()),
      ),
      (
        'Focus Timer & Wellbeing',
        'Chronometer, Box Breathing & 7-day usage',
        Icons.spa_outlined,
        c.sage,
        () => _jumpToTab(2),
      ),
      (
        'Auto Wallpaper Engine',
        'Gallery shuffle, folders & day-wise',
        Icons.wallpaper_outlined,
        c.plum,
        () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const WallpaperScreen()),
            ).then((_) => _refreshDashboard()),
      ),
      (
        'Power & Device Tools',
        'Battery, Flashlight, Extra Dim, Volume',
        Icons.handyman_outlined,
        c.ochre,
        () => _jumpToTab(3),
      ),
      (
        'Permission Centre',
        'Accessibility, Overlay, Usage & disclosures',
        Icons.security_outlined,
        c.cobalt,
        () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const PermissionCentreScreen()),
            ).then((_) => _refreshDashboard()),
      ),
      (
        'Settings & Backup',
        'Theme, Notifications, Export/Import JSON',
        Icons.settings_outlined,
        c.textSecondary,
        () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => SettingsScreen(themeController: _themeController)),
            ).then((_) => _refreshDashboard()),
      ),
    ];

    String query = '';
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: c.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) {
          final filtered = items.where((item) {
            if (query.trim().isEmpty) return true;
            final q = query.toLowerCase();
            return item.$1.toLowerCase().contains(q) || item.$2.toLowerCase().contains(q);
          }).toList();

          return Padding(
            padding: EdgeInsets.fromLTRB(
              18,
              14,
              18,
              MediaQuery.of(ctx).viewInsets.bottom + 20,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 36,
                  height: 3.5,
                  decoration: BoxDecoration(color: c.border, borderRadius: BorderRadius.circular(4)),
                ),
                const SizedBox(height: 14),
                TextField(
                  autofocus: true,
                  style: TextStyle(color: c.textPrimary, fontSize: 14.5),
                  decoration: InputDecoration(
                    hintText: 'Index search: guard, volume, payment, wallpaper...',
                    hintStyle: TextStyle(color: c.textMuted, fontSize: 13),
                    prefixIcon: Icon(Icons.search_rounded, color: c.signal),
                    filled: true,
                    fillColor: c.background,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: BorderSide(color: c.border),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: BorderSide(color: c.border),
                    ),
                  ),
                  onChanged: (v) => setModal(() => query = v),
                ),
                const SizedBox(height: 12),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 340),
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: filtered.length,
                    separatorBuilder: (_, _) => Divider(height: 1, color: c.border),
                    itemBuilder: (_, idx) {
                      final it = filtered[idx];
                      return StudioLedgerRow(
                        icon: it.$3,
                        title: it.$1,
                        subtitle: it.$2,
                        statusColor: it.$4,
                        onTap: () {
                          Navigator.pop(ctx);
                          it.$5();
                        },
                      );
                    },
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildHomeTab(KnurloColors c) {
    final serviceRunning = _permissions['serviceRunning'] ?? false;
    final paymentPaused = _permissions['paymentPaused'] ?? false;
    final a11yOk = _permissions['accessibility'] ?? false;
    final grantedCount = [
      a11yOk,
      _permissions['overlay'] ?? false,
      _permissions['notification'] ?? false,
      _permissions['usageStats'] ?? false,
      _permissions['batteryOptimization'] ?? false,
      _permissions['dndAccess'] ?? false,
    ].where((e) => e).length;
    final coreMissing = !a11yOk;

    return Scaffold(
      appBar: ModeMintAppBar(
        title: AppTheme.appName,
        subtitle: AppTheme.tagline,
        showLogo: true,
        actions: [
          IconButton(
            tooltip: 'Search Tools',
            visualDensity: VisualDensity.compact,
            constraints: const BoxConstraints(minWidth: 34, minHeight: 36),
            padding: const EdgeInsets.symmetric(horizontal: 4),
            icon: Icon(Icons.search_rounded, size: 21, color: c.textPrimary),
            onPressed: _openSearchLauncher,
          ),
          IconButton(
            tooltip: 'Device Reliability',
            visualDensity: VisualDensity.compact,
            constraints: const BoxConstraints(minWidth: 34, minHeight: 36),
            padding: const EdgeInsets.symmetric(horizontal: 4),
            icon: Icon(Icons.health_and_safety_outlined, size: 20, color: c.sage),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const DiagnosticsScreen()),
            ).then((_) => _refreshDashboard()),
          ),
          IconButton(
            tooltip: 'Permission Centre',
            visualDensity: VisualDensity.compact,
            constraints: const BoxConstraints(minWidth: 34, minHeight: 36),
            padding: const EdgeInsets.symmetric(horizontal: 4),
            icon: Icon(
              coreMissing ? Icons.shield_outlined : Icons.verified_user_outlined,
              size: 20,
              color: coreMissing ? c.ochre : c.cobalt,
            ),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const PermissionCentreScreen()),
            ).then((_) => _refreshDashboard()),
          ),
          IconButton(
            tooltip: 'Settings',
            visualDensity: VisualDensity.compact,
            constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
            padding: const EdgeInsets.only(left: 4, right: 8),
            icon: Icon(Icons.settings_outlined, size: 20, color: c.textPrimary),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => SettingsScreen(themeController: _themeController)),
            ).then((_) => _refreshDashboard()),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _refreshDashboard,
        color: c.signal,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(18, 14, 18, 28),
          children: [
            // Editorial Masthead Greeting & Active Mode Stamp
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(_formattedDate(), style: AppTheme.studioLabel(context)),
                      const SizedBox(height: 4),
                      Text(
                        _greetingText(),
                        style: AppTheme.editorialDisplay(context, size: 28),
                      ),
                    ],
                  ),
                ),
                if (_activeMode != null)
                  InkWell(
                    onTap: _deactivateActiveModeWithFeedback,
                    borderRadius: BorderRadius.circular(6),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: c.signal.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: c.signal),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            '${SmartModeController.modes.firstWhere((m) => m.id == _activeMode).name.toUpperCase()} MODE',
                            style: TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              color: c.signal,
                            ),
                          ),
                          const SizedBox(width: 5),
                          Icon(Icons.close_rounded, size: 13, color: c.signal),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 16),

            // Asymmetric Editorial Instrument Status Sheet (No gradients, no split boxy cards)
            _buildInstrumentStatusPlate(
              c,
              coreMissing: coreMissing,
              serviceRunning: serviceRunning,
              paymentPaused: paymentPaused,
              grantedCount: grantedCount,
            ),
            if (_pillSnoozed || _focusRunning || _strictLockActive) ...[
              const SizedBox(height: 12),
              _buildLiveActivityRibbon(c),
            ],
            const SizedBox(height: 18),

            // 01 / Smart Modes Horizontal Selector Ribbon
            StudioSectionLabel(
              index: '01',
              title: 'Smart Modes',
              actionLabel: _activeMode != null ? 'Clear Mode' : 'Custom Setup',
              onAction: () async {
                if (_activeMode != null) {
                  await _deactivateActiveModeWithFeedback();
                } else {
                  await _showCustomModeSheet();
                }
              },
              accentColor: c.signal,
            ),
            const SizedBox(height: 10),
            SizedBox(
              height: 40,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: SmartModeController.modes.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (_, idx) {
                  final m = SmartModeController.modes[idx];
                  final active = _activeMode == m.id;
                  final accent = m.id == SmartModeId.payment ? c.cobalt : c.signal;
                  return InkWell(
                    borderRadius: BorderRadius.circular(6),
                    onTap: () => _onModeTapped(m),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 140),
                      padding: const EdgeInsets.symmetric(horizontal: 13),
                      decoration: BoxDecoration(
                        color: active ? accent : c.surface,
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: active ? accent : c.border),
                      ),
                      child: Row(
                        children: [
                          Icon(m.icon, size: 15, color: active ? Colors.white : c.textSecondary),
                          const SizedBox(width: 6),
                          Text(
                            m.name,
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: active ? Colors.white : c.textPrimary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 20),

            // 02 / Bare-Metal Hardware Key Strip (Not boxed inside a card)
            Row(
              children: [
                Expanded(
                  child: StudioSectionLabel(
                    index: '02',
                    title: 'Virtual Hardware Keys',
                    accentColor: c.signal,
                  ),
                ),
                const SizedBox(width: 12),
                Text(
                  serviceRunning ? 'PILL ON' : 'PILL OFF',
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: serviceRunning ? c.signal : c.textMuted,
                  ),
                ),
                const SizedBox(width: 6),
                Switch(value: _settings.overlayEnabled, onChanged: _toggleAssistant),
              ],
            ),
            const SizedBox(height: 10),
            _buildHardwareKeybar(c),
            const SizedBox(height: 20),

            // 03 / Quick Actions
            StudioSectionLabel(
              index: '03',
              title: 'Quick Actions',
              actionLabel: 'Customize',
              onAction: _customizeQuickActions,
              accentColor: c.ochre,
            ),
            const SizedBox(height: 10),
            _buildQuickActionsGrid(c),
            const SizedBox(height: 20),

            // 04 / Studio Directory (Hairline editorial ledger — no 2x3 card grid)
            StudioSectionLabel(
              index: '04',
              title: '${AppBranding.appName} Suite',
              accentColor: c.cobalt,
            ),
            const SizedBox(height: 4),
            _buildStudioDirectory(c, paymentPaused: paymentPaused),
            const SizedBox(height: 18),

            // Personalized Activity Summary Banner
            _buildDailyActivityNote(c),
          ],
        ),
      ),
    );
  }

  Widget _buildLiveActivityRibbon(KnurloColors c) {
    final focusMins = (_focusRemainingSeconds / 60).ceil();
    final strictMins = (_strictRemainingSeconds / 60).ceil();

    return Column(
      children: [
        if (_pillSnoozed)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: StudioSheet(
              leftAccent: c.ochre,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: Row(
                children: [
                  Icon(Icons.visibility_off_outlined, size: 17, color: c.ochre),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Floating pill snoozed (30m)',
                      style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: c.textPrimary),
                    ),
                  ),
                  TextButton(
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    onPressed: () async {
                      await NativeBridge.restoreSnoozedPill();
                      await _refreshDashboard();
                    },
                    child: Text('Restore', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: c.signal)),
                  ),
                ],
              ),
            ),
          ),
        if (_focusRunning)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: StudioSheet(
              leftAccent: _focusIsBreak ? c.cobalt : c.sage,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              onTap: () => _switchToTab(2),
              child: Row(
                children: [
                  Icon(Icons.timer_rounded, size: 17, color: _focusIsBreak ? c.cobalt : c.sage),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      _focusIsBreak
                          ? 'Break in progress • ~${focusMins}m left'
                          : 'Focus active ($_focusTag) • ~${focusMins}m left',
                      style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: c.textPrimary),
                    ),
                  ),
                  Icon(Icons.chevron_right_rounded, size: 18, color: c.textMuted),
                ],
              ),
            ),
          ),
        if (_strictLockActive)
          StudioSheet(
            leftAccent: c.crimson,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const BlockerScreen()),
            ).then((_) => _refreshDashboard()),
            child: Row(
              children: [
                Icon(Icons.lock_clock_rounded, size: 17, color: c.crimson),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Strict Focus Lock • ~${strictMins}m until auto-unlock',
                    style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: c.textPrimary),
                  ),
                ),
                Icon(Icons.chevron_right_rounded, size: 18, color: c.textMuted),
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildInstrumentStatusPlate(
    KnurloColors c, {
    required bool coreMissing,
    required bool serviceRunning,
    required bool paymentPaused,
    required int grantedCount,
  }) {
    final statusColor = coreMissing ? c.ochre : (paymentPaused ? c.cobalt : c.sage);
    final headline = coreMissing
        ? 'Core Access Needed'
        : (paymentPaused
            ? 'Payment Shield Paused'
            : (serviceRunning ? 'Studio Console Armed' : 'Protection Standing By'));
    final actionText = coreMissing
        ? 'Review Permissions'
        : (serviceRunning ? 'Floating pill live — tap to pause' : 'Tap to launch floating pill');

    return StudioSheet(
      leftAccent: statusColor,
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
      onTap: () {
        if (coreMissing) {
          Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const PermissionCentreScreen()),
          ).then((_) => _refreshDashboard());
        } else {
          _toggleAssistant(!_settings.overlayEnabled);
        }
      },
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            flex: 12,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('SYSTEM STATUS', style: AppTheme.studioLabel(context, size: 9.5, color: statusColor)),
                const SizedBox(height: 4),
                Text(
                  headline,
                  style: AppTheme.editorialDisplay(context, size: 19),
                ),
                const SizedBox(height: 4),
                Text(
                  actionText,
                  style: TextStyle(fontSize: 11.5, color: c.textSecondary, height: 1.3),
                ),
              ],
            ),
          ),
          Container(
            width: 1,
            height: 74,
            margin: const EdgeInsets.symmetric(horizontal: 12),
            color: c.border,
          ),
          Expanded(
            flex: 9,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _ledgerMetric('PERMS', '$grantedCount/6', coreMissing ? c.ochre : c.cobalt, c),
                const SizedBox(height: 5),
                _ledgerMetric('FOCUS', '${_focusMinutesToday}m', _focusMinutesToday > 0 ? c.sage : c.textMuted, c),
                const SizedBox(height: 5),
                _ledgerMetric('SHORTS', _shortsMode == 'off' ? 'OFF' : '$_shortsToday', c.plum, c),
                const SizedBox(height: 5),
                _ledgerMetric(
                  _isBatteryCharging ? 'CHG' : 'BATT',
                  '$_batteryLevel%',
                  _isBatteryCharging ? c.ochre : c.textPrimary,
                  c,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _ledgerMetric(String label, String val, Color color, KnurloColors c) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: c.textMuted)),
        Text(
          val,
          style: TextStyle(
            fontFamily: 'monospace',
            fontSize: 11.5,
            fontWeight: FontWeight.w700,
            fontFeatures: const [FontFeature.tabularFigures()],
            color: color,
          ),
        ),
      ],
    );
  }

  Widget _buildHardwareKeybar(KnurloColors c) {
    final keys = [
      ('Lock Screen', 'LOCK', Icons.lock_outline_rounded, () async {
        await SmartModeController.recordToolUsage('Lock Screen');
        await NativeBridge.lockScreen();
        _refreshDashboard();
      }),
      ('Volume Down', 'VOL -', Icons.volume_down_rounded, () async {
        await SmartModeController.recordToolUsage('Volume Down');
        await NativeBridge.volumeDown();
      }),
      ('Volume Up', 'VOL +', Icons.volume_up_rounded, () async {
        await SmartModeController.recordToolUsage('Volume Up');
        await NativeBridge.volumeUp();
      }),
      ('Screenshot', 'SHOT', Icons.screenshot_rounded, () async {
        await SmartModeController.recordToolUsage('Screenshot');
        await NativeBridge.takeScreenshot();
      }),
      ('Power Menu', 'PWR', Icons.power_settings_new_rounded, () async {
        await SmartModeController.recordToolUsage('Power Menu');
        await NativeBridge.showPowerMenu();
      }),
    ];

    return Container(
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: c.border),
      ),
      child: Row(
        children: keys.asMap().entries.map((entry) {
          final i = entry.key;
          final k = entry.value;
          return Expanded(
            child: Tooltip(
              message: k.$1,
              child: InkWell(
                onTap: k.$4,
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 11),
                  decoration: BoxDecoration(
                    border: i < keys.length - 1
                        ? Border(right: BorderSide(color: c.border, width: 1))
                        : null,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(k.$3, size: 19, color: i == 4 ? c.crimson : c.textPrimary),
                      const SizedBox(height: 4),
                      Text(
                        k.$2,
                        style: TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 9.5,
                          fontWeight: FontWeight.w700,
                          color: c.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildQuickActionsGrid(KnurloColors c) {
    final definitions = <String, (IconData, String, Color, bool, VoidCallback)>{
      'lock': (
        Icons.lock_outline_rounded,
        'Lock',
        c.signal,
        false,
        () async {
          await SmartModeController.recordToolUsage('Lock Screen');
          await NativeBridge.lockScreen();
          _refreshDashboard();
        }
      ),
      'screenshot': (
        Icons.screenshot_rounded,
        'Screenshot',
        c.cobalt,
        false,
        () async {
          await SmartModeController.recordToolUsage('Screenshot');
          await NativeBridge.takeScreenshot();
          _refreshDashboard();
        }
      ),
      'torch': (
        _isTorchOn ? Icons.flashlight_on_rounded : Icons.flashlight_off_rounded,
        'Flashlight',
        c.ochre,
        _isTorchOn,
        () async {
          await SmartModeController.recordToolUsage('Flashlight');
          final next = await NativeBridge.toggleTorch(!_isTorchOn);
          if (mounted) setState(() => _isTorchOn = next);
          _refreshDashboard();
        }
      ),
      'volume': (
        Icons.volume_up_rounded,
        'Volume',
        c.signal,
        false,
        () async {
          await SmartModeController.recordToolUsage('Volume Panel');
          await NativeBridge.openVolumePanel();
          _refreshDashboard();
        }
      ),
      'power': (
        Icons.power_settings_new_rounded,
        'Power Menu',
        c.crimson,
        false,
        () async {
          await SmartModeController.recordToolUsage('Power Menu');
          await NativeBridge.showPowerMenu();
          _refreshDashboard();
        }
      ),
      'awake': (
        _isAwake ? Icons.lightbulb_rounded : Icons.lightbulb_outline_rounded,
        'Keep Awake',
        c.sage,
        _isAwake,
        () async {
          await SmartModeController.recordToolUsage('Keep Awake');
          final next = !_isAwake;
          await NativeBridge.setKeepScreenOn(next);
          if (mounted) setState(() => _isAwake = next);
          _refreshDashboard();
        }
      ),
      'dim': (
        Icons.brightness_4_outlined,
        'Extra Dim',
        c.plum,
        false,
        () async {
          await SmartModeController.recordToolUsage('Extra Dim');
          final cur = await NativeBridge.getExtraDimSettings();
          final next = !((cur['enabled'] as bool?) ?? false);
          await NativeBridge.setExtraDim(
            enable: next,
            opacity: ((cur['opacity'] as num?) ?? 0.35).toDouble(),
          );
          _refreshDashboard();
        }
      ),
      'pay_safe': (
        Icons.verified_user_outlined,
        'Pay Safe 5m',
        c.cobalt,
        false,
        () async {
          await SmartModeController.recordToolUsage('Pay Safe (5m)');
          await NativeBridge.pauseForPayment(minutes: 5);
          _refreshDashboard();
        }
      ),
      'notif': (
        Icons.notifications_none_rounded,
        'Shade',
        c.ochre,
        false,
        () async {
          await SmartModeController.recordToolUsage('Notification Shade');
          await NativeBridge.openNotifications();
        }
      ),
    };

    final visible = _favoriteActions.where((id) => definitions.containsKey(id)).toList();
    if (visible.isEmpty) {
      return EmptyState(
        icon: Icons.apps_outlined,
        title: 'No Quick Actions Selected',
        message: 'Tap Customize to pin shortcuts here.',
        actionLabel: 'Customize',
        onAction: _customizeQuickActions,
      );
    }

    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: visible.length,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        mainAxisSpacing: 8,
        crossAxisSpacing: 8,
        childAspectRatio: 1.32,
      ),
      itemBuilder: (_, idx) {
        final item = definitions[visible[idx]]!;
        return QuickActionButton(
          icon: item.$1,
          label: item.$2,
          accentColor: item.$3,
          isActive: item.$4,
          onTap: item.$5,
        );
      },
    );
  }

  Widget _buildStudioDirectory(KnurloColors c, {required bool paymentPaused}) {
    return Column(
      children: [
        StudioLedgerRow(
          icon: Icons.layers_outlined,
          title: 'Context App Profiles',
          subtitle: 'Custom floating console actions, opacity & Keep Awake per app',
          statusText: '$_contextProfilesCount APPS',
          statusColor: c.signal,
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const AppProfilesScreen()),
          ).then((_) => _refreshDashboard()),
        ),
        Divider(height: 1, color: c.border),
        StudioLedgerRow(
          icon: Icons.health_and_safety_outlined,
          title: 'Device Reliability Centre',
          subtitle: 'Live service health checks, schedules & OEM battery guide',
          statusText: 'CHECK',
          statusColor: c.sage,
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const DiagnosticsScreen()),
          ).then((_) => _refreshDashboard()),
        ),
        Divider(height: 1, color: c.border),
        StudioLedgerRow(
          icon: Icons.history_rounded,
          title: 'Action History & Restore',
          subtitle: 'Compare-and-restore ledger & Stop Active Routines control',
          statusText: 'LOG',
          statusColor: c.cobalt,
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const ActionHistoryScreen()),
          ).then((_) => _refreshDashboard()),
        ),
        Divider(height: 1, color: c.border),
        StudioLedgerRow(
          icon: Icons.verified_user_outlined,
          title: 'Payment Shield',
          subtitle: 'Auto-detaches overlays during UPI & bank sessions',
          statusText: paymentPaused ? 'PAUSED 5M' : (_paymentAutoHide ? 'ARMED' : 'MANUAL'),
          statusColor: c.cobalt,
          onTap: () => _jumpToTab(1),
        ),
        Divider(height: 1, color: c.border),
        StudioLedgerRow(
          icon: Icons.play_disabled_outlined,
          title: 'Short-Video Guard',
          subtitle: 'Blocks Shorts/Reels without locking study videos',
          statusText: _shortsMode == 'off'
              ? 'OFF'
              : (_shortsMode == 'block' ? 'BLOCKED' : '$_shortsToday TODAY'),
          statusColor: c.plum,
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const BlockerScreen()),
          ).then((_) => _refreshDashboard()),
        ),
        Divider(height: 1, color: c.border),
        StudioLedgerRow(
          icon: Icons.shield_outlined,
          title: 'App & Website Blocker',
          subtitle: '$_activeSchedulesCount schedule${_activeSchedulesCount == 1 ? "" : "s"} • $_blockedWebsitesCount domain${_blockedWebsitesCount == 1 ? "" : "s"} blocked',
          statusText: _blockerEnabled ? '$_blockedAppsCount APPS' : 'STANDBY',
          statusColor: c.signal,
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const BlockerScreen()),
          ).then((_) => _refreshDashboard()),
        ),
        Divider(height: 1, color: c.border),
        StudioLedgerRow(
          icon: Icons.wallpaper_outlined,
          title: 'Auto Wallpaper',
          subtitle: 'Gallery shuffle, local folders & weekday schedule',
          statusText: _wallpaperEnabled ? 'ACTIVE' : 'PAUSED',
          statusColor: c.plum,
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const WallpaperScreen()),
          ).then((_) => _refreshDashboard()),
        ),
        Divider(height: 1, color: c.border),
        StudioLedgerRow(
          icon: Icons.timer_outlined,
          title: 'Focus Tools',
          subtitle: '$_focusSessionsToday session${_focusSessionsToday == 1 ? "" : "s"} logged today',
          statusText: _focusMinutesToday > 0 ? '${_focusMinutesToday}M' : 'READY',
          statusColor: c.sage,
          onTap: () => _jumpToTab(2),
        ),
      ],
    );
  }

  Widget _buildDailyActivityNote(KnurloColors c) {
    final hasUsage = _permissions['usageStats'] ?? false;
    final usageSummary = hasUsage
        ? 'Screen time today: ${_formatDuration(_screenTimeMinutesToday)} across $_unlocksToday unlocks.'
        : 'Enable Usage Access in Permission Centre to view daily screen time here.';

    return StudioSheet(
      backgroundColor: c.secondaryBackground,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.article_outlined, size: 16, color: c.textSecondary),
              const SizedBox(width: 8),
              Text("TODAY'S STUDIO NOTE", style: AppTheme.studioLabel(context, size: 10)),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            usageSummary,
            style: TextStyle(fontSize: 12.5, color: c.textPrimary, height: 1.4),
          ),
          if (_recentTools.isNotEmpty) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: _recentTools.map((tool) {
                return Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                  decoration: BoxDecoration(
                    color: c.surface,
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(color: c.border),
                  ),
                  child: Text(
                    tool,
                    style: TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                      color: c.textSecondary,
                    ),
                  ),
                );
              }).toList(),
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _customizeQuickActions() async {
    final labels = {
      'lock': 'Lock Screen',
      'screenshot': 'Screenshot',
      'torch': 'Flashlight',
      'volume': 'Volume Panel',
      'power': 'Power Menu',
      'awake': 'Keep Screen Awake',
      'dim': 'Extra Dim Filter',
      'pay_safe': 'Pay Safe (5m)',
      'notif': 'Notification Shade',
    };
    final orderedAll = <String>[
      ..._favoriteActions.where((id) => SmartModeController.allQuickActionIds.contains(id)),
      ...SmartModeController.allQuickActionIds.where((id) => !_favoriteActions.contains(id)),
    ];
    final selected = Set<String>.from(_favoriteActions);
    final c = AppTheme.of(context);

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: c.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Customize Quick Actions', style: AppTheme.editorialDisplay(context, size: 19)),
                const SizedBox(height: 4),
                Text('Select pinned shortcuts and adjust key order.',
                    style: TextStyle(fontSize: 12, color: c.textSecondary)),
                const SizedBox(height: 10),
                ...orderedAll.asMap().entries.map((entry) {
                  final idx = entry.key;
                  final id = entry.value;
                  return Row(
                    children: [
                      Checkbox(
                        value: selected.contains(id),
                        onChanged: (v) {
                          setModal(() {
                            if (v == true) {
                              selected.add(id);
                            } else {
                              selected.remove(id);
                            }
                          });
                        },
                      ),
                      Expanded(
                        child: Text(
                          labels[id] ?? id,
                          style: TextStyle(
                            color: selected.contains(id) ? c.textPrimary : c.textMuted,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Move up',
                        visualDensity: VisualDensity.compact,
                        icon: Icon(Icons.keyboard_arrow_up_rounded,
                            color: idx > 0 ? c.signal : c.textMuted.withValues(alpha: 0.3)),
                        onPressed: idx > 0
                            ? () => setModal(() {
                                  final item = orderedAll.removeAt(idx);
                                  orderedAll.insert(idx - 1, item);
                                })
                            : null,
                      ),
                      IconButton(
                        tooltip: 'Move down',
                        visualDensity: VisualDensity.compact,
                        icon: Icon(Icons.keyboard_arrow_down_rounded,
                            color: idx < orderedAll.length - 1 ? c.signal : c.textMuted.withValues(alpha: 0.3)),
                        onPressed: idx < orderedAll.length - 1
                            ? () => setModal(() {
                                  final item = orderedAll.removeAt(idx);
                                  orderedAll.insert(idx + 1, item);
                                })
                            : null,
                      ),
                    ],
                  );
                }),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: c.signal,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                    onPressed: () async {
                      final ordered = orderedAll.where(selected.contains).toList();
                      await SmartModeController.saveFavoriteActions(ordered);
                      if (mounted) setState(() => _favoriteActions = ordered);
                      if (ctx.mounted) Navigator.pop(ctx);
                    },
                    child: const Text('Save Favorites', style: TextStyle(fontWeight: FontWeight.w700)),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
