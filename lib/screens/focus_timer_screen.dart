import 'dart:async';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../services/native_bridge.dart';
import '../theme/app_theme.dart';
import '../widgets/modemint_components.dart';
import 'blocker_screen.dart';
import 'permission_centre_screen.dart';
import 'settings_screen.dart';

class FocusTimerScreen extends StatefulWidget {
  final ThemeController? themeController;

  const FocusTimerScreen({super.key, this.themeController});

  @override
  State<FocusTimerScreen> createState() => _FocusTimerScreenState();
}

class _FocusTimerScreenState extends State<FocusTimerScreen> with TickerProviderStateMixin {
  int _subTab = 0; // 0 = Timer, 1 = Blocking, 2 = Wellbeing

  int _totalSeconds = 25 * 60;
  int _secondsRemaining = 25 * 60;
  bool _isRunning = false;
  Timer? _timer;

  String _currentTag = 'Deep Work';
  int _completedSessions = 0;
  int _totalFocusMinutesToday = 0;
  final int _dailyGoalMinutes = 120;
  bool _keepScreenAwake = true;

  // Wellbeing state
  bool _hasUsagePermission = false;
  bool _loadingUsage = true;
  int _unlockCount = 0;
  List<Map<String, dynamic>> _topApps = [];
  List<Map<String, dynamic>> _weeklyStats = [];
  int _totalScreenTimeMinutes = 0;

  final List<String> _tags = ['Deep Work', 'Study', 'Reading', 'Coding', 'Creative'];
  final List<Map<String, dynamic>> _presets = [
    {'label': 'Pomodoro', 'minutes': 25},
    {'label': 'Deep', 'minutes': 50},
    {'label': 'Sprint', 'minutes': 15},
    {'label': 'Quick', 'minutes': 10},
  ];

