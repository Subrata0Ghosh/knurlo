import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import '../config/app_branding.dart';
import '../services/native_bridge.dart';
import '../theme/app_theme.dart';
import '../widgets/app_picker_sheet.dart';
import '../widgets/modemint_components.dart';
import 'permission_centre_screen.dart';

class BlockerScreen extends StatefulWidget {
  final bool embedded;

  const BlockerScreen({super.key, this.embedded = false});

  @override
  State<BlockerScreen> createState() => _BlockerScreenState();
}

class _BlockerScreenState extends State<BlockerScreen> with WidgetsBindingObserver {
  bool _isLoading = true;
  bool _a11yGranted = false;

  // All-App Short-Video Guard state
  String _shortsMode = 'off'; // 'off', 'block', 'limit'
  int _shortsDailyLimit = 10;
  int _shortsCountToday = 0;
  bool _ytShorts = true;
  bool _igReels = true;
  bool _fbReels = true;
  bool _snapSpotlight = false;
  bool _dedicatedShortApps = true;
  List<String> _customShortApps = [];

  // Scheduled App Blocker state
  bool _blockerEnabled = false;
  bool _strictNow = false;
  List<String> _blockedPackages = [];
  List<Map<String, dynamic>> _schedules = [];
  Map<String, Map<String, dynamic>> _installedByPkg = {};
  final Map<String, Uint8List> _iconCache = {};

  // Specific Website Blocker state
  bool _websiteBlockerEnabled = false;
  bool _websiteFollowSchedule = false;
  List<String> _blockedWebsites = [];
  final TextEditingController _siteController = TextEditingController();

  // Strict Focus Lock & Uninstall Protection state
  bool _strictLockActive = false;
  int _strictRemainingSeconds = 0;
  bool _deviceAdminActive = false;
  int _selectedLockMinutes = 60;
  Timer? _lockCountdownTimer;

  static const List<String> _suggestedSites = [
    'instagram.com',
    'x.com',
    'reddit.com',
    'facebook.com',
    'youtube.com/shorts',
  ];

  static const List<(int, String)> _lockDurations = [
    (15, '15m'),
    (30, '30m'),
    (60, '1h'),
    (120, '2h'),
    (240, '4h'),
    (480, '8h'),
    (1440, '24h'),
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadAll();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _loadAll();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _lockCountdownTimer?.cancel();
    _siteController.dispose();
    super.dispose();
  }

  Future<void> _loadAll() async {
    final perms = await NativeBridge.checkPermissions();
    final shorts = await NativeBridge.getShortsConfig();
    final blocker = await NativeBridge.getAppBlockerConfig();
    final website = await NativeBridge.getWebsiteBlockerConfig();
    final strictLock = await NativeBridge.getStrictLockConfig();
    final installed = await NativeBridge.getInstalledApps(includeIcons: false);

    final byPkg = <String, Map<String, dynamic>>{};
    for (final app in installed) {
      final pkg = app['packageName'] as String? ?? '';
      if (pkg.isNotEmpty) {
        byPkg[pkg] = app;
      }
    }

    final blockedList = List<String>.from((blocker['blockedPackages'] as List?) ?? []);
    if (blockedList.isNotEmpty) {
      final missing = blockedList.where((p) => !_iconCache.containsKey(p)).toList();
      if (missing.isNotEmpty) {
        final icons = await NativeBridge.getAppIcons(missing);
        for (final e in icons.entries) {
          try {
            _iconCache[e.key] = base64Decode(e.value);
          } catch (_) {}
        }
      }
    }

    final rawSchedules = (blocker['schedules'] as List?) ?? [];
    final schedules = rawSchedules.map((e) => Map<String, dynamic>.from(e as Map)).toList();

    if (schedules.isEmpty) {
      schedules.add({
        'id': 'default_work',
        'name': 'Focus Hours',
        'startMinutes': 9 * 60,
        'endMinutes': 17 * 60,
        'days': [1, 2, 3, 4, 5],
        'enabled': true,
      });
    }

    if (mounted) {
      setState(() {
        _a11yGranted = perms['accessibility'] ?? false;
        _shortsMode = (shorts['mode'] as String?) ?? 'off';
        _shortsDailyLimit = (shorts['dailyLimit'] as int?) ?? 10;
        _shortsCountToday = (shorts['countToday'] as int?) ?? 0;
        _ytShorts = (shorts['youtubeShorts'] as bool?) ?? true;
        _igReels = (shorts['instagramReels'] as bool?) ?? true;
        _fbReels = (shorts['facebookReels'] as bool?) ?? true;
        _snapSpotlight = (shorts['snapchatSpotlight'] as bool?) ?? false;
        _dedicatedShortApps = (shorts['dedicatedShortApps'] as bool?) ?? true;
        _customShortApps = List<String>.from((shorts['customShortApps'] as List?) ?? []);
        _blockerEnabled = (blocker['enabled'] as bool?) ?? false;
        _strictNow = (blocker['strictNow'] as bool?) ?? false;
        _blockedPackages = List<String>.from((blocker['blockedPackages'] as List?) ?? []);
        _schedules = schedules;
        _websiteBlockerEnabled = (website['enabled'] as bool?) ?? false;
        _websiteFollowSchedule = (website['followSchedule'] as bool?) ?? false;
        _blockedWebsites = List<String>.from((website['blockedWebsites'] as List?) ?? []);
        _strictLockActive = (strictLock['isActive'] as bool?) ?? false;
        _strictRemainingSeconds = (strictLock['remainingSeconds'] as int?) ?? 0;
        _deviceAdminActive = (strictLock['deviceAdminActive'] as bool?) ?? false;
        _installedByPkg = byPkg;
        _isLoading = false;
      });
      _syncLockCountdownTimer();
    }
  }

