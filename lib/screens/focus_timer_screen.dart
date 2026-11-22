import 'dart:async';
import 'package:flutter/material.dart';
import '../services/native_bridge.dart';
import '../theme/app_theme.dart';

class FocusTimerScreen extends StatefulWidget {
  const FocusTimerScreen({super.key});

  @override
  State<FocusTimerScreen> createState() => _FocusTimerScreenState();
}

class _FocusTimerScreenState extends State<FocusTimerScreen> with TickerProviderStateMixin {
  int _totalSeconds = 25 * 60; // Default 25 min Pomodoro
  int _secondsRemaining = 25 * 60;
  bool _isRunning = false;
  Timer? _timer;

  String _currentTag = 'Study';
  int _completedSessions = 0;
  int _totalFocusMinutesToday = 0;
  bool _keepScreenAwake = true;

  late AnimationController _pulseController;

  final List<Map<String, dynamic>> _presets = [
    {'label': 'Pomodoro', 'minutes': 25, 'tag': 'Study'},
    {'label': 'Deep Work', 'minutes': 50, 'tag': 'Focus'},
    {'label': 'Sprint', 'minutes': 15, 'tag': 'Reading'},
    {'label': 'Quick', 'minutes': 10, 'tag': 'Task'},
  ];

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 4),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _timer?.cancel();
    _pulseController.dispose();
    NativeBridge.setKeepScreenOn(false);
    super.dispose();
  }

  void _startTimer() {
    _timer?.cancel();
    setState(() {
      _isRunning = true;
    });

    if (_keepScreenAwake) {
      NativeBridge.setKeepScreenOn(true);
    }

    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_secondsRemaining > 0) {
        setState(() {
          _secondsRemaining--;
        });
      } else {
        _timer?.cancel();
        _onSessionComplete();
      }
    });
  }

  void _pauseTimer() {
    _timer?.cancel();
    setState(() {
      _isRunning = false;
    });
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

  void _onSessionComplete() {
    final mins = _totalSeconds ~/ 60;
    setState(() {
      _isRunning = false;
      _completedSessions++;
      _totalFocusMinutesToday += mins;
      _secondsRemaining = _totalSeconds;
    });
    NativeBridge.setKeepScreenOn(false);

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.surface,
        title: const Row(
          children: [
            Icon(Icons.stars_rounded, color: AppTheme.accentSuccess, size: 28),
            SizedBox(width: 10),
            Text('Session Complete!'),
          ],
        ),
        content: Text(
          'Great job! You stayed focused for $mins minutes without phone distraction.\nTake a 5-minute break and breathe.',
        ),
        actions: [
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppTheme.accentSuccess),
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Awesome', style: TextStyle(color: Colors.black)),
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

  @override
  Widget build(BuildContext context) {
    final progress = _totalSeconds > 0 ? (_totalSeconds - _secondsRemaining) / _totalSeconds : 0.0;

    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          children: [
            _buildHeader(),
            const SizedBox(height: 24),
            _buildCircularTimer(progress),
            const SizedBox(height: 24),
            _buildControlButtons(),
            const SizedBox(height: 24),
            _buildPresetsRow(),
            const SizedBox(height: 24),
            _buildDailyFocusSummary(),
            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: AppTheme.accentSuccess.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.spa_rounded, color: AppTheme.accentSuccess, size: 16),
                      const SizedBox(width: 6),
                      Text(
                        _currentTag,
                        style: const TextStyle(
                          color: AppTheme.accentSuccess,
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            const Text(
              'Regain Focus Timer',
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w800,
                color: AppTheme.textPrimary,
                letterSpacing: -0.5,
              ),
            ),
          ],
        ),
        IconButton(
          icon: Icon(
            _keepScreenAwake ? Icons.lightbulb_rounded : Icons.lightbulb_outline_rounded,
            color: _keepScreenAwake ? AppTheme.accentWarning : AppTheme.textSecondary,
          ),
          tooltip: 'Caffeine / Keep Screen Awake',
          onPressed: () {
            setState(() {
              _keepScreenAwake = !_keepScreenAwake;
            });
            if (_isRunning) {
              NativeBridge.setKeepScreenOn(_keepScreenAwake);
            }
          },
        ),
      ],
    );
  }

  Widget _buildCircularTimer(double progress) {
    return Center(
      child: Stack(
        alignment: Alignment.center,
        children: [
          // Ambient pulse circle
          AnimatedBuilder(
            animation: _pulseController,
            builder: (context, child) {
              final scale = _isRunning ? (1.0 + _pulseController.value * 0.04) : 1.0;
              return Transform.scale(
                scale: scale,
                child: Container(
                  width: 250,
                  height: 250,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: AppTheme.accentSuccess.withValues(alpha: _isRunning ? 0.25 : 0.08),
                        blurRadius: 30,
                        spreadRadius: 6,
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
          // Progress Ring
          SizedBox(
            width: 240,
            height: 240,
            child: CircularProgressIndicator(
              value: progress,
              strokeWidth: 12,
              backgroundColor: AppTheme.surfaceElevated,
              valueColor: const AlwaysStoppedAnimation<Color>(AppTheme.accentSuccess),
              strokeCap: StrokeCap.round,
            ),
          ),
          // Inner content
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                _formatTime(_secondsRemaining),
                style: const TextStyle(
                  fontSize: 52,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -1,
                  color: AppTheme.textPrimary,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
              const SizedBox(height: 6),
              Text(
                _isRunning ? 'Stay in the flow' : 'Take a deep breath',
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  color: AppTheme.textSecondary,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildControlButtons() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        // Reset
        IconButton(
          iconSize: 28,
          icon: const Icon(Icons.refresh_rounded, color: AppTheme.textSecondary),
          onPressed: () => _resetTimer(),
        ),
        const SizedBox(width: 20),
        // Play / Pause Main Button
        InkWell(
          borderRadius: BorderRadius.circular(32),
          onTap: _isRunning ? _pauseTimer : _startTimer,
          child: Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: AppTheme.accentSuccess,
              boxShadow: [
                BoxShadow(
                  color: AppTheme.accentSuccess.withValues(alpha: 0.4),
                  blurRadius: 18,
                  spreadRadius: 3,
                ),
              ],
            ),
            child: Icon(
              _isRunning ? Icons.pause_rounded : Icons.play_arrow_rounded,
              color: Colors.black,
              size: 38,
            ),
          ),
        ),
        const SizedBox(width: 20),
        // Custom minutes picker
        IconButton(
          iconSize: 28,
          icon: const Icon(Icons.edit_calendar_rounded, color: AppTheme.textSecondary),
          onPressed: _showCustomDurationDialog,
        ),
      ],
    );
  }

  void _showCustomDurationDialog() {
    int customMins = _totalSeconds ~/ 60;
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.surface,
        title: const Text('Custom Focus Duration'),
        content: StatefulBuilder(
          builder: (ctx, setDialogState) => Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('$customMins minutes', style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: AppTheme.accentSuccess)),
              Slider(
                value: customMins.toDouble(),
                min: 5,
                max: 120,
                divisions: 23,
                activeColor: AppTheme.accentSuccess,
                onChanged: (val) {
                  setDialogState(() {
                    customMins = val.toInt();
                  });
                },
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppTheme.accentSuccess),
            onPressed: () {
              Navigator.pop(ctx);
              _resetTimer(customMins);
            },
            child: const Text('Set Timer', style: TextStyle(color: Colors.black)),
          ),
        ],
      ),
    );
  }

  Widget _buildPresetsRow() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Focus Modes',
          style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: AppTheme.textPrimary),
        ),
        const SizedBox(height: 10),
        Row(
          children: _presets.map((preset) {
            final isSelected = (_totalSeconds ~/ 60) == preset['minutes'];
            return Expanded(
              child: GestureDetector(
                onTap: () {
                  setState(() {
                    _currentTag = preset['tag'];
                  });
                  _resetTimer(preset['minutes'] as int);
                },
                child: Container(
                  margin: const EdgeInsets.symmetric(horizontal: 4),
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  decoration: BoxDecoration(
                    color: isSelected ? AppTheme.accentSuccess.withValues(alpha: 0.15) : AppTheme.surface,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: isSelected ? AppTheme.accentSuccess : AppTheme.border,
                      width: isSelected ? 1.5 : 1.0,
                    ),
                  ),
                  child: Column(
                    children: [
                      Text(
                        '${preset['minutes']}m',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: isSelected ? AppTheme.accentSuccess : AppTheme.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        preset['label'],
                        style: const TextStyle(fontSize: 11, color: AppTheme.textSecondary),
                      ),
                    ],
                  ),
                ),
              ),
            );
          }).toList(),
        ),
      ],
    );
  }

  Widget _buildDailyFocusSummary() {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppTheme.border),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          _buildSummaryCol('Focused Today', '$_totalFocusMinutesToday mins', Icons.timer_rounded),
          Container(width: 1, height: 40, color: AppTheme.border),
          _buildSummaryCol('Sessions', '$_completedSessions completed', Icons.check_circle_rounded),
        ],
      ),
    );
  }

  Widget _buildSummaryCol(String label, String value, IconData icon) {
    return Row(
      children: [
        Icon(icon, color: AppTheme.accentSuccess, size: 22),
        const SizedBox(width: 10),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(value, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: AppTheme.textPrimary)),
            Text(label, style: const TextStyle(fontSize: 12, color: AppTheme.textSecondary)),
          ],
        ),
      ],
    );
  }
}
