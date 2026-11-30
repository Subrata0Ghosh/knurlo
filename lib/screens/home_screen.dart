import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../config/app_branding.dart';
import '../models/app_settings.dart';
import '../models/smart_mode.dart';
import '../services/native_bridge.dart';
import '../theme/app_theme.dart';
import '../widgets/modemint_components.dart';
import 'blocker_screen.dart';
import 'control_screen.dart';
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
  bool _isLoading = true;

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

  @override
  void initState() {
    super.initState();
    _themeController = widget.themeController ?? ThemeController();
    WidgetsBinding.instance.addObserver(this);
    _initialize();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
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
    } catch (_) {
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _refreshDashboard() async {
    try {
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

      final prefs = await SharedPreferences.getInstance();
      final now = DateTime.now();
      final todayStr = '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
      final focusMins = prefs.getString('focus_stats_date') == todayStr
          ? (prefs.getInt('focus_minutes_today') ?? 0)
          : 0;
      final focusSess = prefs.getString('focus_stats_date') == todayStr
          ? (prefs.getInt('focus_sessions_today') ?? 0)
          : 0;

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
        });
      }
    } catch (_) {}
  }

  String _greetingText() {
    final h = DateTime.now().hour;
    if (h < 12) return 'Good morning';
    if (h < 17) return 'Good afternoon';
    return 'Good evening';
  }

  String _formattedDate() {
    final now = DateTime.now();
    const weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    return '${weekdays[now.weekday - 1]}, ${months[now.month - 1]} ${now.day}';
  }

  String _formatDuration(int mins) {
    final h = mins ~/ 60;
    final m = mins % 60;
    return h > 0 ? '${h}h ${m}m' : '${m}m';
  }

  Future<void> _toggleAssistant(bool enable) async {
    if (enable && !((_permissions['overlay'] ?? false) && (_permissions['accessibility'] ?? false))) {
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

  Future<void> _onModeTapped(SmartModeDescriptor desc) async {
    if (desc.id == SmartModeId.custom) {
      final shouldEdit = _activeMode == SmartModeId.custom ? false : await _showCustomModeSheet();
      if (shouldEdit == false && _activeMode == SmartModeId.custom) {
        await SmartModeController.clearActiveMode();
        setState(() => _activeMode = null);
        return;
      }
    } else if (_activeMode == desc.id) {
      await SmartModeController.clearActiveMode();
      setState(() => _activeMode = null);
      return;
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
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) => Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(color: c.border, borderRadius: BorderRadius.circular(10)),
                ),
              ),
              const SizedBox(height: 16),
              Text('Configure Custom Mode', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: c.textPrimary)),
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
                    backgroundColor: c.mint,
                    foregroundColor: const Color(0xFF062018),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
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
    if (_isLoading) {
      return Scaffold(
        body: Center(child: CircularProgressIndicator(color: c.mint)),
      );
    }

    return Scaffold(
      body: IndexedStack(
        index: _selectedTabIndex,
        children: [
          _buildHomeTab(c),
          _visitedTabs.contains(1)
              ? ControlScreen(themeController: _themeController, onStateChanged: _refreshDashboard)
              : const SizedBox.shrink(),
          _visitedTabs.contains(2)
              ? FocusTimerScreen(themeController: _themeController)
              : const SizedBox.shrink(),
          _visitedTabs.contains(3)
              ? PowerToolsScreen(themeController: _themeController)
              : const SizedBox.shrink(),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedTabIndex,
        onDestinationSelected: (idx) {
          setState(() {
            _selectedTabIndex = idx;
            _visitedTabs.add(idx);
          });
          if (idx == 0) _refreshDashboard();
        },
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home_rounded),
            label: 'Home',
          ),
          NavigationDestination(
            icon: Icon(Icons.touch_app_outlined),
            selectedIcon: Icon(Icons.touch_app_rounded),
            label: 'Control',
          ),
          NavigationDestination(
            icon: Icon(Icons.spa_outlined),
            selectedIcon: Icon(Icons.spa_rounded),
            label: 'Focus',
          ),
          NavigationDestination(
            icon: Icon(Icons.build_outlined),
            selectedIcon: Icon(Icons.build_rounded),
            label: 'Tools',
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
        'Payment Shield',
        'Auto-hide overlays on UPI & bank apps',
        Icons.verified_user_rounded,
        c.mint,
        () => _jumpToTab(1),
      ),
      (
        'Floating Assistant & Keys',
        'Pill position, size, tap & swipe actions',
        Icons.touch_app_rounded,
        c.teal,
        () => _jumpToTab(1),
      ),
      (
        'Short-Video Guard',
        'Block Shorts & Reels across apps',
        Icons.play_disabled_rounded,
        c.violet,
        () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const BlockerScreen()),
            ).then((_) => _refreshDashboard()),
      ),
      (
        'Scheduled App Blocker',
        'Weekday rules & custom app restrictions',
        Icons.shield_rounded,
        c.teal,
        () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const BlockerScreen()),
            ).then((_) => _refreshDashboard()),
      ),
      (
        'Website Blocker',
        'Block only specific domains in mobile browsers',
        Icons.public_off_rounded,
        c.teal,
        () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const BlockerScreen()),
            ).then((_) => _refreshDashboard()),
      ),
      (
        'Focus Timer & Wellbeing',
        'Pomodoro, Box Breathing & 7-day usage',
        Icons.spa_rounded,
        c.mint,
        () => _jumpToTab(2),
      ),
      (
        'Auto Wallpaper Engine',
        'Gallery shuffle, folders & day-wise',
        Icons.wallpaper_rounded,
        c.violet,
        () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const WallpaperScreen()),
            ).then((_) => _refreshDashboard()),
      ),
      (
        'Power & Device Tools',
        'Battery, Flashlight, Extra Dim, Volume',
        Icons.build_rounded,
        c.teal,
        () => _jumpToTab(3),
      ),
      (
        'Permission Centre',
        'Accessibility, Overlay, Usage & disclosures',
        Icons.security_rounded,
        c.mint,
        () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const PermissionCentreScreen()),
            ).then((_) => _refreshDashboard()),
      ),
      (
        'Settings & Backup',
        'Theme, Charging alerts, Export/Import JSON',
        Icons.settings_rounded,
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
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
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
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: c.border,
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                const SizedBox(height: 14),
                TextField(
                  autofocus: true,
                  style: TextStyle(color: c.textPrimary, fontSize: 14.5),
                  decoration: InputDecoration(
                    hintText: 'Search tools, guards, settings...',
                    hintStyle: TextStyle(color: c.textMuted),
                    prefixIcon: Icon(Icons.search_rounded, color: c.teal),
                    filled: true,
                    fillColor: c.surfaceElevated,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide(color: c.border),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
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
                    separatorBuilder: (_, _) => const SizedBox(height: 6),
                    itemBuilder: (_, idx) {
                      final it = filtered[idx];
                      return ListTile(
                        dense: true,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        tileColor: c.surfaceElevated,
                        leading: Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            color: it.$4.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Icon(it.$3, color: it.$4, size: 19),
                        ),
                        title: Text(it.$1, style: TextStyle(color: c.textPrimary, fontWeight: FontWeight.w700, fontSize: 13.5)),
                        subtitle: Text(it.$2, style: TextStyle(color: c.textSecondary, fontSize: 11.5)),
                        trailing: Icon(Icons.chevron_right_rounded, color: c.textSecondary, size: 18),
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

  Future<void> _showQuickModesSheet() async {
    final c = AppTheme.of(context);
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: c.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Smart Modes',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: c.textPrimary),
                ),
                if (_activeMode != null)
                  TextButton(
                    onPressed: () async {
                      await SmartModeController.clearActiveMode();
                      if (mounted) setState(() => _activeMode = null);
                      if (ctx.mounted) Navigator.pop(ctx);
                    },
                    child: Text('Clear', style: TextStyle(color: c.teal, fontWeight: FontWeight.w700)),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: SmartModeController.modes.length,
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                mainAxisSpacing: 10,
                crossAxisSpacing: 10,
                childAspectRatio: 1.55,
              ),
              itemBuilder: (_, idx) {
                final m = SmartModeController.modes[idx];
                return ModeCard(
                  icon: m.icon,
                  name: m.name,
                  subtitle: m.subtitle,
                  isActive: _activeMode == m.id,
                  accentColor: m.id == SmartModeId.payment ? c.teal : c.mint,
                  onTap: () {
                    Navigator.pop(ctx);
                    _onModeTapped(m);
                  },
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHomeTab(ModeMintColors c) {
    final serviceRunning = _permissions['serviceRunning'] ?? false;
    final paymentPaused = _permissions['paymentPaused'] ?? false;
    final grantedList = [
      _permissions['accessibility'] ?? false,
      _permissions['overlay'] ?? false,
      _permissions['notification'] ?? false,
      _permissions['usageStats'] ?? false,
      _permissions['batteryOptimization'] ?? false,
      _permissions['dndAccess'] ?? false,
    ];
    final grantedCount = grantedList.where((e) => e).length;
    final coreMissing = !(_permissions['accessibility'] ?? false) || !(_permissions['overlay'] ?? false);

    return Scaffold(
      appBar: ModeMintAppBar(
        title: AppTheme.appName,
        subtitle: AppTheme.tagline,
        showLogo: true,
        actions: [
          IconButton(
            tooltip: 'Search Tools',
            icon: Icon(Icons.search_rounded, color: c.textSecondary),
            onPressed: _openSearchLauncher,
          ),
          IconButton(
            tooltip: 'Permission Centre',
            icon: Icon(
              coreMissing ? Icons.security_update_warning_rounded : Icons.verified_user_outlined,
              color: coreMissing ? c.warning : c.mint,
            ),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const PermissionCentreScreen()),
            ).then((_) => _refreshDashboard()),
          ),
          IconButton(
            tooltip: 'Settings',
            icon: Icon(Icons.settings_outlined, color: c.textSecondary),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => SettingsScreen(themeController: _themeController)),
            ).then((_) => _refreshDashboard()),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _refreshDashboard,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: [
            // Greeting & Date
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _greetingText(),
                        style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                          color: c.textPrimary,
                          letterSpacing: -0.5,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        _formattedDate(),
                        style: TextStyle(fontSize: 13, color: c.textSecondary, fontWeight: FontWeight.w500),
                      ),
                    ],
                  ),
                ),
                if (_activeMode != null)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: c.mint.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: c.mint.withValues(alpha: 0.4)),
                    ),
                    child: Text(
                      '${SmartModeController.modes.firstWhere((m) => m.id == _activeMode).name} Mode',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: c.mint),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 14),

            // Split 2-Column Hero Row (System Status + Quick Status)
            _buildHeroStatusRow(
              c,
              coreMissing: coreMissing,
              serviceRunning: serviceRunning,
              paymentPaused: paymentPaused,
              grantedCount: grantedCount,
            ),
            const SizedBox(height: 14),

            // Virtual Hardware Keys Quick Strip
            _buildVirtualKeysStrip(c, serviceRunning: serviceRunning),
            const SizedBox(height: 18),

            // 2x3 Azovyn Feature Grid
            const SectionHeader(title: '${AppBranding.appName} Suite'),
            const SizedBox(height: 10),
            _buildFeatureGrid(c, paymentPaused: paymentPaused),
            const SizedBox(height: 20),

            // Important Quick Actions
            SectionHeader(
              title: 'Quick Actions',
              actionLabel: 'Customize',
              onAction: _customizeQuickActions,
            ),
            const SizedBox(height: 10),
            _buildQuickActionsGrid(c),
            const SizedBox(height: 20),

            // Smart Modes
            SectionHeader(
              title: 'Smart Modes',
              actionLabel: _activeMode != null ? 'Clear' : 'Custom',
              onAction: () async {
                if (_activeMode != null) {
                  await SmartModeController.clearActiveMode();
                  setState(() => _activeMode = null);
                } else {
                  await _showCustomModeSheet();
                }
              },
            ),
            const SizedBox(height: 10),
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: SmartModeController.modes.length,
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                mainAxisSpacing: 10,
                crossAxisSpacing: 10,
                childAspectRatio: 1.45,
              ),
              itemBuilder: (context, idx) {
                final m = SmartModeController.modes[idx];
                return ModeCard(
                  icon: m.icon,
                  name: m.name,
                  subtitle: m.subtitle,
                  isActive: _activeMode == m.id,
                  accentColor: m.id == SmartModeId.payment ? c.teal : c.mint,
                  onTap: () => _onModeTapped(m),
                );
              },
            ),
            const SizedBox(height: 20),

            // Today's Overview Cards
            const SectionHeader(title: "Today's Overview"),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: _overviewMiniCard(
                    c: c,
                    icon: Icons.timer_outlined,
                    color: c.mint,
                    value: '${_focusMinutesToday}m',
                    label: 'Focus ($_focusSessionsToday sess)',
                    onTap: () => _jumpToTab(2),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _overviewMiniCard(
                    c: c,
                    icon: Icons.shield_outlined,
                    color: c.teal,
                    value: _blockerEnabled ? '$_blockedAppsCount apps' : 'Off',
                    label: '$_activeSchedulesCount sched • $_blockedWebsitesCount sites • ${_shortsMode == "off" ? "Shorts Off" : "$_shortsToday shorts"}',
                    onTap: () => _jumpToTab(2),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  flex: 3,
                  child: DashboardCard(
                    onTap: () => _jumpToTab(2),
                    padding: const EdgeInsets.all(14),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(9),
                          decoration: BoxDecoration(
                            color: c.teal.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Icon(Icons.donut_large_rounded, color: c.teal, size: 20),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Screen Time',
                                  style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: c.textPrimary)),
                              const SizedBox(height: 2),
                              Text(
                                (_permissions['usageStats'] ?? false)
                                    ? '${_formatDuration(_screenTimeMinutesToday)} • $_unlocksToday unlocks'
                                    : 'Enable Usage Access',
                                style: TextStyle(fontSize: 11.5, color: c.textSecondary),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 2,
                  child: DashboardCard(
                    onTap: () => _jumpToTab(3),
                    padding: const EdgeInsets.all(14),
                    child: Row(
                      children: [
                        Icon(
                          _isBatteryCharging ? Icons.battery_charging_full_rounded : Icons.battery_std_rounded,
                          color: _isBatteryCharging ? c.mint : c.teal,
                          size: 20,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '$_batteryLevel%',
                                style: TextStyle(
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w800,
                                  color: _isBatteryCharging ? c.mint : c.textPrimary,
                                  fontFeatures: const [FontFeature.tabularFigures()],
                                ),
                              ),
                              Text(
                                _isBatteryCharging ? 'Charging' : 'Battery',
                                style: TextStyle(fontSize: 11, color: c.textSecondary),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),

            if (_recentTools.isNotEmpty) ...[
              const SizedBox(height: 20),
              const SectionHeader(title: 'Recently Used Tools'),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: _recentTools.map((tool) {
                  return Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                    decoration: BoxDecoration(
                      color: c.surface,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: c.border),
                    ),
                    child: Text(tool, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: c.textPrimary)),
                  );
                }).toList(),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildHeroStatusRow(
    ModeMintColors c, {
    required bool coreMissing,
    required bool serviceRunning,
    required bool paymentPaused,
    required int grantedCount,
  }) {
    final heroAccent = coreMissing
        ? c.warning
        : (paymentPaused ? c.teal : c.mint);
    final heroTitle = coreMissing
        ? 'SETUP\nNEEDED'
        : (paymentPaused ? 'PAYMENT\nSAFE' : 'SYSTEM\nSECURE');
    final heroBadge = coreMissing
        ? 'Grant Core Access'
        : (serviceRunning ? 'Assistant Active' : 'Protection Ready');

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            flex: 11,
            child: InkWell(
              borderRadius: BorderRadius.circular(18),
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
              child: Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(18),
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      heroAccent.withValues(alpha: 0.28),
                      c.violet.withValues(alpha: 0.22),
                      c.surfaceElevated,
                    ],
                  ),
                  border: Border.all(color: heroAccent.withValues(alpha: 0.45), width: 1.2),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          heroTitle,
                          style: TextStyle(
                            color: c.textPrimary,
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            height: 1.15,
                            letterSpacing: 0.3,
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(
                            color: heroAccent.withValues(alpha: 0.2),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            coreMissing ? Icons.warning_amber_rounded : Icons.verified_user_rounded,
                            size: 16,
                            color: heroAccent,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                      decoration: BoxDecoration(
                        color: c.background.withValues(alpha: 0.55),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: heroAccent.withValues(alpha: 0.35)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            serviceRunning ? Icons.check_circle_rounded : Icons.radio_button_checked_rounded,
                            size: 13,
                            color: heroAccent,
                          ),
                          const SizedBox(width: 5),
                          Flexible(
                            child: Text(
                              heroBadge,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: c.textPrimary,
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            flex: 10,
            child: DashboardCard(
              padding: const EdgeInsets.all(14),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const PermissionCentreScreen()),
              ).then((_) => _refreshDashboard()),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Quick Status',
                        style: TextStyle(
                          color: c.textPrimary,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Icon(Icons.chevron_right_rounded, size: 16, color: c.textSecondary),
                    ],
                  ),
                  const SizedBox(height: 8),
                  _quickStatusRow(
                    c,
                    dotColor: coreMissing ? c.warning : c.mint,
                    label: 'Perms',
                    value: '$grantedCount/6',
                  ),
                  const SizedBox(height: 4),
                  _quickStatusRow(
                    c,
                    dotColor: _shortsMode == 'off' ? c.textMuted : c.violet,
                    label: 'Shorts',
                    value: _shortsMode == 'off' ? 'Off' : '$_shortsToday',
                  ),
                  const SizedBox(height: 4),
                  _quickStatusRow(
                    c,
                    dotColor: _focusMinutesToday > 0 ? c.teal : c.textMuted,
                    label: 'Focus',
                    value: '${_focusMinutesToday}m',
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _quickStatusRow(
    ModeMintColors c, {
    required Color dotColor,
    required String label,
    required String value,
  }) {
    return Row(
      children: [
        Container(
          width: 7,
          height: 7,
          decoration: BoxDecoration(color: dotColor, shape: BoxShape.circle),
        ),
        const SizedBox(width: 7),
        Expanded(
          child: Text(
            label,
            style: TextStyle(color: c.textSecondary, fontSize: 12),
          ),
        ),
        Text(
          value,
          style: TextStyle(
            color: c.textPrimary,
            fontSize: 12,
            fontWeight: FontWeight.w700,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }

  Widget _buildVirtualKeysStrip(ModeMintColors c, {required bool serviceRunning}) {
    return DashboardCard(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Virtual Hardware Keys',
                      style: TextStyle(
                        color: c.textPrimary,
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      serviceRunning
                          ? 'Floating assistant pill active on screen'
                          : 'One-tap system & floating key controls',
                      style: TextStyle(color: c.textSecondary, fontSize: 11.5),
                    ),
                  ],
                ),
              ),
              Switch(value: _settings.overlayEnabled, onChanged: _toggleAssistant),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              _hwKeyButton(
                c,
                tooltip: 'Lock Screen',
                icon: Icons.lock_outline_rounded,
                color: c.mint,
                onTap: () async {
                  await SmartModeController.recordToolUsage('Lock Screen');
                  await NativeBridge.lockScreen();
                  _refreshDashboard();
                },
              ),
              const SizedBox(width: 8),
              _hwKeyButton(
                c,
                tooltip: 'Volume Down',
                icon: Icons.volume_down_rounded,
                color: c.teal,
                onTap: () async {
                  await SmartModeController.recordToolUsage('Volume Down');
                  await NativeBridge.volumeDown();
                },
              ),
              const SizedBox(width: 8),
              _hwKeyButton(
                c,
                tooltip: 'Volume Up',
                icon: Icons.volume_up_rounded,
                color: c.teal,
                onTap: () async {
                  await SmartModeController.recordToolUsage('Volume Up');
                  await NativeBridge.volumeUp();
                },
              ),
              const SizedBox(width: 8),
              _hwKeyButton(
                c,
                tooltip: 'Screenshot',
                icon: Icons.screenshot_rounded,
                color: c.violet,
                onTap: () async {
                  await SmartModeController.recordToolUsage('Screenshot');
                  await NativeBridge.takeScreenshot();
                },
              ),
              const SizedBox(width: 8),
              _hwKeyButton(
                c,
                tooltip: 'Power Menu',
                icon: Icons.power_settings_new_rounded,
                color: c.danger,
                onTap: () async {
                  await SmartModeController.recordToolUsage('Power Menu');
                  await NativeBridge.showPowerMenu();
                },
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _hwKeyButton(
    ModeMintColors c, {
    required String tooltip,
    required IconData icon,
    required Color color,
    required VoidCallback onTap,
  }) {
    return Expanded(
      child: Tooltip(
        message: tooltip,
        child: Material(
          color: c.surfaceElevated,
          borderRadius: BorderRadius.circular(12),
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: onTap,
            child: Container(
              height: 42,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: c.border),
              ),
              child: Icon(icon, color: color, size: 20),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildFeatureGrid(ModeMintColors c, {required bool paymentPaused}) {
    final activeModeName = _activeMode != null
        ? SmartModeController.modes.firstWhere((m) => m.id == _activeMode).name
        : '6 presets';

    final tiles = [
      FeatureGridTile(
        icon: Icons.verified_user_rounded,
        title: 'Payment Shield',
        status: paymentPaused ? 'Pay Safe 5m' : (_paymentAutoHide ? 'Auto-Hide On' : 'Configure'),
        accentColor: c.mint,
        isHighlighted: paymentPaused || _paymentAutoHide,
        onTap: () => _jumpToTab(1),
      ),
      FeatureGridTile(
        icon: Icons.play_disabled_rounded,
        title: 'Short-Video Guard',
        status: _shortsMode == 'off'
            ? 'Tap to set'
            : (_shortsMode == 'block' ? 'Blocked' : '$_shortsToday watched'),
        accentColor: c.violet,
        isHighlighted: _shortsMode != 'off',
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const BlockerScreen()),
        ).then((_) => _refreshDashboard()),
      ),
      FeatureGridTile(
        icon: Icons.shield_rounded,
        title: 'App Blocker',
        status: _blockerEnabled ? '$_blockedAppsCount apps' : 'Scheduled',
        accentColor: c.teal,
        isHighlighted: _blockerEnabled,
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const BlockerScreen()),
        ).then((_) => _refreshDashboard()),
      ),
      FeatureGridTile(
        icon: Icons.auto_awesome_rounded,
        title: 'Smart Modes',
        status: activeModeName,
        accentColor: c.mint,
        isHighlighted: _activeMode != null,
        onTap: _showQuickModesSheet,
      ),
      FeatureGridTile(
        icon: Icons.wallpaper_rounded,
        title: 'Auto Wallpaper',
        status: _wallpaperEnabled ? 'Active' : 'Gallery / Day',
        accentColor: c.violet,
        isHighlighted: _wallpaperEnabled,
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const WallpaperScreen()),
        ).then((_) => _refreshDashboard()),
      ),
      FeatureGridTile(
        icon: Icons.timer_rounded,
        title: 'Focus Tools',
        status: _focusMinutesToday > 0 ? '${_focusMinutesToday}m today' : 'Pomodoro',
        accentColor: c.teal,
        isHighlighted: _focusMinutesToday > 0,
        onTap: () => _jumpToTab(2),
      ),
    ];

    return GridView.count(
      crossAxisCount: 3,
      mainAxisSpacing: 10,
      crossAxisSpacing: 10,
      childAspectRatio: 0.94,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      children: tiles,
    );
  }

  Widget _buildQuickActionsGrid(ModeMintColors c) {
    final definitions = <String, (IconData, String, Color, bool, VoidCallback)>{
      'lock': (
        Icons.lock_outline_rounded,
        'Lock',
        c.mint,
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
        c.teal,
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
        c.warning,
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
        c.teal,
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
        c.danger,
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
        c.mint,
        _isAwake,
        () async {
          await SmartModeController.recordToolUsage('Keep Awake');
          final next = !_isAwake;
          await NativeBridge.setKeepScreenOn(next);
          if (mounted) setState(() => _isAwake = next);
          _refreshDashboard();
        }
      ),
    };

    final visible = _favoriteActions.where((id) => definitions.containsKey(id)).toList();
    if (visible.isEmpty) {
      return EmptyState(
        icon: Icons.grid_view_rounded,
        title: 'No Quick Actions Selected',
        message: 'Tap Customize to add your favorite device controls here.',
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
        mainAxisSpacing: 10,
        crossAxisSpacing: 10,
        childAspectRatio: 1.08,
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

  Future<void> _customizeQuickActions() async {
    final labels = {
      'lock': 'Lock Screen',
      'screenshot': 'Screenshot',
      'torch': 'Flashlight',
      'volume': 'Volume Panel',
      'power': 'Power Menu',
      'awake': 'Keep Screen Awake',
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
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Customize & Reorder Quick Actions',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: c.textPrimary)),
                const SizedBox(height: 4),
                Text('Toggle shortcuts and adjust their grid order.',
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
                            color: idx > 0 ? c.teal : c.textMuted.withValues(alpha: 0.3)),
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
                            color: idx < orderedAll.length - 1 ? c.teal : c.textMuted.withValues(alpha: 0.3)),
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
                    style: FilledButton.styleFrom(backgroundColor: c.mint, foregroundColor: const Color(0xFF041C16)),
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

  Widget _overviewMiniCard({
    required ModeMintColors c,
    required IconData icon,
    required Color color,
    required String value,
    required String label,
    required VoidCallback onTap,
  }) {
    return DashboardCard(
      onTap: onTap,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(height: 10),
          Text(
            value,
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: c.textPrimary,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(height: 2),
          Text(label, style: TextStyle(fontSize: 11.5, color: c.textSecondary), overflow: TextOverflow.ellipsis),
        ],
      ),
    );
  }
}