  late AnimationController _pulseController;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(vsync: this, duration: const Duration(seconds: 4))
      ..repeat(reverse: true);
    _loadFocusStats();
    _loadUsageStats();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _pulseController.dispose();
    NativeBridge.setKeepScreenOn(false);
    super.dispose();
  }

  String _todayKey() {
    final now = DateTime.now();
    return '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
  }

  Future<void> _loadFocusStats() async {
    final prefs = await SharedPreferences.getInstance();
    final today = _todayKey();
    if (prefs.getString('focus_stats_date') != today) {
      await prefs.setString('focus_stats_date', today);
      await prefs.setInt('focus_sessions_today', 0);
      await prefs.setInt('focus_minutes_today', 0);
    }
    if (mounted) {
      setState(() {
        _completedSessions = prefs.getInt('focus_sessions_today') ?? 0;
        _totalFocusMinutesToday = prefs.getInt('focus_minutes_today') ?? 0;
      });
    }
  }

  Future<void> _persistFocusStats() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('focus_stats_date', _todayKey());
    await prefs.setInt('focus_sessions_today', _completedSessions);
    await prefs.setInt('focus_minutes_today', _totalFocusMinutesToday);
  }

  Future<void> _loadUsageStats() async {
    if (mounted) setState(() => _loadingUsage = true);
    final perms = await NativeBridge.checkPermissions();
    final hasUsage = perms['usageStats'] ?? false;

    if (hasUsage) {
      final stats = await NativeBridge.getTodayUsageStats();
      final weekly = await NativeBridge.getWeeklyUsageStats();
      final unlocks = await NativeBridge.getDeviceUnlockCount();
      final total = stats.fold<int>(0, (sum, item) => sum + ((item['minutes'] as int?) ?? 0));
      if (mounted) {
        setState(() {
          _hasUsagePermission = true;
          _topApps = stats;
          _weeklyStats = weekly;
          _unlockCount = unlocks;
          _totalScreenTimeMinutes = total;
          _loadingUsage = false;
        });
      }
    } else if (mounted) {
      setState(() {
        _hasUsagePermission = false;
        _loadingUsage = false;
      });
    }
  }

  void _startTimer() {
    _timer?.cancel();
    setState(() => _isRunning = true);
    if (_keepScreenAwake) NativeBridge.setKeepScreenOn(true);

    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (_secondsRemaining > 0) {
        setState(() => _secondsRemaining--);
      } else {
        _timer?.cancel();
        _onSessionComplete();
      }
    });
  }

  void _pauseTimer() {
    _timer?.cancel();
    setState(() => _isRunning = false);
    NativeBridge.setKeepScreenOn(false);
  }

  void _resetTimer([int? minutes]) {
    _timer?.cancel();
    final mins = minutes ?? (_totalSeconds ~/ 60);
    setState(() {
      _totalSeconds = mins * 60;
      _secondsRemaining = _totalSeconds;
      _isRunning = false;
    });
    NativeBridge.setKeepScreenOn(false);
  }

  Future<void> _onSessionComplete() async {
    final mins = _totalSeconds ~/ 60;
    setState(() {
      _isRunning = false;
      _completedSessions++;
      _totalFocusMinutesToday += mins;
      _secondsRemaining = _totalSeconds;
    });
    NativeBridge.setKeepScreenOn(false);
    await _persistFocusStats();

    if (!mounted) return;
    final c = AppTheme.of(context);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: c.surface,
        title: Row(
          children: [
            Icon(Icons.stars_rounded, color: c.mint, size: 26),
            const SizedBox(width: 10),
            const Text('Session Complete'),
          ],
        ),
        content: Text('Completed $mins minutes of $_currentTag.'),
        actions: [
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: c.mint, foregroundColor: const Color(0xFF062018)),
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Done'),
          ),
        ],
      ),
    );
  }

  String _formatTime(int totalSecs) {
    final m = (totalSecs ~/ 60).toString().padLeft(2, '0');
    final s = (totalSecs % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  String _formatDuration(int totalMinutes) {
    final hours = totalMinutes ~/ 60;
    final mins = totalMinutes % 60;
    return hours > 0 ? '${hours}h ${mins}m' : '${mins}m';
  }

  @override
  Widget build(BuildContext context) {
    final c = AppTheme.of(context);
    return Scaffold(
      appBar: ModeMintAppBar(
        title: 'Focus',
        subtitle: 'Timer, app blocking & digital wellbeing',
        actions: [
          if (_subTab == 0)
            IconButton(
              icon: Icon(Icons.self_improvement_rounded, color: c.mint),
              tooltip: 'Box Breathing',
              onPressed: _showGuidedBreathingModal,
            ),
          if (_subTab == 2)
            IconButton(
              icon: Icon(Icons.refresh_rounded, color: c.textSecondary),
              onPressed: _loadUsageStats,
            ),
          if (widget.themeController != null)
            IconButton(
              tooltip: 'Settings',
              icon: Icon(Icons.settings_outlined, color: c.textSecondary),
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => SettingsScreen(themeController: widget.themeController!)),
              ),
            ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: SizedBox(
              width: double.infinity,
              child: SegmentedButton<int>(
                segments: const [
                  ButtonSegment(value: 0, icon: Icon(Icons.timer_outlined, size: 16), label: Text('Timer')),
                  ButtonSegment(value: 1, icon: Icon(Icons.shield_outlined, size: 16), label: Text('Blocking')),
                  ButtonSegment(value: 2, icon: Icon(Icons.insights_outlined, size: 16), label: Text('Wellbeing')),
                ],
                selected: {_subTab},
                onSelectionChanged: (sel) {
                  setState(() => _subTab = sel.first);
                  if (sel.first == 2) _loadUsageStats();
                },
              ),
            ),
          ),
          Expanded(
            child: switch (_subTab) {
              0 => _buildTimerView(c),
              1 => const BlockerScreen(embedded: true),
              _ => _buildWellbeingView(c),
            },
          ),
        ],
      ),
    );
  }

  void _cyclePreset(int delta) {
    if (_isRunning || _presets.isEmpty) return;
    final currentMins = _totalSeconds ~/ 60;
    final idx = _presets.indexWhere((p) => p['minutes'] == currentMins);
    final baseIdx = idx >= 0 ? idx : 0;
    final nextIdx = (baseIdx + delta + _presets.length) % _presets.length;
    _resetTimer(_presets[nextIdx]['minutes'] as int);
  }

  Widget _buildTimerView(ModeMintColors c) {
    final progress = _totalSeconds > 0 ? (_totalSeconds - _secondsRemaining) / _totalSeconds : 0.0;
    final goalPercent = (_totalFocusMinutesToday / _dailyGoalMinutes).clamp(0.0, 1.0);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 30),
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            InkWell(
              onTap: _showTagPicker,
              borderRadius: BorderRadius.circular(12),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: c.mint.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: c.mint.withValues(alpha: 0.35)),
                ),
                child: Row(
                  children: [
                    Text(_currentTag, style: TextStyle(color: c.mint, fontSize: 13, fontWeight: FontWeight.w700)),
                    const SizedBox(width: 4),
                    Icon(Icons.keyboard_arrow_down_rounded, color: c.mint, size: 18),
                  ],
                ),
              ),
            ),
            FilterChip(
              label: const Text('Keep Awake', style: TextStyle(fontSize: 12)),
              selected: _keepScreenAwake,
              selectedColor: c.teal.withValues(alpha: 0.18),
              onSelected: (v) {
                setState(() => _keepScreenAwake = v);
                if (_isRunning) NativeBridge.setKeepScreenOn(v);
              },
            ),
          ],
        ),
        const SizedBox(height: 18),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            IconButton.filledTonal(
              tooltip: 'Previous preset',
              style: IconButton.styleFrom(
                backgroundColor: c.surfaceElevated,
                foregroundColor: c.textSecondary,
              ),
              onPressed: _isRunning ? null : () => _cyclePreset(-1),
              icon: const Icon(Icons.chevron_left_rounded),
            ),
            const SizedBox(width: 10),
            AnimatedBuilder(
              animation: _pulseController,
              builder: (_, _) {
                final scale = _isRunning ? (1.0 + _pulseController.value * 0.025) : 1.0;
                return Transform.scale(
                  scale: scale,
                  child: GradientRingProgress(
                    size: 214,
                    progress: progress.clamp(0.0, 1.0),
                    strokeWidth: 11,
                    colors: [c.mint, c.teal, c.violet],
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          _isRunning ? Icons.pause_circle_outline_rounded : Icons.spa_rounded,
                          size: 20,
                          color: _isRunning ? c.mint : c.teal,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          _formatTime(_secondsRemaining),
                          style: TextStyle(
                            fontSize: 40,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -1,
                            fontFeatures: const [FontFeature.tabularFigures()],
                            color: c.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          _isRunning ? 'focus active' : 'min',
                          style: TextStyle(fontSize: 12, color: c.textSecondary),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
            const SizedBox(width: 10),
            IconButton.filledTonal(
              tooltip: 'Next preset',
              style: IconButton.styleFrom(
                backgroundColor: c.surfaceElevated,
                foregroundColor: c.textSecondary,
              ),
              onPressed: _isRunning ? null : () => _cyclePreset(1),
              icon: const Icon(Icons.chevron_right_rounded),
            ),
          ],
        ),
        const SizedBox(height: 20),
        Row(
          children: [
            IconButton.filledTonal(
              tooltip: 'Reset timer',
              style: IconButton.styleFrom(
                backgroundColor: c.surfaceElevated,
                foregroundColor: c.textSecondary,
                padding: const EdgeInsets.all(14),
              ),
              icon: const Icon(Icons.refresh_rounded, size: 22),
              onPressed: () => _resetTimer(),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: GradientPillButton(
                label: _isRunning ? 'Pause Focus' : 'Start Focus',
                icon: _isRunning ? Icons.pause_rounded : Icons.play_arrow_rounded,
                colors: _isRunning ? [c.teal, c.violet] : [c.mint, c.teal, c.violet],
                onPressed: _isRunning ? _pauseTimer : _startTimer,
              ),
            ),
            const SizedBox(width: 10),
            IconButton.filledTonal(
              tooltip: 'Custom duration',
              style: IconButton.styleFrom(
                backgroundColor: c.surfaceElevated,
                foregroundColor: c.textSecondary,
                padding: const EdgeInsets.all(14),
              ),
              icon: const Icon(Icons.tune_rounded, size: 22),
              onPressed: _showCustomDurationDialog,
            ),
          ],
        ),
        const SizedBox(height: 22),
        Row(
          children: _presets.map((preset) {
            final mins = preset['minutes'] as int;
            final isSelected = (_totalSeconds ~/ 60) == mins;
            return Expanded(
              child: GestureDetector(
                onTap: () => _resetTimer(mins),
                child: Container(
                  margin: const EdgeInsets.symmetric(horizontal: 4),
                  padding: const EdgeInsets.symmetric(vertical: 11),
                  decoration: BoxDecoration(
                    color: isSelected ? c.mint.withValues(alpha: 0.14) : c.surface,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: isSelected ? c.mint : c.border),
                  ),
                  child: Column(
                    children: [
                      Text(
                        '${mins}m',
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                          color: isSelected ? c.mint : c.textPrimary,
                        ),
                      ),
                      Text(preset['label'] as String, style: TextStyle(fontSize: 11, color: c.textSecondary)),
                    ],
                  ),
                ),
              ),
            );
          }).toList(),
        ),
        const SizedBox(height: 18),
        DashboardCard(
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Today: $_totalFocusMinutesToday / $_dailyGoalMinutes min',
                      style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5, color: c.textPrimary)),
                  Text('$_completedSessions sessions',
                      style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12.5, color: c.mint)),
                ],
              ),
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(
                  value: goalPercent,
                  minHeight: 7,
                  backgroundColor: c.surfaceElevated,
                  color: c.mint,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildWellbeingView(ModeMintColors c) {
    if (_loadingUsage) {
      return Center(child: CircularProgressIndicator(color: c.mint));
    }

    final weeklyMax = _weeklyStats.fold<int>(
      60,
      (mx, d) => ((d['minutes'] as int?) ?? 0) > mx ? (d['minutes'] as int) : mx,
    );

    return RefreshIndicator(
      onRefresh: _loadUsageStats,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 30),
        children: [
          if (!_hasUsagePermission) ...[
            PermissionStatusCard(
              title: 'Usage Access Needed',
              dependentFeature: 'Daily Screen Time, Unlocks & Weekly Report',
              reason: 'Grant Usage Access in Android settings so ModeMint can show your app screen time and 7-day insights.',
              isGranted: false,
              onAction: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const PermissionCentreScreen()),
              ).then((_) => _loadUsageStats()),
            ),
            const SizedBox(height: 16),
          ],
          Row(
            children: [
              Expanded(
                child: DashboardCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(Icons.timer_outlined, color: c.mint, size: 22),
                      const SizedBox(height: 10),
                      Text(_formatDuration(_totalScreenTimeMinutes),
                          style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: c.textPrimary)),
                      const SizedBox(height: 2),
                      Text('Screen Time Today', style: TextStyle(fontSize: 12, color: c.textSecondary)),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: DashboardCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(Icons.lock_open_rounded, color: c.teal, size: 22),
                      const SizedBox(height: 10),
                      Text('$_unlockCount',
                          style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: c.textPrimary)),
                      const SizedBox(height: 2),
                      Text('Unlocks Today', style: TextStyle(fontSize: 12, color: c.textSecondary)),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // Weekly Usage Insights
          const SectionHeader(title: 'Weekly Usage Insights'),
          const SizedBox(height: 10),
          DashboardCard(
            child: _weeklyStats.isEmpty
                ? EmptyState(
                    icon: Icons.bar_chart_rounded,
                    title: 'No Weekly Data Yet',
                    message: 'Grant Usage Access to view your 7-day screen-time trend.',
                    actionLabel: 'Open Permission Centre',
                    onAction: () => Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const PermissionCentreScreen()),
                    ).then((_) => _loadUsageStats()),
                  )
                : SizedBox(
                    height: 140,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      mainAxisAlignment: MainAxisAlignment.spaceAround,
                      children: _weeklyStats.map((day) {
                        final mins = (day['minutes'] as int?) ?? 0;
                        final isToday = day['isToday'] == true;
                        final ratio = (mins / weeklyMax).clamp(0.08, 1.0);
                        return Column(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            Text(
                              mins >= 60 ? '${mins ~/ 60}h' : '${mins}m',
                              style: TextStyle(fontSize: 10, color: isToday ? c.mint : c.textSecondary),
                            ),
                            const SizedBox(height: 6),
                            Container(
                              width: 22,
                              height: 82 * ratio,
                              decoration: BoxDecoration(
                                color: isToday ? c.mint : c.teal.withValues(alpha: 0.45),
                                borderRadius: BorderRadius.circular(6),
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              (day['dayShort'] as String?) ?? '',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: isToday ? FontWeight.w800 : FontWeight.w500,
                                color: isToday ? c.mint : c.textSecondary,
                              ),
                            ),
                          ],
                        );
                      }).toList(),
                    ),
                  ),
          ),
          const SizedBox(height: 16),

          const SectionHeader(title: 'Top Apps Today'),
          const SizedBox(height: 10),
          DashboardCard(
            child: _topApps.isEmpty
                ? const EmptyState(
                    icon: Icons.apps_outlined,
                    title: 'No Usage Recorded',
                    message: 'App usage statistics will appear once Usage Access is enabled.',
                  )
                : Column(
                    children: _topApps.map((app) {
                      final mins = (app['minutes'] as int?) ?? 0;
                      final maxMins = ((_topApps.first['minutes'] as int?) ?? 1).clamp(1, 99999);
                      final pct = (mins / maxMins).clamp(0.05, 1.0);
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Expanded(
                                  child: Text(
                                    (app['appName'] as String?) ?? 'App',
                                    style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: c.textPrimary),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                Text(_formatDuration(mins),
                                    style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: c.mint)),
                              ],
                            ),
                            const SizedBox(height: 6),
                            LinearProgressIndicator(
                              value: pct,
                              minHeight: 6,
                              backgroundColor: c.surfaceElevated,
                              color: c.mint,
                              borderRadius: BorderRadius.circular(3),
                            ),
                          ],
                        ),
                      );
                    }).toList(),
                  ),
          ),
        ],
      ),
    );
  }

  void _showTagPicker() {
    final c = AppTheme.of(context);
    showModalBottomSheet(
      context: context,
      backgroundColor: c.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: _tags
              .map((tag) => ListTile(
                    title: Text(tag, style: TextStyle(color: c.textPrimary, fontWeight: FontWeight.w600)),
                    trailing: _currentTag == tag ? Icon(Icons.check_rounded, color: c.mint) : null,
                    onTap: () {
                      setState(() => _currentTag = tag);
                      Navigator.pop(ctx);
                    },
                  ))
              .toList(),
        ),
      ),
    );
  }

  void _showCustomDurationDialog() {
    final c = AppTheme.of(context);
    int customMins = _totalSeconds ~/ 60;
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: c.surface,
        title: const Text('Focus Duration'),
        content: StatefulBuilder(
          builder: (_, setModal) => Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('$customMins min', style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: c.mint)),
              Slider(
                value: customMins.toDouble().clamp(5, 120),
                min: 5,
                max: 120,
                divisions: 23,
                onChanged: (v) => setModal(() => customMins = v.toInt()),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: c.mint, foregroundColor: const Color(0xFF062018)),
            onPressed: () {
              Navigator.pop(ctx);
              _resetTimer(customMins);
            },
            child: const Text('Set'),
          ),
        ],
      ),
    );
  }

  void _showGuidedBreathingModal() {
    final c = AppTheme.of(context);
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: c.background,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (_) => const _GuidedBreathingSheet(),
    );
  }
}

