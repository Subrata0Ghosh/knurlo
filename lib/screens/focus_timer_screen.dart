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

  String _currentTag = 'Study 📚';
  int _completedSessions = 2;
  int _totalFocusMinutesToday = 50;
  final int _dailyGoalMinutes = 120;
  final int _currentStreakDays = 5;
  bool _keepScreenAwake = true;

  // Ambient soundscape simulation
  bool _isPlayingAmbient = false;
  String _selectedAmbient = 'Rain 🌧️';
  double _ambientVolume = 0.6;

  final List<String> _ambientOptions = [
    'Rain 🌧️',
    'Forest 🌲',
    'Ocean 🌊',
    'Cafe ☕',
    'Alpha 📻',
  ];

  final List<String> _tags = [
    'Study 📚',
    'Deep Work ⚡',
    'Reading 📖',
    'Coding 💻',
    'Creative 🎨',
  ];

  late AnimationController _pulseController;

  final List<Map<String, dynamic>> _presets = [
    {'label': 'Pomodoro', 'minutes': 25, 'tag': 'Study 📚'},
    {'label': 'Deep Work', 'minutes': 50, 'tag': 'Deep Work ⚡'},
    {'label': 'Sprint', 'minutes': 15, 'tag': 'Reading 📖'},
    {'label': 'Quick', 'minutes': 10, 'tag': 'Coding 💻'},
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
          'Great job! You stayed focused for $mins minutes on $_currentTag.\nTake a 5-minute break and breathe.',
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
            const SizedBox(height: 18),
            _buildDailyGoalProgress(),
            const SizedBox(height: 20),
            _buildCircularTimer(progress),
            const SizedBox(height: 20),
            _buildControlButtons(),
            const SizedBox(height: 20),
            _buildPresetsRow(),
            const SizedBox(height: 18),
            _buildAmbientSoundCard(),
            const SizedBox(height: 18),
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
            InkWell(
              onTap: _showTagPicker,
              borderRadius: BorderRadius.circular(12),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: AppTheme.accentSuccess.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppTheme.accentSuccess.withValues(alpha: 0.3)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      _currentTag,
                      style: const TextStyle(
                        color: AppTheme.accentSuccess,
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(width: 4),
                    const Icon(Icons.arrow_drop_down_rounded, color: AppTheme.accentSuccess, size: 18),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'Regain Study Timer',
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w800,
                color: AppTheme.textPrimary,
                letterSpacing: -0.5,
              ),
            ),
          ],
        ),
        Row(
          children: [
            // Guided Breathing Pill
            InkWell(
              onTap: _showGuidedBreathingModal,
              borderRadius: BorderRadius.circular(14),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: AppTheme.surfaceElevated,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppTheme.border),
                ),
                child: const Row(
                  children: [
                    Icon(Icons.self_improvement_rounded, color: AppTheme.accentSuccess, size: 18),
                    SizedBox(width: 5),
                    Text(
                      'Breathe',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppTheme.textPrimary),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 8),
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
        ),
      ],
    );
  }

  // --- Regain Habit Streak & Daily Goal ---
  Widget _buildDailyGoalProgress() {
    final goalPercent = (_totalFocusMinutesToday / _dailyGoalMinutes).clamp(0.0, 1.0);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.border),
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  const Text('🔥', style: TextStyle(fontSize: 16)),
                  const SizedBox(width: 6),
                  Text(
                    '$_currentStreakDays Day Streak',
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: AppTheme.textPrimary),
                  ),
                ],
              ),
              Text(
                '$_totalFocusMinutesToday / $_dailyGoalMinutes min (${(goalPercent * 100).toInt()}%)',
                style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 12, color: AppTheme.accentSuccess),
              ),
            ],
          ),
          const SizedBox(height: 8),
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
                        color: AppTheme.accentSuccess.withValues(alpha: _isRunning ? 0.28 : 0.09),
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
                  fontSize: 50,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -1,
                  color: AppTheme.textPrimary,
                ),
              ),
              const SizedBox(height: 6),
              InkWell(
                onTap: _showGuidedBreathingModal,
                borderRadius: BorderRadius.circular(10),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.spa_rounded, size: 14, color: AppTheme.accentSuccess),
                      const SizedBox(width: 5),
                      Text(
                        _isRunning ? 'In the Flow' : 'Take a breath',
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.textSecondary,
                        ),
                      ),
                    ],
                  ),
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
        IconButton(
          iconSize: 28,
          icon: const Icon(Icons.refresh_rounded, color: AppTheme.textSecondary),
          onPressed: () => _resetTimer(),
        ),
        const SizedBox(width: 20),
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
        IconButton(
          iconSize: 28,
          icon: const Icon(Icons.edit_calendar_rounded, color: AppTheme.textSecondary),
          onPressed: _showCustomDurationDialog,
        ),
      ],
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

  // --- Ambient Study Soundscapes ---
  Widget _buildAmbientSoundCard() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppTheme.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Row(
                children: [
                  Icon(Icons.headphones_rounded, color: AppTheme.accentSuccess, size: 20),
                  SizedBox(width: 8),
                  Text(
                    'Study Soundscapes',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: AppTheme.textPrimary),
                  ),
                ],
              ),
              Switch(
                value: _isPlayingAmbient,
                activeThumbColor: AppTheme.accentSuccess,
                onChanged: (val) {
                  setState(() => _isPlayingAmbient = val);
                },
              ),
            ],
          ),
          const SizedBox(height: 10),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: _ambientOptions.map((opt) {
                final isSelected = _selectedAmbient == opt;
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(opt),
                    selected: isSelected,
                    selectedColor: AppTheme.accentSuccess.withValues(alpha: 0.2),
                    backgroundColor: AppTheme.surfaceElevated,
                    labelStyle: TextStyle(
                      fontSize: 12,
                      color: isSelected ? AppTheme.accentSuccess : AppTheme.textSecondary,
                      fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                    ),
                    onSelected: (sel) {
                      if (sel) {
                        setState(() {
                          _selectedAmbient = opt;
                          _isPlayingAmbient = true;
                        });
                      }
                    },
                  ),
                );
              }).toList(),
            ),
          ),
          if (_isPlayingAmbient) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                const Icon(Icons.volume_down_rounded, size: 18, color: AppTheme.textSecondary),
                Expanded(
                  child: Slider(
                    value: _ambientVolume,
                    min: 0.0,
                    max: 1.0,
                    activeColor: AppTheme.accentSuccess,
                    inactiveColor: AppTheme.surfaceElevated,
                    onChanged: (v) => setState(() => _ambientVolume = v),
                  ),
                ),
                Text('${(_ambientVolume * 100).toInt()}%', style: const TextStyle(fontSize: 11, color: AppTheme.textSecondary)),
              ],
            ),
          ],
        ],
      ),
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

  void _showTagPicker() {
    showModalBottomSheet(
      context: context,
      backgroundColor: AppTheme.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Select Focus Tag', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: AppTheme.textPrimary)),
            const SizedBox(height: 14),
            ..._tags.map(
              (tag) => ListTile(
                title: Text(tag, style: const TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w600)),
                trailing: _currentTag == tag ? const Icon(Icons.check_rounded, color: AppTheme.accentSuccess) : null,
                onTap: () {
                  setState(() => _currentTag = tag);
                  Navigator.pop(ctx);
                },
              ),
            ),
          ],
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

  // --- Guided Box Breathing Modal (Regain Core) ---
  void _showGuidedBreathingModal() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppTheme.background,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      builder: (ctx) => const _GuidedBreathingSheet(),
    );
  }
}

