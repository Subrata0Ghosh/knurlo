import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../config/app_branding.dart';
import '../services/action_history_service.dart';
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
    await ActionHistoryService.recordEvent(
      actionName: _isBreakSession ? 'Break Timer Started' : 'Focus Session Started',
      category: HistoryCategory.focus,
      triggerSource: TriggerSource.manual,
      relatedRule: _currentTag,
      details: '${_totalSeconds ~/ 60} min${_strictLockDuringFocus ? " • Strict Lock armed" : ""}',
    );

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
    await ActionHistoryService.recordEvent(
      actionName: wasBreak ? 'Break Completed' : 'Focus Session Completed',
      category: HistoryCategory.focus,
      triggerSource: TriggerSource.schedule,
      relatedRule: _currentTag,
      details: 'Logged $mins minutes',
    );

    if (!mounted) return;
    final c = AppTheme.of(context);
    final isLight = Theme.of(context).brightness == Brightness.light;
    final onSage = isLight ? Colors.white : const Color(0xFF0E110E);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: c.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: c.rule),
        ),
        title: Row(
          children: [
            Icon(wasBreak ? Icons.coffee_outlined : Icons.check_circle_outline_rounded,
                color: c.sage, size: 24),
            const SizedBox(width: 10),
            Text(
              wasBreak ? 'Break Complete' : 'Session Complete',
              style: AppTheme.editorialDisplay(context, size: 20),
            ),
          ],
        ),
        content: Text(
          wasBreak
              ? 'Finished your $mins minute break. Ready for the next focus block.'
              : 'Completed $mins minutes of $_currentTag. Take a $_shortBreakMinutes min break?',
          style: TextStyle(color: c.textSecondary, height: 1.4),
        ),
        actions: [
          if (!wasBreak)
            TextButton(
              onPressed: () {
                Navigator.pop(ctx);
                _resetTimer(_shortBreakMinutes, true);
              },
              child: Text('Take ${_shortBreakMinutes}m Break',
                  style: TextStyle(color: c.cobalt, fontWeight: FontWeight.w700)),
            ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: c.sage, foregroundColor: onSage),
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Done', style: TextStyle(fontWeight: FontWeight.w700)),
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
        subtitle: 'Chronometer, rule locks & wellbeing telemetry',
        accentIndicator: c.sage,
        actions: [
          if (_subTab == 0)
            IconButton(
              icon: Icon(Icons.air_rounded, color: c.sage),
              tooltip: 'Box Breathing',
              onPressed: _showGuidedBreathingModal,
            ),
          if (_subTab == 2)
            IconButton(
              icon: Icon(Icons.refresh_rounded, color: c.textSecondary),
              tooltip: 'Refresh usage stats',
              onPressed: _loadUsageStats,
            ),
          if (widget.themeController != null)
            IconButton(
              tooltip: 'Settings',
              icon: Icon(Icons.settings_outlined, color: c.textSecondary),
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => SettingsScreen(themeController: widget.themeController!),
                ),
              ),
            ),
        ],
      ),
      body: Column(
        children: [
          _buildSubTabRail(c),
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

  Widget _buildSubTabRail(ModeMintColors c) {
    const tabs = [
      (0, 'Timer', Icons.timer_outlined),
      (1, 'Blocking', Icons.shield_outlined),
      (2, 'Wellbeing', Icons.insights_outlined),
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      child: Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: c.well,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: c.rule),
        ),
        child: Row(
          children: tabs.map((tab) {
            final (idx, label, icon) = tab;
            final selected = _subTab == idx;
            return Expanded(
              child: GestureDetector(
                onTap: () {
                  setState(() => _subTab = idx);
                  if (idx == 2) _loadUsageStats();
                },
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
                  decoration: BoxDecoration(
                    color: selected ? c.surface : Colors.transparent,
                    borderRadius: BorderRadius.circular(9),
                    border: selected ? Border.all(color: c.rule) : null,
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(icon, size: 15, color: selected ? c.sage : c.textSecondary),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          label,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                            color: selected ? c.ink : c.textSecondary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          }).toList(),
        ),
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
    final isLight = Theme.of(context).brightness == Brightness.light;
    final onSage = isLight ? Colors.white : const Color(0xFF0E110E);
    final progress = _totalSeconds > 0 ? (_totalSeconds - _secondsRemaining) / _totalSeconds : 0.0;
    final goalPercent = (_totalFocusMinutesToday / _dailyGoalMinutes).clamp(0.0, 1.0);
    final activeMinutes = _totalSeconds ~/ 60;
    final dialColor = _isBreakSession ? c.cobalt : c.sage;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 36),
      children: [
        // Editorial Tag & Keep-Awake Strip
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            InkWell(
              onTap: _showTagPicker,
              borderRadius: BorderRadius.circular(10),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                decoration: BoxDecoration(
                  color: c.surface,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: c.rule),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 7,
                      height: 7,
                      decoration: BoxDecoration(color: dialColor, shape: BoxShape.circle),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      _isBreakSession ? 'Break Time' : _currentTag,
                      style: TextStyle(
                        color: c.ink,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Icon(Icons.keyboard_arrow_down_rounded, color: c.textSecondary, size: 17),
                  ],
                ),
              ),
            ),
            InkWell(
              onTap: () {
                final next = !_keepScreenAwake;
                setState(() => _keepScreenAwake = next);
                if (_isRunning) NativeBridge.setKeepScreenOn(next);
              },
              borderRadius: BorderRadius.circular(10),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
                decoration: BoxDecoration(
                  color: _keepScreenAwake ? c.sage.withValues(alpha: 0.14) : c.surface,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: _keepScreenAwake ? c.sage : c.rule),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      _keepScreenAwake ? Icons.light_mode_rounded : Icons.light_mode_outlined,
                      size: 14,
                      color: _keepScreenAwake ? c.sage : c.textSecondary,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      'Keep Awake',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: _keepScreenAwake ? c.sage : c.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),

        // Serene Chronometer Instrument Stage (no glow / no radial blur)
        StudioSheet(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
          borderColor: _strictLockActive ? c.crimson.withValues(alpha: 0.45) : c.rule,
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'CHRONOMETER · 01',
                        style: AppTheme.studioLabel(context, size: 10, color: c.textMuted),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        _isBreakSession ? 'Break Progress' : 'Focus Progress',
                        style: AppTheme.editorialDisplay(context, size: 19),
                      ),
                    ],
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (_strictLockActive) ...[
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                            color: c.crimson.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(color: c.crimson.withValues(alpha: 0.45)),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.lock_rounded, size: 11, color: c.crimson),
                              const SizedBox(width: 4),
                              Text(
                                'Strict Lock',
                                style: TextStyle(
                                  color: c.crimson,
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
                          color: _isRunning ? dialColor.withValues(alpha: 0.14) : c.well,
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: _isRunning ? dialColor : c.rule),
                        ),
                        child: Text(
                          _isRunning ? 'ACTIVE' : (_isBreakSession ? 'BREAK' : 'READY'),
                          style: AppTheme.studioLabel(
                            context,
                            size: 10,
                            color: _isRunning ? dialColor : c.textSecondary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  _tactileStepperButton(
                    c: c,
                    tooltip: 'Previous preset',
                    icon: Icons.chevron_left_rounded,
                    onPressed: _isRunning ? null : () => _cyclePreset(-1),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Center(
                      child: AnimatedBuilder(
                        animation: _pulseController,
                        builder: (_, _) {
                          final scale = _isRunning ? (1.0 + _pulseController.value * 0.012) : 1.0;
                          return Transform.scale(
                            scale: scale,
                            child: StudioTickDial(
                              size: 214,
                              progress: progress.clamp(0.0, 1.0),
                              openArc: true,
                              activeColor: dialColor,
                              pointerColor: _isBreakSession ? c.cobalt : c.signal,
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    _formatTime(_secondsRemaining),
                                    style: AppTheme.monoReadout(
                                      context,
                                      size: 42,
                                      weight: FontWeight.w700,
                                      color: c.ink,
                                    ).copyWith(letterSpacing: -1.5),
                                  ),
                                  const SizedBox(height: 6),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                    decoration: BoxDecoration(
                                      color: c.well,
                                      borderRadius: BorderRadius.circular(6),
                                      border: Border.all(color: c.rule),
                                    ),
                                    child: Text(
                                      _isBreakSession
                                          ? 'Break for $activeMinutes min'
                                          : 'Stay focus for $activeMinutes min',
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600,
                                        color: c.textSecondary,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  _tactileStepperButton(
                    c: c,
                    tooltip: 'Next preset',
                    icon: Icons.chevron_right_rounded,
                    onPressed: _isRunning ? null : () => _cyclePreset(1),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  InkWell(
                    onTap: () => _resetTimer(null, _isBreakSession),
                    borderRadius: BorderRadius.circular(12),
                    child: Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        color: c.well,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: c.rule),
                      ),
                      child: Icon(Icons.refresh_rounded, size: 20, color: c.ink),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: GradientPillButton(
                      label: _isRunning ? 'Pause Focus' : 'Start Focus',
                      icon: _isRunning ? Icons.pause_rounded : Icons.play_arrow_rounded,
                      backgroundColor: _isRunning ? c.ink : dialColor,
                      foregroundColor: _isRunning ? c.surface : onSage,
                      onPressed: _isRunning ? _pauseTimer : _startTimer,
                    ),
                  ),
                  const SizedBox(width: 10),
                  InkWell(
                    onTap: _showCustomDurationDialog,
                    borderRadius: BorderRadius.circular(12),
                    child: Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        color: c.well,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: c.rule),
                      ),
                      child: Icon(Icons.tune_rounded, size: 20, color: c.ink),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // Architectural 3-Column Interval Index
        StudioSheet(
          padding: EdgeInsets.zero,
          child: IntrinsicHeight(
            child: Row(
              children: [
                _intervalCell(
                  c,
                  label: 'Focus Target',
                  value: '${_presets.first['minutes']}',
                  unit: 'min',
                  selected: !_isBreakSession && activeMinutes == _presets.first['minutes'],
                  onTap: () => _resetTimer(_presets.first['minutes'] as int, false),
                ),
                VerticalDivider(width: 1, thickness: 1, color: c.rule),
                _intervalCell(
                  c,
                  label: 'Short Break',
                  value: '$_shortBreakMinutes',
                  unit: 'min',
                  selected: _isBreakSession && activeMinutes == _shortBreakMinutes,
                  onTap: () => _resetTimer(_shortBreakMinutes, true),
                ),
                VerticalDivider(width: 1, thickness: 1, color: c.rule),
                _intervalCell(
                  c,
                  label: 'Long Break',
                  value: '$_longBreakMinutes',
                  unit: 'min',
                  selected: _isBreakSession && activeMinutes == _longBreakMinutes,
                  onTap: () => _resetTimer(_longBreakMinutes, true),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),

        // Presets Strip
        Row(
          children: _presets.map((preset) {
            final mins = preset['minutes'] as int;
            final isSelected = !_isBreakSession && activeMinutes == mins;
            return Expanded(
              child: GestureDetector(
                onTap: () => _resetTimer(mins, false),
                child: Container(
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
                  decoration: BoxDecoration(
                    color: isSelected ? c.sage.withValues(alpha: 0.13) : c.surface,
                    borderRadius: BorderRadius.circular(11),
                    border: Border.all(color: isSelected ? c.sage : c.rule),
                  ),
                  child: Column(
                    children: [
                      Text(
                        '${mins}m',
                        style: AppTheme.monoReadout(
                          context,
                          size: 14,
                          weight: FontWeight.w700,
                          color: isSelected ? c.sage : c.ink,
                        ),
                      ),
                      const SizedBox(height: 1),
                      Text(
                        preset['label'] as String,
                        style: TextStyle(fontSize: 10.5, color: c.textSecondary, fontWeight: FontWeight.w500),
                      ),
                    ],
                  ),
                ),
              ),
            );
          }).toList(),
        ),
        const SizedBox(height: 20),

        StudioSectionLabel(index: '01', title: 'Session Safeguards', accentColor: c.sage),
        const SizedBox(height: 8),
        StudioSheet(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
          child: Column(
            children: [
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                secondary: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: c.plum.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(9),
                    border: Border.all(color: c.plum.withValues(alpha: 0.3)),
                  ),
                  child: Icon(Icons.do_not_disturb_on_outlined, color: c.plum, size: 19),
                ),
                title: Text(
                  'Silence Ringer During Focus',
                  style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: c.ink),
                ),
                subtitle: Text(
                  'Silences incoming ringtone using DND permission',
                  style: TextStyle(fontSize: 11.5, color: c.textSecondary),
                ),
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
              Divider(height: 1, color: c.rule),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                secondary: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: c.crimson.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(9),
                    border: Border.all(color: c.crimson.withValues(alpha: 0.32)),
                  ),
                  child: Icon(Icons.lock_clock_rounded, color: c.crimson, size: 19),
                ),
                title: Text(
                  'Lock Rules & Uninstall Until Timer Ends',
                  style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: c.ink),
                ),
                subtitle: Text(
                  _strictLockActive
                      ? 'Strict Lock active — locked until focus duration completes'
                      : 'Blocks disabling rules or uninstalling ${AppBranding.appName} during this focus period',
                  style: TextStyle(
                    fontSize: 11.5,
                    color: _strictLockActive ? c.crimson : c.textSecondary,
                    fontWeight: _strictLockActive ? FontWeight.w600 : FontWeight.normal,
                  ),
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
            ],
          ),
        ),
        const SizedBox(height: 20),

        StudioSectionLabel(index: '02', title: 'Daily Focus Log', accentColor: c.sage),
        const SizedBox(height: 8),
        StudioSheet(
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Today: $_totalFocusMinutesToday / $_dailyGoalMinutes min',
                    style: AppTheme.monoReadout(context, size: 13, weight: FontWeight.w700, color: c.ink),
                  ),
                  Text(
                    '$_completedSessions sessions',
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5, color: c.sage),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              StudioMeterBar(progress: goalPercent, color: c.sage, height: 7),
            ],
          ),
        ),
        if (_sessionHistory.isNotEmpty) ...[
          const SizedBox(height: 16),
          const SectionHeader(title: 'Recent Focus Sessions'),
          const SizedBox(height: 8),
          StudioSheet(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            child: Column(
              children: _sessionHistory.take(5).toList().asMap().entries.map((entry) {
                final item = entry.value;
                return Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Row(
                        children: [
                          Container(
                            width: 7,
                            height: 7,
                            decoration: BoxDecoration(color: c.sage, shape: BoxShape.circle),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              '${item['tag'] ?? 'Focus'} • ${item['minutes'] ?? 25}m',
                              style: TextStyle(color: c.ink, fontSize: 13, fontWeight: FontWeight.w600),
                            ),
                          ),
                          Text(
                            (item['time'] as String?) ?? '',
                            style: AppTheme.monoReadout(context, size: 12, color: c.textSecondary),
                          ),
                        ],
                      ),
                    ),
                    if (entry.key < _sessionHistory.take(5).length - 1)
                      Divider(height: 1, color: c.rule),
                  ],
                );
              }).toList(),
            ),
          ),
        ],
      ],
    );
  }

  Widget _tactileStepperButton({
    required ModeMintColors c,
    required String tooltip,
    required IconData icon,
    required VoidCallback? onPressed,
  }) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: c.well,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: c.rule),
          ),
          child: Icon(
            icon,
            size: 20,
            color: onPressed == null ? c.textMuted : c.ink,
          ),
        ),
      ),
    );
  }

  Widget _intervalCell(
    ModeMintColors c, {
    required String label,
    required String value,
    required String unit,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        child: Container(
          color: selected ? c.sage.withValues(alpha: 0.1) : Colors.transparent,
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
          child: Column(
            children: [
              Text(
                label,
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w600,
                  color: selected ? c.sage : c.textSecondary,
                ),
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 4),
              Text(
                value,
                style: AppTheme.monoReadout(
                  context,
                  size: 22,
                  weight: FontWeight.w700,
                  color: selected ? c.sage : c.ink,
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
      return Center(child: CircularProgressIndicator(color: c.sage));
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
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 36),
        children: [
          if (!_hasUsagePermission) ...[
            PermissionStatusCard(
              title: 'Usage Access Needed',
              dependentFeature: 'Daily Screen Time, Unlocks & Weekly Report',
              reason: 'Grant Usage Access in Android settings so ${AppBranding.appName} can inspect your daily screen time and 7-day insights locally.',
              isGranted: false,
              onAction: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const PermissionCentreScreen()),
              ).then((_) => _loadUsageStats()),
            ),
            const SizedBox(height: 16),
          ],

          // Architectural 2-Column Telemetry Ledger
          StudioSheet(
            padding: EdgeInsets.zero,
            child: IntrinsicHeight(
              child: Row(
                children: [
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 16, 14, 16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'SCREEN TIME TODAY',
                            style: AppTheme.studioLabel(context, size: 10, color: c.sage),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            _formatDuration(_totalScreenTimeMinutes),
                            style: AppTheme.editorialDisplay(context, size: 28, color: c.ink),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Screen Time Today',
                            style: TextStyle(fontSize: 11.5, color: c.textSecondary),
                          ),
                        ],
                      ),
                    ),
                  ),
                  VerticalDivider(width: 1, thickness: 1, color: c.rule),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 16, 14, 16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'UNLOCKS TODAY',
                            style: AppTheme.studioLabel(context, size: 10, color: c.cobalt),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            '$_unlockCount',
                            style: AppTheme.monoReadout(
                              context,
                              size: 28,
                              weight: FontWeight.w700,
                              color: c.ink,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Unlocks Today',
                            style: TextStyle(fontSize: 11.5, color: c.textSecondary),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),

          StudioSectionLabel(index: '01', title: 'Weekly Usage Insights', accentColor: c.sage),
          const SizedBox(height: 8),
          StudioSheet(
            child: _weeklyStats.isEmpty
                ? EmptyState(
                    icon: Icons.bar_chart_rounded,
                    title: 'No Weekly Data Yet',
                    message: 'Grant Usage Access to inspect your 7-day screen-time pattern.',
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
                        children: [
                          Expanded(
                            child: Text(
                              '7-Day Total: ${_formatDuration(weeklyTotal)} • Avg: ${_formatDuration(dailyAvg)}/d',
                              style: AppTheme.monoReadout(
                                context,
                                size: 11.5,
                                weight: FontWeight.w700,
                                color: c.ink,
                              ),
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: (diffVsAvg <= 0 ? c.sage : c.ochre).withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(
                                color: (diffVsAvg <= 0 ? c.sage : c.ochre).withValues(alpha: 0.4),
                              ),
                            ),
                            child: Text(
                              '${diffVsAvg >= 0 ? "+$diffVsAvg" : "$diffVsAvg"}% vs avg',
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                                color: diffVsAvg <= 0 ? c.sage : c.ochre,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      SizedBox(
                        height: 146,
                        child: Column(
                          children: [
                            Expanded(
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
                                        style: AppTheme.monoReadout(
                                          context,
                                          size: 10,
                                          weight: isToday ? FontWeight.w700 : FontWeight.w500,
                                          color: isToday ? c.sage : c.textSecondary,
                                        ),
                                      ),
                                      const SizedBox(height: 6),
                                      Container(
                                        width: 24,
                                        height: 82 * ratio,
                                        decoration: BoxDecoration(
                                          color: isToday ? c.sage : c.well,
                                          border: Border.all(
                                            color: isToday ? c.sage : c.rule,
                                          ),
                                          borderRadius: const BorderRadius.vertical(top: Radius.circular(3)),
                                        ),
                                      ),
                                    ],
                                  );
                                }).toList(),
                              ),
                            ),
                            Container(height: 1.5, color: c.rule),
                            const SizedBox(height: 7),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceAround,
                              children: _weeklyStats.map((day) {
                                final isToday = day['isToday'] == true;
                                return SizedBox(
                                  width: 28,
                                  child: Text(
                                    (day['dayShort'] as String?) ?? '',
                                    textAlign: TextAlign.center,
                                    style: AppTheme.studioLabel(
                                      context,
                                      size: 10.5,
                                      color: isToday ? c.sage : c.textSecondary,
                                    ),
                                  ),
                                );
                              }).toList(),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
          ),
          const SizedBox(height: 20),

          StudioSectionLabel(index: '02', title: 'Top Apps Today', accentColor: c.sage),
          const SizedBox(height: 8),
          StudioSheet(
            child: _topApps.isEmpty
                ? const EmptyState(
                    icon: Icons.apps_outlined,
                    title: 'No Usage Recorded',
                    message: 'App usage statistics will appear once Usage Access is enabled.',
                  )
                : Column(
                    children: _topApps.asMap().entries.map((entry) {
                      final i = entry.key;
                      final app = entry.value;
                      final mins = (app['minutes'] as int?) ?? 0;
                      final maxMins = ((_topApps.first['minutes'] as int?) ?? 1).clamp(1, 99999);
                      final pct = (mins / maxMins).clamp(0.05, 1.0);
                      return Padding(
                        padding: EdgeInsets.only(bottom: i == _topApps.length - 1 ? 0 : 12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                SizedBox(
                                  width: 24,
                                  child: Text(
                                    (i + 1).toString().padLeft(2, '0'),
                                    style: AppTheme.monoReadout(context, size: 11, color: c.textMuted),
                                  ),
                                ),
                                Expanded(
                                  child: Text(
                                    (app['appName'] as String?) ?? 'App',
                                    style: TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w600,
                                      color: c.ink,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                Text(
                                  _formatDuration(mins),
                                  style: AppTheme.monoReadout(
                                    context,
                                    size: 12,
                                    weight: FontWeight.w700,
                                    color: c.sage,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            StudioMeterBar(progress: pct, color: c.sage, height: 5),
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
      shape: RoundedRectangleBorder(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        side: BorderSide(color: c.rule),
      ),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 22),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('SESSION TAG', style: AppTheme.studioLabel(context, size: 10.5, color: c.sage)),
            const SizedBox(height: 8),
            ..._tags.map((tag) => ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                  title: Text(tag, style: TextStyle(color: c.ink, fontWeight: FontWeight.w600)),
                  trailing: _currentTag == tag
                      ? Icon(Icons.check_rounded, color: c.sage)
                      : Icon(Icons.chevron_right_rounded, color: c.textMuted, size: 18),
                  onTap: () {
                    setState(() => _currentTag = tag);
                    Navigator.pop(ctx);
                  },
                )),
          ],
        ),
      ),
    );
  }

  void _showCustomDurationDialog() {
    final c = AppTheme.of(context);
    final isLight = Theme.of(context).brightness == Brightness.light;
    final onSage = isLight ? Colors.white : const Color(0xFF0E110E);
    int customMins = _totalSeconds ~/ 60;
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: c.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: c.rule),
        ),
        title: Text('Focus Duration', style: AppTheme.editorialDisplay(context, size: 20)),
        content: StatefulBuilder(
          builder: (_, setModal) => Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '$customMins min',
                style: AppTheme.monoReadout(context, size: 28, weight: FontWeight.w700, color: c.sage),
              ),
              const SizedBox(height: 8),
              Slider(
                value: customMins.toDouble().clamp(5, 120),
                min: 5,
                max: 120,
                divisions: 23,
                activeColor: c.sage,
                onChanged: (v) => setModal(() => customMins = v.toInt()),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: c.sage, foregroundColor: onSage),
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
          Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(color: c.rule, borderRadius: BorderRadius.circular(10)),
          ),
          const SizedBox(height: 18),
          Text('BOX BREATHING · 4·4·4', style: AppTheme.studioLabel(context, size: 10.5, color: c.sage)),
          const SizedBox(height: 4),
          Text('Reset Cadence', style: AppTheme.editorialDisplay(context, size: 22)),
          const SizedBox(height: 26),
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
              final size = 108 + (val * 68);
              return Container(
                width: 190,
                height: 190,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: c.rule),
                ),
                child: Container(
                  width: size,
                  height: size,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: c.sage.withValues(alpha: 0.14),
                    border: Border.all(color: c.sage, width: 2),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    '$_secondsLeftInPhase',
                    style: AppTheme.monoReadout(context, size: 32, weight: FontWeight.w700, color: c.ink),
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: 18),
          Text(
            _phaseTitles[_phase],
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: c.sage),
          ),
          const SizedBox(height: 18),
        ],
      ),
    );
  }
}
