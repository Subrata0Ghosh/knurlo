import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../config/app_branding.dart';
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
  bool _dndDuringFocus = false;
  bool _strictLockDuringFocus = false;
  bool _strictLockActive = false;
  int _previousRingerMode = 2;
  final int _shortBreakMinutes = 5;
  final int _longBreakMinutes = 15;
  bool _isBreakSession = false;
  List<Map<String, dynamic>> _sessionHistory = [];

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
    final rawHist = prefs.getString('focus_session_history');
    List<Map<String, dynamic>> hist = [];
    if (rawHist != null && rawHist.isNotEmpty) {
      try {
        hist = (jsonDecode(rawHist) as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
      } catch (_) {}
    }
    final strictCfg = await NativeBridge.getStrictLockConfig();
    final strictActive = (strictCfg['isActive'] as bool?) ?? false;
    if (mounted) {
      setState(() {
        _completedSessions = prefs.getInt('focus_sessions_today') ?? 0;
        _totalFocusMinutesToday = prefs.getInt('focus_minutes_today') ?? 0;
        _sessionHistory = hist;
        _strictLockActive = strictActive;
        if (strictActive) {
          _strictLockDuringFocus = true;
        }
      });
    }
  }

  Future<void> _persistFocusStats() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('focus_stats_date', _todayKey());
    await prefs.setInt('focus_sessions_today', _completedSessions);
    await prefs.setInt('focus_minutes_today', _totalFocusMinutesToday);
    await prefs.setString('focus_session_history', jsonEncode(_sessionHistory));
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

  Future<void> _startTimer() async {
    _timer?.cancel();
    if (_dndDuringFocus && !_isBreakSession) {
      _previousRingerMode = await NativeBridge.getRingerMode();
      await NativeBridge.setRingerMode(0);
    }
    if (_strictLockDuringFocus && !_isBreakSession) {
      final mins = (_totalSeconds / 60).ceil().clamp(1, 10080);
      final res = await NativeBridge.activateStrictLock(
        durationMinutes: mins,
        blockUninstall: true,
      );
      if (mounted) {
        setState(() {
          _strictLockActive = (res['isActive'] as bool?) ?? true;
        });
      }
    }
    if (!mounted) return;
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

  Future<void> _pauseTimer() async {
    _timer?.cancel();
    setState(() => _isRunning = false);
    NativeBridge.setKeepScreenOn(false);
    if (_dndDuringFocus && !_isBreakSession) {
      await NativeBridge.setRingerMode(_previousRingerMode);
    }
  }

  void _resetTimer([int? minutes, bool isBreak = false]) {
    _timer?.cancel();
    final mins = minutes ?? (_totalSeconds ~/ 60);
    setState(() {
      _isBreakSession = isBreak;
      _totalSeconds = mins * 60;
      _secondsRemaining = _totalSeconds;
      _isRunning = false;
    });
    NativeBridge.setKeepScreenOn(false);
  }

  Future<void> _onSessionComplete() async {
    final mins = _totalSeconds ~/ 60;
    final wasBreak = _isBreakSession;
    setState(() {
      _isRunning = false;
      if (!wasBreak) {
        _completedSessions++;
        _totalFocusMinutesToday += mins;
        _sessionHistory.insert(0, {
          'tag': _currentTag,
          'minutes': mins,
          'time': '${DateTime.now().hour.toString().padLeft(2, '0')}:${DateTime.now().minute.toString().padLeft(2, '0')}',
        });
        if (_sessionHistory.length > 10) {
          _sessionHistory = _sessionHistory.take(10).toList();
        }
      }
      _secondsRemaining = _totalSeconds;
    });
    NativeBridge.setKeepScreenOn(false);
    if (_dndDuringFocus && !wasBreak) {
      await NativeBridge.setRingerMode(_previousRingerMode);
    }
    await _persistFocusStats();

    if (!mounted) return;
    final c = AppTheme.of(context);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: c.surface,
        title: Row(
          children: [
            Icon(wasBreak ? Icons.coffee_rounded : Icons.stars_rounded, color: c.mint, size: 26),
            const SizedBox(width: 10),
            Text(wasBreak ? 'Break Complete' : 'Session Complete'),
          ],
        ),
        content: Text(
          wasBreak
              ? 'Finished your $mins minute break. Ready for the next focus block!'
              : 'Completed $mins minutes of $_currentTag. Take a $_shortBreakMinutes min break?',
        ),
        actions: [
          if (!wasBreak)
            TextButton(
              onPressed: () {
                Navigator.pop(ctx);
                _resetTimer(_shortBreakMinutes, true);
              },
              child: Text('Take ${_shortBreakMinutes}m Break', style: TextStyle(color: c.teal)),
            ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: c.mint, foregroundColor: const Color(0xFF041C16)),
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
    final activeMinutes = _totalSeconds ~/ 60;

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
                    Text(
                      _isBreakSession ? 'Break Time' : _currentTag,
                      style: TextStyle(color: c.mint, fontSize: 13, fontWeight: FontWeight.w700),
                    ),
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
        const SizedBox(height: 14),

        // Reference-inspired Focus Progress Hero Card with Open Arc & Glowing Tip Indicator
        Container(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22),
            gradient: RadialGradient(
              center: Alignment.topRight,
              radius: 1.4,
              colors: [
                c.mint.withValues(alpha: 0.18),
                c.teal.withValues(alpha: 0.08),
                c.surface,
              ],
            ),
            border: Border.all(color: c.border),
          ),
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    _isBreakSession ? 'Break Progress' : 'Focus Progress',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: c.textPrimary,
                    ),
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (_strictLockActive) ...[
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                            color: c.danger.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(color: c.danger.withValues(alpha: 0.45)),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.lock_rounded, size: 11, color: c.danger),
                              const SizedBox(width: 4),
                              Text(
                                'Strict Lock',
                                style: TextStyle(
                                  color: c.danger,
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 6),
                      ],
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                        decoration: BoxDecoration(
                          color: c.surfaceElevated,
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(color: c.border),
                        ),
                        child: Text(
                          _isRunning ? 'Active' : (_isBreakSession ? 'Break Ready' : 'Ready'),
                          style: TextStyle(
                            color: _isRunning ? c.mint : c.teal,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 12),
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
                  const SizedBox(width: 6),
                  AnimatedBuilder(
                    animation: _pulseController,
                    builder: (_, _) {
                      final scale = _isRunning ? (1.0 + _pulseController.value * 0.02) : 1.0;
                      return Transform.scale(
                        scale: scale,
                        child: GradientRingProgress(
                          size: 212,
                          progress: progress.clamp(0.0, 1.0),
                          strokeWidth: 11,
                          openArc: true,
                          colors: _isBreakSession ? [c.teal, c.violet] : [c.mint, c.teal, c.violet],
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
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
                              const SizedBox(height: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                decoration: BoxDecoration(
                                  color: c.surfaceElevated,
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: Text(
                                  _isBreakSession
                                      ? 'Break for $activeMinutes min'
                                      : 'Stay focus for $activeMinutes min',
                                  style: TextStyle(fontSize: 11, color: c.textSecondary),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                  const SizedBox(width: 6),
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
              const SizedBox(height: 12),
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
                    onPressed: () => _resetTimer(null, _isBreakSession),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: GradientPillButton(
                      label: _isRunning ? 'Pause Focus' : 'Start Focus',
                      icon: _isRunning ? Icons.pause_rounded : Icons.play_arrow_rounded,
                      colors: _isRunning ? [c.teal, c.violet] : [c.mint, c.teal],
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
            ],
          ),
        ),
        const SizedBox(height: 14),

        // 3-Tile Focus / Short Break / Long Break Breakdown
        Row(
          children: [
            _intervalCard(
              c,
              label: 'Focus Target',
              value: '${_presets.first['minutes']}',
              unit: 'min',
              selected: !_isBreakSession && activeMinutes == _presets.first['minutes'],
              onTap: () => _resetTimer(_presets.first['minutes'] as int, false),
            ),
            const SizedBox(width: 8),
            _intervalCard(
              c,
              label: 'Short Break',
              value: '$_shortBreakMinutes',
              unit: 'min',
              selected: _isBreakSession && activeMinutes == _shortBreakMinutes,
              onTap: () => _resetTimer(_shortBreakMinutes, true),
            ),
            const SizedBox(width: 8),
            _intervalCard(
              c,
              label: 'Long Break',
              value: '$_longBreakMinutes',
              unit: 'min',
              selected: _isBreakSession && activeMinutes == _longBreakMinutes,
              onTap: () => _resetTimer(_longBreakMinutes, true),
            ),
          ],
        ),
        const SizedBox(height: 12),

        // DND Toggle & Presets
        DashboardCard(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          child: SwitchListTile(
            contentPadding: EdgeInsets.zero,
            secondary: Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: c.violet.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(Icons.do_not_disturb_on_outlined, color: c.violet, size: 20),
            ),
            title: Text('Silence Ringer During Focus',
                style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: c.textPrimary)),
            subtitle: Text('Requires DND policy access in Permission Centre',
                style: TextStyle(fontSize: 11.5, color: c.textSecondary)),
            value: _dndDuringFocus,
            onChanged: (v) async {
              if (v) {
                final perms = await NativeBridge.checkPermissions();
                if (perms['dndAccess'] != true && mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: const Text('Grant Do Not Disturb access to silence notifications during focus.'),
                      action: SnackBarAction(
                        label: 'Permissions',
                        onPressed: () => Navigator.push(
                          context,
                          MaterialPageRoute(builder: (_) => const PermissionCentreScreen()),
                        ),
                      ),
                    ),
                  );
                  return;
                }
              }
              setState(() => _dndDuringFocus = v);
            },
          ),
        ),
        const SizedBox(height: 10),
        DashboardCard(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          borderColor: (_strictLockDuringFocus || _strictLockActive)
              ? c.danger.withValues(alpha: 0.45)
              : c.border,
          child: SwitchListTile(
            contentPadding: EdgeInsets.zero,
            secondary: Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: c.danger.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(Icons.lock_clock_rounded, color: c.danger, size: 20),
            ),
            title: Text(
              'Lock Rules & Uninstall Until Timer Ends',
              style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: c.textPrimary),
            ),
            subtitle: Text(
              _strictLockActive
                  ? 'Strict Lock active — locked until focus duration completes'
                  : 'Blocks disabling rules or uninstalling ${AppBranding.appName} during this focus period',
              style: TextStyle(fontSize: 11.5, color: _strictLockActive ? c.danger : c.textSecondary),
            ),
            value: _strictLockActive || _strictLockDuringFocus,
            onChanged: (v) async {
              if (!v && _strictLockActive) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Strict Lock is active and cannot be turned off until the period finishes.'),
                  ),
                );
                return;
              }
              if (v) {
                final perms = await NativeBridge.checkPermissions();
                if (perms['accessibility'] != true && mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: const Text('Grant Accessibility access so Strict Lock can guard Settings & uninstalls.'),
                      action: SnackBarAction(
                        label: 'Permissions',
                        onPressed: () => Navigator.push(
                          context,
                          MaterialPageRoute(builder: (_) => const PermissionCentreScreen()),
                        ),
                      ),
                    ),
                  );
                }
              }
              setState(() => _strictLockDuringFocus = v);
            },
          ),
        ),
        const SizedBox(height: 14),
        Row(
          children: _presets.map((preset) {
            final mins = preset['minutes'] as int;
            final isSelected = !_isBreakSession && activeMinutes == mins;
            return Expanded(
              child: GestureDetector(
                onTap: () => _resetTimer(mins, false),
                child: Container(
                  margin: const EdgeInsets.symmetric(horizontal: 4),
                  padding: const EdgeInsets.symmetric(vertical: 10),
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
        const SizedBox(height: 14),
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
        if (_sessionHistory.isNotEmpty) ...[
          const SizedBox(height: 18),
          const SectionHeader(title: 'Recent Focus Sessions'),
          const SizedBox(height: 8),
          DashboardCard(
            child: Column(
              children: _sessionHistory.take(5).map((item) {
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(
                    children: [
                      Icon(Icons.check_circle_outline_rounded, size: 17, color: c.mint),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          '${item['tag'] ?? 'Focus'} • ${item['minutes'] ?? 25}m',
                          style: TextStyle(color: c.textPrimary, fontSize: 13, fontWeight: FontWeight.w600),
                        ),
                      ),
                      Text(
                        (item['time'] as String?) ?? '',
                        style: TextStyle(color: c.textSecondary, fontSize: 12),
                      ),
                    ],
                  ),
                );
              }).toList(),
            ),
          ),
        ],
      ],
    );
  }

  Widget _intervalCard(
    ModeMintColors c, {
    required String label,
    required String value,
    required String unit,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
          decoration: BoxDecoration(
            color: selected ? c.teal.withValues(alpha: 0.14) : c.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: selected ? c.teal : c.border),
          ),
          child: Column(
            children: [
              Text(label, style: TextStyle(fontSize: 10.5, color: c.textSecondary), overflow: TextOverflow.ellipsis),
              const SizedBox(height: 4),
              Text(
                value,
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  color: selected ? c.teal : c.textPrimary,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              Text(unit, style: TextStyle(fontSize: 10.5, color: c.textMuted)),
            ],
          ),
        ),
      ),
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
    final weeklyTotal = _weeklyStats.fold<int>(0, (s, d) => s + ((d['minutes'] as int?) ?? 0));
    final dailyAvg = _weeklyStats.isNotEmpty ? (weeklyTotal / _weeklyStats.length).round() : 0;
    final diffVsAvg = dailyAvg > 0 ? (((_totalScreenTimeMinutes - dailyAvg) / dailyAvg) * 100).round() : 0;

    return RefreshIndicator(
      onRefresh: _loadUsageStats,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 30),
        children: [
          if (!_hasUsagePermission) ...[
            PermissionStatusCard(
              title: 'Usage Access Needed',
              dependentFeature: 'Daily Screen Time, Unlocks & Weekly Report',
              reason: 'Grant Usage Access in Android settings so ${AppBranding.appName} can show your app screen time and 7-day insights.',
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
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            '7-Day Total: ${_formatDuration(weeklyTotal)} • Avg: ${_formatDuration(dailyAvg)}/d',
                            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: c.textPrimary),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: (diffVsAvg <= 0 ? c.mint : c.warning).withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              '${diffVsAvg >= 0 ? "+$diffVsAvg" : "$diffVsAvg"}% vs avg',
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                                color: diffVsAvg <= 0 ? c.mint : c.warning,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      SizedBox(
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
                    ],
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
