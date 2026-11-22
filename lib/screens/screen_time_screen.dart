import 'package:flutter/material.dart';
import '../services/native_bridge.dart';
import '../theme/app_theme.dart';

class ScreenTimeScreen extends StatefulWidget {
  const ScreenTimeScreen({super.key});

  @override
  State<ScreenTimeScreen> createState() => _ScreenTimeScreenState();
}

class _ScreenTimeScreenState extends State<ScreenTimeScreen> {
  bool _hasUsagePermission = false;
  bool _isLoading = true;
  int _unlockCount = 0;
  List<Map<String, dynamic>> _topApps = [];
  int _totalScreenTimeMinutes = 0;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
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
          _isLoading = false;
        });
      }
    } else {
      if (mounted) {
        setState(() {
          _hasUsagePermission = false;
          _isLoading = false;
        });
      }
    }
  }

  String _formatDuration(int totalMinutes) {
    final hours = totalMinutes ~/ 60;
    final mins = totalMinutes % 60;
    if (hours > 0) {
      return '${hours}h ${mins}m';
    }
    return '${mins}m';
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator(color: AppTheme.accentSuccess)),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Digital Wellbeing & Screen Time'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            onPressed: _loadData,
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _loadData,
        child: ListView(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
          children: [
            if (!_hasUsagePermission) _buildPermissionWarningBanner(),
            _buildHeroStatsCards(),
            const SizedBox(height: 18),
            _buildUnlocksAddictionMeter(),
            const SizedBox(height: 18),
            _buildTopAppsSection(),
            const SizedBox(height: 18),
            _buildFocusPauseSection(),
            const SizedBox(height: 30),
          ],
        ),
      ),
    );
  }

  Widget _buildPermissionWarningBanner() {
    return Container(
      margin: const EdgeInsets.only(bottom: 18),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.accentWarning.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.accentWarning.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.lock_clock_rounded, color: AppTheme.accentWarning, size: 22),
              SizedBox(width: 8),
              Text(
                'Usage Access Permission Needed',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15, color: AppTheme.accentWarning),
              ),
            ],
          ),
          const SizedBox(height: 6),
          const Text(
            'To calculate screen time, app usage, and phone unlocks like Regain, Android requires Usage Access permission.',
            style: TextStyle(fontSize: 12.5, color: AppTheme.textSecondary, height: 1.4),
          ),
          const SizedBox(height: 12),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.accentWarning,
              foregroundColor: Colors.black,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            icon: const Icon(Icons.security_rounded, size: 18),
            label: const Text('Grant Usage Access', style: TextStyle(fontWeight: FontWeight.w700)),
            onPressed: () async {
              await NativeBridge.openUsageSettings();
              await Future.delayed(const Duration(seconds: 1));
              _loadData();
            },
          ),
        ],
      ),
    );
  }

  Widget _buildHeroStatsCards() {
    return Row(
      children: [
        // Screen Time Card
        Expanded(
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppTheme.surface,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: AppTheme.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: AppTheme.primaryVolume.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(Icons.timer_rounded, color: AppTheme.primaryVolume, size: 20),
                ),
                const SizedBox(height: 12),
                Text(
                  _formatDuration(_totalScreenTimeMinutes),
                  style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: AppTheme.textPrimary),
                ),
                const SizedBox(height: 2),
                const Text('Screen Time Today', style: TextStyle(fontSize: 12, color: AppTheme.textSecondary)),
              ],
            ),
          ),
        ),
        const SizedBox(width: 14),
        // Phone Unlocks Card
        Expanded(
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppTheme.surface,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: AppTheme.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: AppTheme.accentSuccess.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(Icons.lock_open_rounded, color: AppTheme.accentSuccess, size: 20),
                ),
                const SizedBox(height: 12),
                Text(
                  '$_unlockCount times',
                  style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: AppTheme.textPrimary),
                ),
                const SizedBox(height: 2),
                const Text('Phone Unlocks Today', style: TextStyle(fontSize: 12, color: AppTheme.textSecondary)),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildUnlocksAddictionMeter() {
    String status = 'Healthy Flow';
    Color statusColor = AppTheme.accentSuccess;
    double progress = (_unlockCount / 80).clamp(0.0, 1.0);

    if (_unlockCount > 60) {
      status = 'High Phone Checking';
      statusColor = AppTheme.primaryPower;
    } else if (_unlockCount > 35) {
      status = 'Moderate Usage';
      statusColor = AppTheme.accentWarning;
    }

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
              const Text('Phone Addiction Meter', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: AppTheme.textPrimary)),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(status, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: statusColor)),
              ),
            ],
          ),
          const SizedBox(height: 10),
          LinearProgressIndicator(
            value: progress,
            backgroundColor: AppTheme.surfaceElevated,
            valueColor: AlwaysStoppedAnimation<Color>(statusColor),
            minHeight: 8,
            borderRadius: BorderRadius.circular(4),
          ),
          const SizedBox(height: 8),
          const Text(
            'Mindless phone checking breaks concentration. Keeping unlocks under 40 keeps you in deep work.',
            style: TextStyle(fontSize: 12, color: AppTheme.textSecondary, height: 1.35),
          ),
        ],
      ),
    );
  }

  Widget _buildTopAppsSection() {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppTheme.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.bar_chart_rounded, color: AppTheme.primaryVolume, size: 20),
              SizedBox(width: 8),
              Text(
                'Top Apps Used Today',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: AppTheme.textPrimary),
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (_topApps.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Text(
                'No app usage recorded yet or Usage Access is needed.',
                style: TextStyle(fontSize: 13, color: AppTheme.textSecondary),
              ),
            )
          else
            ..._topApps.map((app) {
              final mins = (app['minutes'] as int?) ?? 0;
              final maxMins = _topApps.isNotEmpty ? ((_topApps.first['minutes'] as int?) ?? 1) : 1;
              final pct = maxMins > 0 ? (mins / maxMins).clamp(0.05, 1.0) : 0.05;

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
                            app['appName'] ?? 'App',
                            style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: AppTheme.textPrimary),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        Text(
                          _formatDuration(mins),
                          style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: AppTheme.primaryVolume),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    LinearProgressIndicator(
                      value: pct,
                      backgroundColor: AppTheme.surfaceElevated,
                      valueColor: const AlwaysStoppedAnimation<Color>(AppTheme.primaryVolume),
                      minHeight: 6,
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ],
                ),
              );
            }),
        ],
      ),
    );
  }

  Widget _buildFocusPauseSection() {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppTheme.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.shield_outlined, color: AppTheme.accentSuccess, size: 20),
              SizedBox(width: 8),
              Text(
                'Regain App Pause & Friction',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: AppTheme.textPrimary),
              ),
            ],
          ),
          const SizedBox(height: 6),
          const Text(
            'Add friction before opening distracting apps during study or work hours.',
            style: TextStyle(fontSize: 12.5, color: AppTheme.textSecondary, height: 1.35),
          ),
          const SizedBox(height: 14),
          _buildAppPauseTile('Social Media (Instagram, TikTok, X)', Icons.public_rounded),
          const Divider(color: AppTheme.border, height: 16),
          _buildAppPauseTile('Video Streaming (YouTube, Netflix)', Icons.play_circle_outline_rounded),
          const Divider(color: AppTheme.border, height: 16),
          _buildAppPauseTile('Gaming & Entertainment', Icons.sports_esports_outlined),
        ],
      ),
    );
  }

  Widget _buildAppPauseTile(String category, IconData icon) {
    bool isPaused = true;
    return StatefulBuilder(
      builder: (context, setTileState) => Row(
        children: [
          Icon(icon, color: AppTheme.textSecondary, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(category, style: const TextStyle(fontSize: 13, color: AppTheme.textPrimary)),
          ),
          Switch(
            value: isPaused,
            activeThumbColor: AppTheme.accentSuccess,
            onChanged: (val) {
              setTileState(() {
                isPaused = val;
              });
            },
          ),
        ],
      ),
    );
  }
}