  void _syncLockCountdownTimer() {
    _lockCountdownTimer?.cancel();
    if (_strictLockActive && _strictRemainingSeconds > 0) {
      _lockCountdownTimer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted) return;
        if (_strictRemainingSeconds > 1) {
          setState(() => _strictRemainingSeconds--);
        } else {
          _lockCountdownTimer?.cancel();
          _loadAll();
        }
      });
    }
  }

  String _formatCountdown(int secs) {
    if (secs <= 0) return '0s';
    final h = secs ~/ 3600;
    final m = (secs % 3600) ~/ 60;
    final s = secs % 60;
    if (h > 0) return m > 0 ? '${h}h ${m}m' : '${h}h';
    if (m > 0) return s > 0 ? '${m}m ${s}s' : '${m}m';
    return '${s}s';
  }

  void _showLockedNotice() {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Strict Focus Lock active (${_formatCountdown(_strictRemainingSeconds)} left). Changes unlock automatically when the period finishes.',
        ),
      ),
    );
  }

  Future<void> _activateStrictLockFlow() async {
    final label = _formatCountdown(_selectedLockMinutes * 60);
    final confirmed = await ConfirmationBottomSheet.show(
      context,
      icon: Icons.lock_clock_rounded,
      title: _strictLockActive ? 'Extend Strict Focus Lock?' : 'Activate Strict Focus Lock ($label)?',
      body: _strictLockActive
          ? 'This will extend your active lock period to at least $label from now. You cannot shorten or turn off Strict Lock early.'
          : 'For the next $label:\n'
              '• Website Blocker, Short-Video Guard, and App Blocker cannot be turned off or weakened.\n'
              '• Disabling Accessibility, Device Admin, or uninstalling ${AppBranding.appName} from Settings/Launcher is blocked until expiry.\n'
              '• Everything unlocks automatically once the timer completes.\n\n'
              'Note: On non-rooted consumer Android, USB adb or Safe Mode cannot be blocked by any standard app.',
      confirmLabel: _strictLockActive ? 'Extend Lock' : 'Lock for $label',
      isDestructive: true,
    );
    if (!confirmed) return;

    final updated = await NativeBridge.activateStrictLock(
      durationMinutes: _selectedLockMinutes,
      blockUninstall: true,
    );
    if (mounted) {
      setState(() {
        _strictLockActive = (updated['isActive'] as bool?) ?? true;
        _strictRemainingSeconds = (updated['remainingSeconds'] as int?) ?? (_selectedLockMinutes * 60);
        _deviceAdminActive = (updated['deviceAdminActive'] as bool?) ?? _deviceAdminActive;
      });
      _syncLockCountdownTimer();
    }
  }

  Future<void> _saveShorts() async {
    await NativeBridge.saveShortsConfig(
      mode: _shortsMode,
      dailyLimit: _shortsDailyLimit,
      youtubeShorts: _ytShorts,
      instagramReels: _igReels,
      facebookReels: _fbReels,
      snapchatSpotlight: _snapSpotlight,
      dedicatedShortApps: _dedicatedShortApps,
      customShortApps: _customShortApps,
    );
  }

  Future<void> _saveBlocker() async {
    await NativeBridge.saveAppBlockerConfig(
      enabled: _blockerEnabled,
      strictNow: _strictNow,
      blockedPackages: _blockedPackages,
      schedules: _schedules,
    );
  }

  Future<void> _saveWebsites() async {
    final normalized = await NativeBridge.saveWebsiteBlockerConfig(
      enabled: _websiteBlockerEnabled,
      followSchedule: _websiteFollowSchedule,
      blockedWebsites: _blockedWebsites,
    );
    if (mounted) {
      setState(() => _blockedWebsites = normalized);
    }
  }

  String _normalizeWebsiteInput(String raw) {
    var s = raw.trim().toLowerCase();
    if (s.isEmpty || s.contains(' ')) return '';
    if (s.startsWith('http://')) s = s.substring(7);
    if (s.startsWith('https://')) s = s.substring(8);
    if (s.startsWith('www.')) s = s.substring(4);
    final hashIdx = s.indexOf('#');
    if (hashIdx >= 0) s = s.substring(0, hashIdx);
    final qIdx = s.indexOf('?');
    if (qIdx >= 0) s = s.substring(0, qIdx);
    while (s.endsWith('/')) {
      s = s.substring(0, s.length - 1);
    }
    if (!s.contains('.') || s.startsWith('.') || s.endsWith('.')) return '';
    return s;
  }

  Future<void> _addWebsite(String raw) async {
    final norm = _normalizeWebsiteInput(raw);
    if (norm.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Enter a valid website domain (e.g. instagram.com)')),
        );
      }
      return;
    }
    if (_blockedWebsites.contains(norm)) {
      _siteController.clear();
      return;
    }
    setState(() {
      _blockedWebsites = [..._blockedWebsites, norm];
      _websiteBlockerEnabled = true;
      _siteController.clear();
    });
    await _saveWebsites();
  }

  String _formatMinutes(int totalMins) {
    final h = (totalMins ~/ 60) % 24;
    final m = totalMins % 60;
    final period = h >= 12 ? 'PM' : 'AM';
    final h12 = h % 12 == 0 ? 12 : h % 12;
    return '${h12.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')} $period';
  }

  String _formatDays(List<dynamic> daysRaw) {
    final days = daysRaw.map((e) => (e as num).toInt()).toSet();
    if (days.length == 7) return 'Every day';
    if (days.length == 5 && !days.contains(6) && !days.contains(7)) return 'Mon – Fri';
    if (days.length == 2 && days.contains(6) && days.contains(7)) return 'Weekends';
    const names = {1: 'Mon', 2: 'Tue', 3: 'Wed', 4: 'Thu', 5: 'Fri', 6: 'Sat', 7: 'Sun'};
    final sorted = days.toList()..sort();
    return sorted.map((d) => names[d] ?? '').join(', ');
  }

  @override
  Widget build(BuildContext context) {
    final c = AppTheme.of(context);
    if (_isLoading) {
      final spinner = Center(child: CircularProgressIndicator(color: c.mint));
      return widget.embedded ? spinner : Scaffold(body: spinner);
    }

    final body = RefreshIndicator(
      onRefresh: _loadAll,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          if (!_a11yGranted) _buildAccessibilityWarning(),
          _buildStrictLockCard(),
          const SizedBox(height: 16),
          _buildShortsGuardCard(),
          const SizedBox(height: 16),
          _buildWebsiteBlockerCard(),
          const SizedBox(height: 16),
          _buildAppBlockerCard(),
        ],
      ),
    );

    if (widget.embedded) return body;

    return Scaffold(
      appBar: ModeMintAppBar(
        title: 'App & Shorts Blocker',
        actions: [
          IconButton(
            icon: Icon(Icons.refresh_rounded, color: c.textSecondary),
            onPressed: _loadAll,
          ),
        ],
      ),
      body: body,
    );
  }

  Widget _buildAccessibilityWarning() {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: PermissionStatusCard(
        title: 'Accessibility Service Needed',
        dependentFeature: 'Short-Video Guard & Scheduled App Blocker',
        reason: 'Grant Accessibility permission so Azovyn can enforce your app schedules, website blocker, and short-video limits in the background.',
        isGranted: false,
        onAction: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const PermissionCentreScreen()),
        ).then((_) => _loadAll()),
      ),
    );
  }

  Widget _buildStrictLockCard() {
    final c = AppTheme.of(context);
    final selectedLabel = _formatCountdown(_selectedLockMinutes * 60);

    return DashboardCard(
      borderColor: (_strictLockActive ? c.danger : c.warning).withValues(alpha: 0.45),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  color: (_strictLockActive ? c.danger : c.warning).withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  _strictLockActive ? Icons.lock_rounded : Icons.lock_clock_rounded,
                  color: _strictLockActive ? c.danger : c.warning,
                  size: 22,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _strictLockActive
                          ? 'Strict Focus Lock Active'
                          : 'Strict Focus Lock & Uninstall Guard',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: c.textPrimary),
                    ),
                    Text(
                      _strictLockActive
                          ? 'Locked • ${_formatCountdown(_strictRemainingSeconds)} left until auto-unlock'
                          : 'Lock blockers, Settings changes & app uninstall for a chosen duration',
                      style: TextStyle(
                        fontSize: 12,
                        color: _strictLockActive ? c.danger : c.textSecondary,
                        fontWeight: _strictLockActive ? FontWeight.w600 : FontWeight.normal,
                      ),
                    ),
                  ],
                ),
              ),
              if (_strictLockActive)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: c.danger.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: c.danger.withValues(alpha: 0.4)),
                  ),
                  child: Text(
                    _formatCountdown(_strictRemainingSeconds),
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: c.danger,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(11),
            decoration: BoxDecoration(
              color: c.surfaceElevated,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: c.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _strictLockActive
                      ? 'While active, you cannot turn off enabled blockers, remove blocked sites/apps, shorten this timer, or uninstall ${AppBranding.appName}. Everything unlocks automatically when time completes.'
                      : 'Once locked, rules cannot be weakened or bypassed and ${AppBranding.appName} uninstall from Settings/Launcher is blocked until the period finishes. You can still add more apps or sites to block.',
                  style: TextStyle(fontSize: 12, color: c.textSecondary, height: 1.35),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Icon(
                      _deviceAdminActive ? Icons.verified_user_rounded : Icons.admin_panel_settings_outlined,
                      size: 16,
                      color: _deviceAdminActive ? c.mint : c.warning,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        _deviceAdminActive
                            ? 'Device Admin Uninstall Protection: Active'
                            : 'Device Admin Uninstall Guard: Optional extra OS lock',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: _deviceAdminActive ? c.mint : c.textPrimary,
                        ),
                      ),
                    ),
                    if (!_deviceAdminActive)
                      TextButton(
                        onPressed: () async {
                          await NativeBridge.requestDeviceAdmin();
                          await _loadAll();
                        },
                        child: Text(
                          'Enable',
                          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: c.teal),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Text(
            _strictLockActive ? 'Extend Lock Duration' : 'Lock Duration',
            style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: c.textSecondary),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: _lockDurations.map((entry) {
              final (mins, label) = entry;
              final selected = _selectedLockMinutes == mins;
              return ChoiceChip(
                label: Text(label),
                selected: selected,
                onSelected: (_) => setState(() => _selectedLockMinutes = mins),
              );
            }).toList(),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: _strictLockActive ? c.surfaceElevated : c.danger,
                foregroundColor: _strictLockActive ? c.textPrimary : Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 13),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
              onPressed: _activateStrictLockFlow,
              icon: Icon(_strictLockActive ? Icons.more_time_rounded : Icons.lock_outline_rounded, size: 19),
              label: Text(
                _strictLockActive ? 'Extend Lock to $selectedLabel' : 'Activate Strict Lock ($selectedLabel)',
                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildShortsGuardCard() {
    final c = AppTheme.of(context);
    final pct = _shortsDailyLimit > 0 ? (_shortsCountToday / _shortsDailyLimit).clamp(0.0, 1.0) : 0.0;
    final limitReached = _shortsMode == 'limit' && _shortsCountToday >= _shortsDailyLimit;
    final ringProgress = _shortsMode == 'off'
        ? 0.0
        : (_shortsMode == 'block' ? 1.0 : pct);
    final ringColors = _shortsMode == 'block' || limitReached
        ? [c.warning, c.danger]
        : [c.mint, c.teal, c.violet];
    final centerPrimary = _shortsMode == 'off'
        ? 'OFF'
        : (_shortsMode == 'block' ? 'BLOCKED' : '$_shortsCountToday / $_shortsDailyLimit');
    final centerSecondary = _shortsMode == 'off'
        ? 'shorts guard'
        : (_shortsMode == 'block' ? 'study-safe' : 'shorts today');

    return DashboardCard(
      borderColor: _shortsMode != 'off'
          ? (limitReached ? c.danger : c.teal).withValues(alpha: 0.45)
          : c.border,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  color: c.violet.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(Icons.play_disabled_rounded, color: c.violet, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Short-Video & Reels Guard',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: c.textPrimary),
                    ),
                    Text(
                      'Block only Shorts/Reels across apps • Keeps YouTube study videos open',
                      style: TextStyle(fontSize: 12, color: c.textSecondary),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (_shortsMode == 'limit')
                IconButton.filledTonal(
                  tooltip: 'Decrease limit',
                  style: IconButton.styleFrom(
                    backgroundColor: c.surfaceElevated,
                    foregroundColor: c.textSecondary,
                  ),
                  onPressed: _shortsDailyLimit > 1
                      ? () async {
                          setState(() => _shortsDailyLimit -= 1);
                          await _saveShorts();
                        }
                      : null,
                  icon: const Icon(Icons.chevron_left_rounded),
                ),
              if (_shortsMode == 'limit') const SizedBox(width: 10),
              GradientRingProgress(
                size: 164,
                progress: ringProgress,
                strokeWidth: 10,
                colors: ringColors,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      centerPrimary,
                      style: TextStyle(
                        fontSize: _shortsMode == 'block' ? 19 : 24,
                        fontWeight: FontWeight.w800,
                        color: limitReached ? c.danger : c.textPrimary,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      centerSecondary,
                      style: TextStyle(fontSize: 11.5, color: c.textSecondary),
                    ),
                  ],
                ),
              ),
              if (_shortsMode == 'limit') const SizedBox(width: 10),
              if (_shortsMode == 'limit')
                IconButton.filledTonal(
                  tooltip: 'Increase limit',
                  style: IconButton.styleFrom(
                    backgroundColor: c.surfaceElevated,
                    foregroundColor: c.textSecondary,
                  ),
                  onPressed: _shortsDailyLimit < 50
                      ? () async {
                          setState(() => _shortsDailyLimit += 1);
                          await _saveShorts();
                        }
                      : null,
                  icon: const Icon(Icons.chevron_right_rounded),
                ),
            ],
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'off', label: Text('Off')),
                ButtonSegment(value: 'block', label: Text('Block All')),
                ButtonSegment(value: 'limit', label: Text('Daily Limit')),
              ],
              selected: {_shortsMode},
              onSelectionChanged: (sel) async {
                final next = sel.first;
                if (_strictLockActive && _shortsMode != 'off' && next == 'off') {
                  _showLockedNotice();
                  return;
                }
                setState(() => _shortsMode = next);
                await _saveShorts();
              },
            ),
          ),
          if (_shortsMode == 'block') ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: c.mint.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: c.mint.withValues(alpha: 0.35)),
              ),
              child: Row(
                children: [
                  Icon(Icons.school_rounded, color: c.mint, size: 18),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Guard Active: Blocks ONLY short-video feeds (Shorts/Reels). Long YouTube study lectures & Instagram DMs stay usable.',
                      style: TextStyle(fontSize: 12, color: c.textPrimary, height: 1.35),
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (_shortsMode == 'limit') ...[
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Today: $_shortsCountToday / $_shortsDailyLimit Shorts',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: limitReached ? c.danger : c.textPrimary,
                  ),
                ),
                InkWell(
                  onTap: () async {
                    await NativeBridge.resetShortsToday();
                    setState(() => _shortsCountToday = 0);
                  },
                  child: Text('Reset today', style: TextStyle(fontSize: 12, color: c.mint, fontWeight: FontWeight.w600)),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('Max Shorts / day:', style: TextStyle(fontSize: 13, color: c.textSecondary)),
                Text('$_shortsDailyLimit videos',
                    style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: c.danger)),
              ],
            ),
            Slider(
              value: _shortsDailyLimit.toDouble().clamp(1, 50),
              min: 1,
              max: 50,
              divisions: 49,
              activeColor: c.danger,
              onChanged: (v) => setState(() => _shortsDailyLimit = v.toInt()),
              onChangeEnd: (_) => _saveShorts(),
            ),
            Wrap(
              spacing: 8,
              children: [3, 5, 10, 15, 25].map((preset) {
                final selected = _shortsDailyLimit == preset;
                return ChoiceChip(
                  label: Text('$preset'),
                  selected: selected,
                  onSelected: (_) async {
                    setState(() => _shortsDailyLimit = preset);
                    await _saveShorts();
                  },
                );
              }).toList(),
            ),
            if (limitReached) ...[
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: c.danger.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: c.danger.withValues(alpha: 0.45)),
                ),
                child: Row(
                  children: [
                    Icon(Icons.shield_rounded, color: c.danger, size: 18),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Guard Active: Daily Short-Video Limit Reached',
                        style: TextStyle(
                          color: c.danger,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
          if (_shortsMode != 'off') ...[
            const SizedBox(height: 16),
            const Divider(),
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('Block Lists',
                    style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: c.textPrimary)),
                TextButton.icon(
                  onPressed: _pickCustomShortApps,
                  icon: Icon(Icons.add_rounded, size: 16, color: c.mint),
                  label: Text('Custom (${_customShortApps.length})',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: c.mint)),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              decoration: BoxDecoration(
                color: c.surfaceElevated,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: c.border),
              ),
              child: Column(
                children: [
                  _shortTargetRow(c, Icons.play_circle_filled_rounded, c.danger, 'YouTube Shorts', _ytShorts, (v) async {
                    if (!v && _strictLockActive) {
                      _showLockedNotice();
                      return;
                    }
                    setState(() => _ytShorts = v);
                    await _saveShorts();
                  }),
                  const Divider(height: 4),
                  _shortTargetRow(c, Icons.camera_alt_rounded, c.violet, 'Instagram Reels', _igReels, (v) async {
                    if (!v && _strictLockActive) {
                      _showLockedNotice();
                      return;
                    }
                    setState(() => _igReels = v);
                    await _saveShorts();
                  }),
                  const Divider(height: 4),
                  _shortTargetRow(c, Icons.smart_display_rounded, c.teal, 'FB Reels', _fbReels, (v) async {
                    if (!v && _strictLockActive) {
                      _showLockedNotice();
                      return;
                    }
                    setState(() => _fbReels = v);
                    await _saveShorts();
                  }),
                  const Divider(height: 4),
                  _shortTargetRow(c, Icons.flash_on_rounded, c.warning, 'Snapchat Spotlight', _snapSpotlight, (v) async {
                    if (!v && _strictLockActive) {
                      _showLockedNotice();
                      return;
                    }
                    setState(() => _snapSpotlight = v);
                    await _saveShorts();
                  }),
                  const Divider(height: 4),
                  _shortTargetRow(c, Icons.music_video_rounded, c.mint, 'TikTok / Moj / Josh', _dedicatedShortApps, (v) async {
                    if (!v && _strictLockActive) {
                      _showLockedNotice();
                      return;
                    }
                    setState(() => _dedicatedShortApps = v);
                    await _saveShorts();
                  }),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildWebsiteBlockerCard() {
    final c = AppTheme.of(context);
    final availableSuggestions =
        _suggestedSites.where((s) => !_blockedWebsites.contains(s)).toList();

    return DashboardCard(
      borderColor: _websiteBlockerEnabled ? c.teal.withValues(alpha: 0.45) : c.border,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  color: c.teal.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(Icons.public_off_rounded, color: c.teal, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Website Blocker',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: c.textPrimary),
                    ),
                    Text(
                      'Block only specific websites in mobile browsers',
                      style: TextStyle(fontSize: 12, color: c.textSecondary),
                    ),
                  ],
                ),
              ),
              Switch(
                value: _websiteBlockerEnabled,
                onChanged: (v) async {
                  if (!v && _strictLockActive) {
                    _showLockedNotice();
                    return;
                  }
                  setState(() => _websiteBlockerEnabled = v);
                  await _saveWebsites();
                },
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _siteController,
                  keyboardType: TextInputType.url,
                  textInputAction: TextInputAction.done,
                  style: TextStyle(color: c.textPrimary, fontSize: 13.5),
                  decoration: InputDecoration(
                    hintText: 'e.g. instagram.com, x.com',
                    hintStyle: TextStyle(color: c.textMuted, fontSize: 13),
                    prefixIcon: Icon(Icons.language_rounded, size: 18, color: c.teal),
                    isDense: true,
                    filled: true,
                    fillColor: c.surfaceElevated,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: c.border),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: c.border),
                    ),
                  ),
                  onSubmitted: _addWebsite,
                ),
              ),
              const SizedBox(width: 8),
              FilledButton.tonal(
                style: FilledButton.styleFrom(
                  backgroundColor: c.teal.withValues(alpha: 0.16),
                  foregroundColor: c.teal,
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: () => _addWebsite(_siteController.text),
                child: const Text('Add', style: TextStyle(fontWeight: FontWeight.w700)),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: c.surfaceElevated,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              children: [
                Icon(Icons.schedule_rounded, color: c.mint, size: 18),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Follow App Blocker time schedules (off = block 24/7)',
                    style: TextStyle(fontSize: 12, color: c.textPrimary, fontWeight: FontWeight.w500),
                  ),
                ),
                Switch(
                  value: _websiteFollowSchedule,
                  onChanged: (v) async {
                    if (_strictLockActive) {
                      _showLockedNotice();
                      return;
                    }
                    setState(() => _websiteFollowSchedule = v);
                    await _saveWebsites();
                  },
                ),
              ],
            ),
          ),
          if (availableSuggestions.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(
              'Quick Add Specific Sites',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: c.textSecondary),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: availableSuggestions.map((site) {
                return ActionChip(
                  avatar: Icon(Icons.add_rounded, size: 15, color: c.teal),
                  label: Text(site, style: TextStyle(fontSize: 11.5, color: c.textPrimary)),
                  backgroundColor: c.surfaceElevated,
                  side: BorderSide(color: c.border),
                  onPressed: () => _addWebsite(site),
                );
              }).toList(),
            ),
          ],
          const SizedBox(height: 12),
          Text(
            'Blocked Websites (${_blockedWebsites.length})',
            style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: c.textPrimary),
          ),
          const SizedBox(height: 8),
          if (_blockedWebsites.isEmpty)
            const EmptyState(
              icon: Icons.public_outlined,
              title: 'No Websites Blocked',
              message: 'Add specific domains above (e.g. instagram.com). Other browsing remains open.',
            )
          else
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: _blockedWebsites.map((site) {
                return Chip(
                  backgroundColor: c.surfaceElevated,
                  side: BorderSide(color: _websiteBlockerEnabled ? c.teal.withValues(alpha: 0.45) : c.border),
                  avatar: Icon(Icons.block_rounded, size: 16, color: c.danger),
                  label: Text(site, style: TextStyle(fontSize: 12, color: c.textPrimary)),
                  deleteIcon: Icon(Icons.close_rounded, size: 15, color: c.textSecondary),
                  onDeleted: () async {
                    if (_strictLockActive) {
                      _showLockedNotice();
                      return;
                    }
                    setState(() => _blockedWebsites.remove(site));
                    await _saveWebsites();
                  },
                );
              }).toList(),
            ),
        ],
      ),
    );
  }

  Widget _buildAppBlockerCard() {
    final c = AppTheme.of(context);
    final todayWeekday = DateTime.now().weekday;
    final scheduledDays = _schedules
        .where((s) => (s['enabled'] as bool?) ?? true)
        .expand((s) => ((s['days'] as List?) ?? const [1, 2, 3, 4, 5, 6, 7]).map((d) => (d as num).toInt()))
        .toSet();
    const dayLetters = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];

    return DashboardCard(
      borderColor: _blockerEnabled ? c.mint.withValues(alpha: 0.45) : c.border,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  color: c.mint.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(Icons.app_blocking_rounded, color: c.mint, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Scheduled App Blocker',
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: c.textPrimary)),
                    Text('Restrict selected apps during set time periods',
                        style: TextStyle(fontSize: 12, color: c.textSecondary)),
                  ],
                ),
              ),
              Switch(
                value: _blockerEnabled,
                onChanged: (v) async {
                  if (!v && _strictLockActive) {
                    _showLockedNotice();
                    return;
                  }
                  setState(() => _blockerEnabled = v);
                  await _saveBlocker();
                },
              ),
            ],
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
            decoration: BoxDecoration(
              color: c.surfaceElevated,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: c.border),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: List.generate(7, (i) {
                final dayNum = i + 1;
                final isToday = dayNum == todayWeekday;
                final hasSchedule = scheduledDays.contains(dayNum) && _blockerEnabled;
                return Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: isToday
                        ? LinearGradient(colors: [c.mint, c.teal])
                        : null,
                    color: isToday
                        ? null
                        : (hasSchedule ? c.teal.withValues(alpha: 0.16) : Colors.transparent),
                    border: Border.all(
                      color: isToday
                          ? c.mint
                          : (hasSchedule ? c.teal.withValues(alpha: 0.4) : c.border),
                    ),
                  ),
                  child: Center(
                    child: Text(
                      dayLetters[i],
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: isToday
                            ? const Color(0xFF062018)
                            : (hasSchedule ? c.teal : c.textSecondary),
                      ),
                    ),
                  ),
                );
              }),
            ),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(color: c.surfaceElevated, borderRadius: BorderRadius.circular(14)),
            child: Row(
              children: [
                Icon(Icons.lock_clock_rounded, color: c.warning, size: 18),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Block selected apps right now (ignore schedule)',
                    style: TextStyle(fontSize: 12.5, color: c.textPrimary, fontWeight: FontWeight.w500),
                  ),
                ),
                Switch(
                  value: _strictNow,
                  onChanged: (v) async {
                    if (!v && _strictLockActive) {
                      _showLockedNotice();
                      return;
                    }
                    setState(() {
                      _strictNow = v;
                      if (v) _blockerEnabled = true;
                    });
                    await _saveBlocker();
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Restricted Apps (${_blockedPackages.length})',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: c.textPrimary)),
              FilledButton.tonalIcon(
                style: FilledButton.styleFrom(
                  backgroundColor: c.mint.withValues(alpha: 0.16),
                  foregroundColor: c.mint,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                ),
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('Select Apps', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
                onPressed: _pickBlockedApps,
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (_blockedPackages.isEmpty)
            EmptyState(
              icon: Icons.apps_outage_rounded,
              title: 'No Apps Restricted',
              message: 'Tap "Select Apps" to pick Instagram, YouTube, X, or any app from your phone.',
              actionLabel: 'Select Apps',
              onAction: _pickBlockedApps,
            )
          else
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: _blockedPackages.map((pkg) {
                final info = _installedByPkg[pkg];
                final label = (info?['appName'] as String?) ?? pkg.split('.').last;
                final bytes = _iconCache[pkg];
                return Chip(
                  backgroundColor: c.surfaceElevated,
                  side: BorderSide(color: c.border),
                  avatar: bytes != null
                      ? ClipRRect(
                          borderRadius: BorderRadius.circular(6),
                          child: Image.memory(bytes, width: 20, height: 20, fit: BoxFit.cover),
                        )
                      : Icon(Icons.apps_rounded, size: 16, color: c.textSecondary),
                  label: Text(label, style: TextStyle(fontSize: 12, color: c.textPrimary)),
                  deleteIcon: Icon(Icons.close_rounded, size: 15, color: c.textSecondary),
                  onDeleted: () async {
                    if (_strictLockActive) {
                      _showLockedNotice();
                      return;
                    }
                    setState(() => _blockedPackages.remove(pkg));
                    await _saveBlocker();
                  },
                );
              }).toList(),
            ),
          const SizedBox(height: 20),
          const Divider(),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Blocked Time Periods',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: c.textPrimary)),
              TextButton.icon(
                onPressed: () => _openScheduleEditor(),
                icon: Icon(Icons.schedule_rounded, size: 17, color: c.mint),
                label: Text('+ Add Period', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: c.mint)),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ..._schedules.asMap().entries.map((entry) {
            final idx = entry.key;
            final s = entry.value;
            final start = (s['startMinutes'] as num?)?.toInt() ?? 540;
            final end = (s['endMinutes'] as num?)?.toInt() ?? 1020;
            final enabled = (s['enabled'] as bool?) ?? true;
            final days = (s['days'] as List?) ?? [1, 2, 3, 4, 5, 6, 7];

            return Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: c.surfaceElevated,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: enabled ? c.mint.withValues(alpha: 0.35) : c.border),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: InkWell(
                      onTap: () => _openScheduleEditor(editIndex: idx, existing: s),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text((s['name'] as String?) ?? 'Focus Block',
                              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: c.textPrimary)),
                          const SizedBox(height: 2),
                          Text('${_formatMinutes(start)} – ${_formatMinutes(end)} • ${_formatDays(days)}',
                              style: TextStyle(fontSize: 12, color: c.textSecondary)),
                        ],
                      ),
                    ),
                  ),
                  Switch(
                    value: enabled,
                    onChanged: (v) async {
                      if (!v && _strictLockActive) {
                        _showLockedNotice();
                        return;
                      }
                      setState(() => _schedules[idx]['enabled'] = v);
                      await _saveBlocker();
                    },
                  ),
                  if (_schedules.length > 1)
                    IconButton(
                      icon: Icon(Icons.delete_outline_rounded, size: 19, color: c.textMuted),
                      onPressed: () async {
                        if (_strictLockActive) {
                          _showLockedNotice();
                          return;
                        }
                        setState(() => _schedules.removeAt(idx));
                        await _saveBlocker();
                      },
                    ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }

  Future<void> _pickBlockedApps() async {
    final result = await AppPickerSheet.show(
      context,
      title: 'Select Apps to Restrict',
      subtitle: 'Social & distracting apps appear first',
      initialSelected: _blockedPackages.toSet(),
      defaultFilter: 'social',
    );
    if (result != null) {
      setState(() {
        _blockedPackages = result.toList();
        if (_blockedPackages.isNotEmpty) _blockerEnabled = true;
      });
      await _saveBlocker();
    }
  }

  Future<void> _openScheduleEditor({int? editIndex, Map<String, dynamic>? existing}) async {
    final c = AppTheme.of(context);
    final nameCtrl = TextEditingController(text: (existing?['name'] as String?) ?? 'Social Detox');
    int startMins = (existing?['startMinutes'] as num?)?.toInt() ?? 9 * 60;
    int endMins = (existing?['endMinutes'] as num?)?.toInt() ?? 17 * 60;
    final days = Set<int>.from(
      ((existing?['days'] as List?) ?? [1, 2, 3, 4, 5, 6, 7]).map((e) => (e as num).toInt()),
    );

    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: c.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) => Padding(
          padding: EdgeInsets.fromLTRB(20, 20, 20, MediaQuery.of(ctx).viewInsets.bottom + 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(editIndex == null ? 'Add Blocked Time Period' : 'Edit Time Period',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: c.textPrimary)),
              const SizedBox(height: 14),
              TextField(
                controller: nameCtrl,
                style: TextStyle(color: c.textPrimary),
                decoration: InputDecoration(
                  labelText: 'Schedule Label',
                  labelStyle: TextStyle(color: c.textSecondary),
                  filled: true,
                  fillColor: c.surfaceElevated,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: _timePickerTile(
                      c: c,
                      label: 'Start Time',
                      timeStr: _formatMinutes(startMins),
                      onTap: () async {
                        final picked = await showTimePicker(
                          context: ctx,
                          initialTime: TimeOfDay(hour: startMins ~/ 60, minute: startMins % 60),
                        );
                        if (picked != null) setModal(() => startMins = picked.hour * 60 + picked.minute);
                      },
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _timePickerTile(
                      c: c,
                      label: 'End Time',
                      timeStr: _formatMinutes(endMins),
                      onTap: () async {
                        final picked = await showTimePicker(
                          context: ctx,
                          initialTime: TimeOfDay(hour: endMins ~/ 60, minute: endMins % 60),
                        );
                        if (picked != null) setModal(() => endMins = picked.hour * 60 + picked.minute);
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Text('Active Days', style: TextStyle(fontSize: 13, color: c.textSecondary)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                children: const [
                  MapEntry(1, 'M'),
                  MapEntry(2, 'T'),
                  MapEntry(3, 'W'),
                  MapEntry(4, 'T'),
                  MapEntry(5, 'F'),
                  MapEntry(6, 'S'),
                  MapEntry(7, 'S'),
                ].map((entry) {
                  final active = days.contains(entry.key);
                  return GestureDetector(
                    onTap: () {
                      setModal(() {
                        if (active && days.length > 1) {
                          days.remove(entry.key);
                        } else {
                          days.add(entry.key);
                        }
                      });
                    },
                    child: Container(
                      width: 38,
                      height: 38,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: active ? c.mint.withValues(alpha: 0.2) : c.surfaceElevated,
                        shape: BoxShape.circle,
                        border: Border.all(color: active ? c.mint : c.border),
                      ),
                      child: Text(
                        entry.value,
                        style: TextStyle(fontWeight: FontWeight.w700, color: active ? c.mint : c.textSecondary),
                      ),
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: c.mint,
                    foregroundColor: const Color(0xFF062018),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                  onPressed: () => Navigator.pop(ctx, true),
                  child: const Text('Save Schedule', style: TextStyle(fontWeight: FontWeight.w700)),
                ),
              ),
            ],
          ),
        ),
      ),
    );

    if (saved == true) {
      final entry = <String, dynamic>{
        'id': existing?['id'] ?? DateTime.now().millisecondsSinceEpoch.toString(),
        'name': nameCtrl.text.trim().isEmpty ? 'Focus Block' : nameCtrl.text.trim(),
        'startMinutes': startMins,
        'endMinutes': endMins,
        'days': days.toList()..sort(),
        'enabled': true,
      };
      setState(() {
        if (editIndex != null) {
          _schedules[editIndex] = entry;
        } else {
          _schedules.add(entry);
        }
        _blockerEnabled = true;
      });
      await _saveBlocker();
    }
  }

  Widget _shortTargetRow(
    ModeMintColors c,
    IconData icon,
    Color iconColor,
    String label,
    bool active,
    ValueChanged<bool> onChanged,
  ) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              color: iconColor.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, size: 16, color: iconColor),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: c.textPrimary,
              ),
            ),
          ),
          Switch(value: active, onChanged: onChanged),
        ],
      ),
    );
  }

  Future<void> _pickCustomShortApps() async {
    final res = await AppPickerSheet.show(
      context,
      title: 'Add Short-Video Apps',
      subtitle: 'Selected apps will count under your Short-Video Guard',
      initialSelected: _customShortApps.toSet(),
      defaultFilter: 'social',
    );
    if (res != null) {
      setState(() => _customShortApps = res.toList());
      await _saveShorts();
    }
  }

  Widget _timePickerTile({
    required ModeMintColors c,
    required String label,
    required String timeStr,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: c.surfaceElevated,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: c.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: TextStyle(fontSize: 11, color: c.textSecondary)),
            const SizedBox(height: 4),
            Text(timeStr, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: c.textPrimary)),
          ],
        ),
      ),
    );
  }
}
