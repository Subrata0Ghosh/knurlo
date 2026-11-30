import 'dart:async';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../services/native_bridge.dart';
import '../theme/app_theme.dart';

class FocusTimerScreen extends StatefulWidget {
  const FocusTimerScreen({super.key});

  @override
  State<FocusTimerScreen> createState() => _FocusTimerScreenState();
}

class _FocusTimerScreenState extends State<FocusTimerScreen> with TickerProviderStateMixin {
  int _subTab = 0; // 0 = Focus Timer, 1 = Screen Time

  int _totalSeconds = 25 * 60;
  int _secondsRemaining = 25 * 60;
  bool _isRunning = false;
  Timer? _timer;

  String _currentTag = 'Deep Work';
  int _completedSessions = 0;
  int _totalFocusMinutesToday = 0;
  final int _dailyGoalMinutes = 120;
  bool _keepScreenAwake = true;

  // Screen Time state
  bool _hasUsagePermission = false;
  bool _loadingUsage = true;
  int _unlockCount = 0;
  List<Map<String, dynamic>> _topApps = [];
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
    setState(() => _loadingUsage = true);
    final perms = await NativeBridge.checkPermissions();
    final hasUsage = perms['usageStats'] ?? false;

    if (hasUsage) {
      final stats = await NativeBridge.getTodayUsageStats();
      final unlocks = await NativeBridge.getDeviceUnlockCount();
      final total = stats.fold<int>(0, (sum, item) => sum + ((item['minutes'] as int?) ?? 0));
      if (mounted) {
        setState(() {
          _hasUsagePermission = true;
          _topApps = stats;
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
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.surface,
        title: const Row(
          children: [
            Icon(Icons.stars_rounded, color: AppTheme.accentSuccess, size: 26),
            SizedBox(width: 10),
            Text('Session Complete!'),
          ],
        ),
        content: Text('Completed $mins minutes of $_currentTag.'),
        actions: [
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppTheme.accentSuccess, foregroundColor: Colors.black),
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Nice'),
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
    return Scaffold(
      appBar: AppBar(
        title: const Text('Focus & Wellbeing'),
        actions: [
          if (_subTab == 0)
            IconButton(
              icon: const Icon(Icons.self_improvement_rounded, color: AppTheme.accentSuccess),
              tooltip: 'Box Breathing',
              onPressed: _showGuidedBreathingModal,
            )
          else
            IconButton(
              icon: const Icon(Icons.refresh_rounded, color: AppTheme.textSecondary),
              onPressed: _loadUsageStats,
            ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: SegmentedButton<int>(
              segments: const [
                ButtonSegment(value: 0, icon: Icon(Icons.timer_rounded, size: 17), label: Text('Focus Timer')),
                ButtonSegment(value: 1, icon: Icon(Icons.donut_large_rounded, size: 17), label: Text('Screen Time')),
              ],
              selected: {_subTab},
              onSelectionChanged: (sel) {
                setState(() => _subTab = sel.first);
                if (sel.first == 1) _loadUsageStats();
              },
            ),
          ),
          Expanded(
            child: _subTab == 0 ? _buildTimerView() : _buildScreenTimeView(),
          ),
        ],
      ),
    );
  }

  Widget _buildTimerView() {
    final progress = _totalSeconds > 0 ? (_totalSeconds - _secondsRemaining) / _totalSeconds : 0.0;
    final goalPercent = (_totalFocusMinutesToday / _dailyGoalMinutes).clamp(0.0, 1.0);

    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 30),
      children: [
        // Header row: Tag & Caffeine toggle
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            InkWell(
              onTap: _showTagPicker,
              borderRadius: BorderRadius.circular(12),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: AppTheme.accentSuccess.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppTheme.accentSuccess.withValues(alpha: 0.35)),
                ),
                child: Row(
                  children: [
                    Text(_currentTag,
                        style: const TextStyle(color: AppTheme.accentSuccess, fontSize: 13, fontWeight: FontWeight.w700)),
                    const SizedBox(width: 4),
                    const Icon(Icons.keyboard_arrow_down_rounded, color: AppTheme.accentSuccess, size: 18),
                  ],
                ),
              ),
            ),
            FilterChip(
              label: const Text('Keep Awake', style: TextStyle(fontSize: 12)),
              selected: _keepScreenAwake,
              selectedColor: AppTheme.accentWarning.withValues(alpha: 0.2),
              onSelected: (v) {
                setState(() => _keepScreenAwake = v);
                if (_isRunning) NativeBridge.setKeepScreenOn(v);
              },
            ),
          ],
        ),
        const SizedBox(height: 18),

        // Circular Timer
        Center(
          child: Stack(
            alignment: Alignment.center,
            children: [
              AnimatedBuilder(
                animation: _pulseController,
                builder: (_, _) {
                  final scale = _isRunning ? (1.0 + _pulseController.value * 0.04) : 1.0;
                  return Transform.scale(
                    scale: scale,
                    child: Container(
                      width: 230,
                      height: 230,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: AppTheme.accentSuccess.withValues(alpha: _isRunning ? 0.24 : 0.08),
                            blurRadius: 28,
                            spreadRadius: 4,
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
              SizedBox(
                width: 220,
                height: 220,
                child: CircularProgressIndicator(
                  value: progress,
                  strokeWidth: 11,
                  backgroundColor: AppTheme.surfaceElevated,
                  valueColor: const AlwaysStoppedAnimation<Color>(AppTheme.accentSuccess),
                  strokeCap: StrokeCap.round,
                ),
              ),
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    _formatTime(_secondsRemaining),
                    style: const TextStyle(
                      fontSize: 46,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -1,
                      fontFeatures: [FontFeature.tabularFigures()],
                      color: AppTheme.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _isRunning ? 'Stay in flow' : 'Ready',
                    style: const TextStyle(fontSize: 12.5, color: AppTheme.textSecondary),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),

        // Controls
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            IconButton(
              iconSize: 26,
              icon: const Icon(Icons.refresh_rounded, color: AppTheme.textSecondary),
              onPressed: () => _resetTimer(),
            ),
            const SizedBox(width: 20),
            InkWell(
              borderRadius: BorderRadius.circular(34),
              onTap: _isRunning ? _pauseTimer : _startTimer,
              child: Container(
                width: 68,
                height: 68,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppTheme.accentSuccess,
                ),
                child: Icon(
                  _isRunning ? Icons.pause_rounded : Icons.play_arrow_rounded,
                  color: Colors.black,
                  size: 36,
                ),
              ),
            ),
            const SizedBox(width: 20),
            IconButton(
              iconSize: 26,
              icon: const Icon(Icons.tune_rounded, color: AppTheme.textSecondary),
              onPressed: _showCustomDurationDialog,
            ),
          ],
        ),
        const SizedBox(height: 22),

        // Presets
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
                    color: isSelected ? AppTheme.accentSuccess.withValues(alpha: 0.16) : AppTheme.surface,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: isSelected ? AppTheme.accentSuccess : AppTheme.border),
                  ),
                  child: Column(
                    children: [
                      Text('${mins}m',
                          style: TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w700,
                            color: isSelected ? AppTheme.accentSuccess : AppTheme.textPrimary,
                          )),
                      Text(preset['label'] as String,
                          style: const TextStyle(fontSize: 11, color: AppTheme.textSecondary)),
                    ],
                  ),
                ),
              ),
            );
          }).toList(),
        ),
        const SizedBox(height: 18),

        // Daily Focus Progress
        Container(
          padding: const EdgeInsets.all(16),
          decoration: AppTheme.cardDecoration(),
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Today: $_totalFocusMinutesToday / $_dailyGoalMinutes min',
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5, color: AppTheme.textPrimary)),
                  Text('$_completedSessions sessions',
                      style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 12.5, color: AppTheme.accentSuccess)),
                ],
              ),
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(
                  value: goalPercent,
                  minHeight: 7,
                  backgroundColor: AppTheme.surfaceElevated,
                  color: AppTheme.accentSuccess,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildScreenTimeView() {
    if (_loadingUsage) {
      return const Center(child: CircularProgressIndicator(color: AppTheme.primaryVolume));
    }

    return RefreshIndicator(
      onRefresh: _loadUsageStats,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 30),
        children: [
          if (!_hasUsagePermission)
            Container(
              margin: const EdgeInsets.only(bottom: 16),
              padding: const EdgeInsets.all(16),
              decoration: AppTheme.cardDecoration(
                color: AppTheme.accentWarning.withValues(alpha: 0.1),
                borderColor: AppTheme.accentWarning.withValues(alpha: 0.35),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Usage Access Needed',
                      style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15, color: AppTheme.accentWarning)),
                  const SizedBox(height: 4),
                  const Text('Grant Usage Access to view daily screen time and unlocks.',
                      style: TextStyle(fontSize: 12.5, color: AppTheme.textSecondary)),
                  const SizedBox(height: 10),
                  FilledButton(
                    style: FilledButton.styleFrom(backgroundColor: AppTheme.accentWarning, foregroundColor: Colors.black),
                    onPressed: NativeBridge.openUsageSettings,
                    child: const Text('Grant Usage Access'),
                  ),
                ],
              ),
            ),
          Row(
            children: [
              Expanded(
                child: _statCard(
                  icon: Icons.timer_rounded,
                  color: AppTheme.primaryVolume,
                  value: _formatDuration(_totalScreenTimeMinutes),
                  label: 'Screen Time Today',
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _statCard(
                  icon: Icons.lock_open_rounded,
                  color: AppTheme.accentSuccess,
                  value: '$_unlockCount',
                  label: 'Unlocks Today',
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(18),
            decoration: AppTheme.cardDecoration(),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Top Apps Today',
                    style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700, color: AppTheme.textPrimary)),
                const SizedBox(height: 12),
                if (_topApps.isEmpty)
                  const Text('No app usage recorded yet.',
                      style: TextStyle(fontSize: 13, color: AppTheme.textSecondary))
                else
                  ..._topApps.map((app) {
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
                                  style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              Text(_formatDuration(mins),
                                  style: const TextStyle(
                                      fontSize: 12.5, fontWeight: FontWeight.w700, color: AppTheme.primaryVolume)),
                            ],
                          ),
                          const SizedBox(height: 6),
                          LinearProgressIndicator(
                            value: pct,
                            minHeight: 6,
                            backgroundColor: AppTheme.surfaceElevated,
                            color: AppTheme.primaryVolume,
                            borderRadius: BorderRadius.circular(3),
                          ),
                        ],
                      ),
                    );
                  }),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _statCard({
    required IconData icon,
    required Color color,
    required String value,
    required String label,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: AppTheme.cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 22),
          const SizedBox(height: 10),
          Text(value, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: AppTheme.textPrimary)),
          const SizedBox(height: 2),
          Text(label, style: const TextStyle(fontSize: 12, color: AppTheme.textSecondary)),
        ],
      ),
    );
  }

  void _showTagPicker() {
    showModalBottomSheet(
      context: context,
      backgroundColor: AppTheme.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: _tags
              .map((tag) => ListTile(
                    title: Text(tag, style: const TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w600)),
                    trailing: _currentTag == tag ? const Icon(Icons.check_rounded, color: AppTheme.accentSuccess) : null,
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
    int customMins = _totalSeconds ~/ 60;
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.surface,
        title: const Text('Focus Duration'),
        content: StatefulBuilder(
          builder: (_, setModal) => Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('$customMins min',
                  style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: AppTheme.accentSuccess)),
              Slider(
                value: customMins.toDouble().clamp(5, 120),
                min: 5,
                max: 120,
                divisions: 23,
                activeColor: AppTheme.accentSuccess,
                onChanged: (v) => setModal(() => customMins = v.toInt()),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppTheme.accentSuccess, foregroundColor: Colors.black),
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
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppTheme.background,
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
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(width: 40, height: 4, decoration: BoxDecoration(color: AppTheme.border, borderRadius: BorderRadius.circular(10))),
          const SizedBox(height: 20),
          const Text('4-4-4 Box Breathing',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: AppTheme.textPrimary)),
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
                    color: AppTheme.accentSuccess.withValues(alpha: 0.16),
                    border: Border.all(color: AppTheme.accentSuccess, width: 2.5),
                  ),
                  alignment: Alignment.center,
                  child: Text('$_secondsLeftInPhase',
                      style: const TextStyle(fontSize: 32, fontWeight: FontWeight.bold, color: AppTheme.textPrimary)),
                ),
              );
            },
          ),
          const SizedBox(height: 20),
          Text(_phaseTitles[_phase],
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: AppTheme.accentSuccess)),
          const SizedBox(height: 20),
        ],
      ),
    );
  }
}