// Stateful Box Breathing Widget with Animated Cycle
class _GuidedBreathingSheet extends StatefulWidget {
  const _GuidedBreathingSheet();

  @override
  State<_GuidedBreathingSheet> createState() => _GuidedBreathingSheetState();
}

class _GuidedBreathingSheetState extends State<_GuidedBreathingSheet> with SingleTickerProviderStateMixin {
  late AnimationController _breatheController;
  int _phase = 0; // 0=Inhale (4s), 1=Hold (4s), 2=Exhale (4s), 3=Rest (4s)
  Timer? _phaseTimer;
  int _secondsLeftInPhase = 4;

  final List<String> _phaseTitles = ['Inhale Slowly', 'Hold Gently', 'Exhale Calmly', 'Rest & Center'];
  final List<String> _phaseSubtitles = [
    'Fill your lungs with fresh air',
    'Stay peaceful and steady',
    'Release all stress and tension',
    'Feel grounded in the moment',
  ];

  @override
  void initState() {
    super.initState();
    _breatheController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 4),
    );
    _startCycle();
  }

  void _startCycle() {
    _breatheController.forward(from: 0.0);
    _phaseTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_secondsLeftInPhase > 1) {
        setState(() => _secondsLeftInPhase--);
      } else {
        setState(() {
          _phase = (_phase + 1) % 4;
          _secondsLeftInPhase = 4;
          if (_phase == 0) {
            _breatheController.forward(from: 0.0);
          } else if (_phase == 2) {
            _breatheController.reverse(from: 1.0);
          }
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
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 30),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 44,
            height: 5,
            decoration: BoxDecoration(color: AppTheme.border, borderRadius: BorderRadius.circular(10)),
          ),
          const SizedBox(height: 24),
          const Text(
            '4-4-4 Box Breathing',
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: AppTheme.textPrimary),
          ),
          const SizedBox(height: 6),
          const Text(
            'Calm your dopamine receptors before studying',
            style: TextStyle(fontSize: 13, color: AppTheme.textSecondary),
          ),
          const SizedBox(height: 36),
          // Expanding / Contracting circle
          AnimatedBuilder(
            animation: _breatheController,
            builder: (ctx, child) {
              final val = (_phase == 0)
                  ? _breatheController.value
                  : (_phase == 1)
                      ? 1.0
                      : (_phase == 2)
                          ? (1.0 - _breatheController.value)
                          : 0.0;
              final size = 160.0 + (val * 80.0);

              return Container(
                width: 260,
                height: 260,
                alignment: Alignment.center,
                child: Container(
                  width: size,
                  height: size,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      colors: [
                        AppTheme.accentSuccess.withValues(alpha: 0.35),
                        AppTheme.accentSuccess.withValues(alpha: 0.05),
                      ],
                    ),
                    border: Border.all(color: AppTheme.accentSuccess, width: 3),
                    boxShadow: [
                      BoxShadow(
                        color: AppTheme.accentSuccess.withValues(alpha: 0.3),
                        blurRadius: 24,
                        spreadRadius: 4,
                      ),
                    ],
                  ),
                  child: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '$_secondsLeftInPhase',
                          style: const TextStyle(fontSize: 44, fontWeight: FontWeight.bold, color: AppTheme.textPrimary),
                        ),
                        Text(
                          _phaseTitles[_phase],
                          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: AppTheme.accentSuccess),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: 24),
          Text(
            _phaseSubtitles[_phase],
            style: const TextStyle(fontSize: 13, color: AppTheme.textSecondary),
          ),
          const SizedBox(height: 36),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.accentSuccess,
              minimumSize: const Size.fromHeight(50),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            ),
            onPressed: () => Navigator.pop(context),
            child: const Text('Finished & Ready to Focus', style: TextStyle(color: Colors.black, fontWeight: FontWeight.bold)),
          ),
          const SizedBox(height: 12),
        ],
      ),
    );
  }
}