class _GuidedBreathingSheet extends StatefulWidget {
  const _GuidedBreathingSheet();

  @override
  State<_GuidedBreathingSheet> createState() => _GuidedBreathingSheetState();
}

class _GuidedBreathingSheetState extends State<_GuidedBreathingSheet> with SingleTickerProviderStateMixin {
  late AnimationController _breatheController;
  int _phase = 0;
  Timer? _phaseTimer;
  int _secondsLeftInPhase = 4;

  final List<String> _phaseTitles = ['Inhale Slowly', 'Hold Gently', 'Exhale Calmly', 'Rest'];

  @override
  void initState() {
    super.initState();
    _breatheController = AnimationController(vsync: this, duration: const Duration(seconds: 4));
    _breatheController.forward(from: 0.0);
    _phaseTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (_secondsLeftInPhase > 1) {
        setState(() => _secondsLeftInPhase--);
      } else {
        setState(() {
          _phase = (_phase + 1) % 4;
          _secondsLeftInPhase = 4;
          if (_phase == 0) _breatheController.forward(from: 0.0);
          if (_phase == 2) _breatheController.reverse(from: 1.0);
        });
      }
    });
  }

  @override
  void dispose() {
    _phaseTimer?.cancel();
    _breatheController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = AppTheme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(width: 40, height: 4, decoration: BoxDecoration(color: c.border, borderRadius: BorderRadius.circular(10))),
          const SizedBox(height: 20),
          Text('4-4-4 Box Breathing', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: c.textPrimary)),
          const SizedBox(height: 28),
          AnimatedBuilder(
            animation: _breatheController,
            builder: (_, _) {
              final val = (_phase == 0)
                  ? _breatheController.value
                  : (_phase == 1)
                      ? 1.0
                      : (_phase == 2)
                          ? _breatheController.value
                          : 0.0;
              final size = 110 + (val * 70);
              return Container(
                width: 190,
                height: 190,
                alignment: Alignment.center,
                child: Container(
                  width: size,
                  height: size,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: c.mint.withValues(alpha: 0.16),
                    border: Border.all(color: c.mint, width: 2.5),
                  ),
                  alignment: Alignment.center,
                  child: Text('$_secondsLeftInPhase',
                      style: TextStyle(fontSize: 32, fontWeight: FontWeight.bold, color: c.textPrimary)),
                ),
              );
            },
          ),
          const SizedBox(height: 20),
          Text(_phaseTitles[_phase], style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: c.mint)),
          const SizedBox(height: 20),
        ],
      ),
    );
  }
}
